// What macOS itself says is playing, from any app: Brave, Chrome, Safari, Arc, Firefox, Edge, VLC, Podcasts...
//
// Since macOS 15.4 the system's Now Playing (MediaRemote) answers only Apple's own programs, so TwoDots cannot ask it
// directly. This library is loaded into /usr/bin/perl, which macOS does answer, by NowPlayingStream.swift:
//   /usr/bin/perl -e '<load NowPlaying.dylib with DynaLoader, then call twodots_run>' (see NowPlayingStream.swift)
// twodots_run is called after loading, not from a constructor: blocking while the library loads would hold the
// loader's lock and the system's answers would never arrive. It then runs until its input closes (TwoDots quit), and:
//   writes one JSON line to stdout whenever what is playing changes: {"title","artist","album","duration","elapsed",
//     "at" (when elapsed was true, seconds since 1970),"rate","playing","bundle","name","art" (base64, only when the
//     cover changed),"artType"}, or {"none":true} when nothing is playing;
//   reads commands from stdin, one per line: toggle, play, pause, next, previous, seek <seconds>.
// It reads nothing else and sends nothing anywhere but stdout. Built by scripts/build-app.sh.
#import <AppKit/AppKit.h>
#include <dlfcn.h>
#include <libproc.h>

typedef void (*GetInfoFn)(dispatch_queue_t, void (^)(NSDictionary *));
typedef void (*GetPidFn)(dispatch_queue_t, void (^)(int));
typedef void (*GetPlayingFn)(dispatch_queue_t, void (^)(Boolean));
typedef void (*RegisterFn)(dispatch_queue_t);
typedef Boolean (*SendFn)(int, NSDictionary *);
typedef void (*SetElapsedFn)(double);

static GetInfoFn getInfo; static GetPidFn getPid; static GetPlayingFn getPlaying;
static SendFn sendCommand; static SetElapsedFn setElapsed;
static NSString *lastLine; static NSUInteger lastArtHash; static NSString *lastTrack;

// The .app a process belongs to: a browser's media can come from a helper inside it.
static NSBundle *appBundle(int pid) {
  char path[PROC_PIDPATHINFO_MAXSIZE];
  if (pid <= 0 || proc_pidpath(pid, path, sizeof path) <= 0) return nil;
  NSString *p = [NSString stringWithUTF8String:path];
  NSRange r = [p rangeOfString:@".app/"];
  return r.location == NSNotFound ? nil : [NSBundle bundleWithPath:[p substringToIndex:r.location + 4]];
}

static void emit(NSDictionary *d) {
  NSData *json = [NSJSONSerialization dataWithJSONObject:d options:0 error:nil];
  if (!json) return;
  NSString *line = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
  if ([line isEqualToString:lastLine]) return;
  lastLine = line;
  fprintf(stdout, "%s\n", line.UTF8String);
  fflush(stdout);
}

static void refresh(void) {
  getInfo(dispatch_get_main_queue(), ^(NSDictionary *info) {
    getPid(dispatch_get_main_queue(), ^(int pid) {
      getPlaying(dispatch_get_main_queue(), ^(Boolean playing) {
        NSString *title = info[@"kMRMediaRemoteNowPlayingInfoTitle"];
        if (![title isKindOfClass:NSString.class] || title.length == 0) { lastArtHash = 0; emit(@{ @"none": @YES }); return; }
        NSBundle *app = appBundle(pid);
        NSMutableDictionary *d = [@{
          @"title": title,
          @"artist": [info[@"kMRMediaRemoteNowPlayingInfoArtist"] description] ?: @"",
          @"album": [info[@"kMRMediaRemoteNowPlayingInfoAlbum"] description] ?: @"",
          @"duration": info[@"kMRMediaRemoteNowPlayingInfoDuration"] ?: @0,
          @"elapsed": info[@"kMRMediaRemoteNowPlayingInfoElapsedTime"] ?: @0,
          @"at": [info[@"kMRMediaRemoteNowPlayingInfoTimestamp"] isKindOfClass:NSDate.class] ? @([info[@"kMRMediaRemoteNowPlayingInfoTimestamp"] timeIntervalSince1970]) : @0,
          @"rate": info[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"] ?: @0,
          @"playing": @(playing),
          @"bundle": app.bundleIdentifier ?: @"",
          @"name": [app objectForInfoDictionaryKey:@"CFBundleDisplayName"] ?: [app objectForInfoDictionaryKey:@"CFBundleName"] ?: @"",
        } mutableCopy];
        NSData *art = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
        if ([art isKindOfClass:NSData.class] && art.length > 0 && art.length < 4 * 1024 * 1024) {
          NSUInteger hash = art.length ^ (NSUInteger)[[art subdataWithRange:NSMakeRange(0, MIN(art.length, (NSUInteger)4096))] hash];
          d[@"artHash"] = @(hash);
          if (hash != lastArtHash) {
            lastArtHash = hash;
            d[@"art"] = [art base64EncodedStringWithOptions:0];
            d[@"artType"] = [info[@"kMRMediaRemoteNowPlayingInfoArtworkMIMEType"] description] ?: @"image/jpeg";
          }
        } else if (lastArtHash && [lastTrack isEqualToString:title]) {
          // Players often send an update without the cover in between: the cover sent before still holds.
          d[@"artHash"] = @(lastArtHash);
        } else lastArtHash = 0;
        lastTrack = title;
        // The cover is sent once; later lines say only that it is the same (artHash), so they compare equal.
        emit(d);
      });
    });
  });
}

static void command(NSString *line) {
  NSArray *w = [line componentsSeparatedByString:@" "];
  NSString *c = w.firstObject;
  // MRMediaRemoteCommand: 0 play, 1 pause, 2 toggle, 4 next, 5 previous.
  if ([c isEqualToString:@"toggle"]) sendCommand(2, nil);
  else if ([c isEqualToString:@"play"]) sendCommand(0, nil);
  else if ([c isEqualToString:@"pause"]) sendCommand(1, nil);
  else if ([c isEqualToString:@"next"]) sendCommand(4, nil);
  else if ([c isEqualToString:@"previous"]) sendCommand(5, nil);
  else if ([c isEqualToString:@"seek"] && w.count > 1) { double s = [w[1] doubleValue]; if (isfinite(s) && s >= 0) setElapsed(s); }
  else if ([c isEqualToString:@"refresh"]) { lastLine = nil; lastArtHash = 0; }
  refresh();
}

// Called by perl as an XSUB; its arguments (perl's interpreter and the sub) are not used. Never returns.
__attribute__((visibility("default"))) void twodots_run(void *perl, void *cv) {
  void *mr = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
  if (!mr) { fprintf(stderr, "no MediaRemote\n"); exit(2); }
  getInfo = (GetInfoFn)dlsym(mr, "MRMediaRemoteGetNowPlayingInfo");
  getPid = (GetPidFn)dlsym(mr, "MRMediaRemoteGetNowPlayingApplicationPID");
  getPlaying = (GetPlayingFn)dlsym(mr, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
  sendCommand = (SendFn)dlsym(mr, "MRMediaRemoteSendCommand");
  setElapsed = (SetElapsedFn)dlsym(mr, "MRMediaRemoteSetElapsedTime");
  RegisterFn reg = (RegisterFn)dlsym(mr, "MRMediaRemoteRegisterForNowPlayingNotifications");
  if (!getInfo || !getPid || !getPlaying || !sendCommand || !setElapsed || !reg) { fprintf(stderr, "MediaRemote changed\n"); exit(2); }

  reg(dispatch_get_main_queue());
  for (NSString *name in @[@"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
                           @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
                           @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification"])
    [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *n) { refresh(); }];
  // Some players change without a notice (a browser tab closing): look again every 2 s, which costs next to nothing.
  [NSTimer scheduledTimerWithTimeInterval:2 repeats:YES block:^(NSTimer *t) { refresh(); }];
  refresh();

  // Commands from TwoDots; when it goes away (its end of the pipe closes) this process ends too.
  [NSThread detachNewThreadWithBlock:^{
    char buf[256];
    while (fgets(buf, sizeof buf, stdin)) {
      NSString *line = [[NSString stringWithUTF8String:buf] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
      dispatch_async(dispatch_get_main_queue(), ^{ command(line); });
    }
    exit(0);
  }];
  CFRunLoopRun();
}
