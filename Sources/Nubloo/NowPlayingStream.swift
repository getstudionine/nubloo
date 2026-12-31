import AppKit

/// What macOS says is playing in any app: a video in Brave, Chrome, Safari, Arc, Firefox or Edge, a podcast, VLC...
/// Read through NowPlaying.dylib (Resources/NowPlayingHelper.m) run by /usr/bin/perl, because since macOS 15.4 the
/// system's Now Playing answers only Apple's own programs. The helper writes a line whenever something changes, so
/// this costs nothing while idle, and it ends by itself when Nubloo quits (its input closes).
@MainActor
final class NowPlayingStream {
    struct Item: Equatable {
        var title: String, artist: String, duration: Double
        /// Where playback was at `at`, moving at `rate` (0 when paused).
        var elapsed: Double, at: Date, rate: Double, playing: Bool
        /// The app it plays in, e.g. com.brave.Browser and "Brave Browser".
        var bundle: String, name: String
        var artHash: Int

        func position(at date: Date) -> Double {
            let p = elapsed + (playing ? date.timeIntervalSince(at) * (rate > 0 ? rate : 1) : 0)
            return max(0, duration > 0 ? min(p, duration) : p)
        }
    }

    private(set) var current: Item?
    /// The cover of `current`, when it has one, as the player sent it.
    private(set) var art: (hash: Int, data: Data, type: String)?
    /// Told when what is playing changes.
    var onChange: (() -> Void)?

    private var process: Process?
    private var input: FileHandle?
    private var buffer = Data()
    private var failures = 0

    /// Perl loads the helper and calls its entry point. Nothing else runs in it.
    private static let loader = #"require DynaLoader; my $l = DynaLoader::dl_load_file($ARGV[0]) or die DynaLoader::dl_error(); my $s = DynaLoader::dl_find_symbol($l, "twodots_run") or die DynaLoader::dl_error(); DynaLoader::dl_install_xsub("main::run", $s); run();"#

    func start() {
        guard process == nil, let lib = Bundle.main.url(forResource: "NowPlaying", withExtension: "dylib"),
              FileManager.default.isExecutableFile(atPath: "/usr/bin/perl") else { return }
        // Writing to a helper that just ended must not end Nubloo.
        signal(SIGPIPE, SIG_IGN)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = ["-e", Self.loader, lib.path]
        let out = Pipe(), inp = Pipe()
        p.standardOutput = out
        p.standardInput = inp
        p.standardError = FileHandle.nullDevice
        out.fileHandleForReading.readabilityHandler = { [weak self] h in
            let data = h.availableData
            DispatchQueue.main.async { self?.take(data) }
        }
        p.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async { self?.ended() }
        }
        do {
            try p.run()
            process = p
            input = inp.fileHandleForWriting
        } catch {
            NSLog("Nubloo: now playing helper did not start: \(error.localizedDescription)")
        }
    }

    /// toggle, play, pause, next, previous, or "seek <seconds>".
    func send(_ command: String) {
        guard let input, let data = (command + "\n").data(using: .utf8) else { return }
        try? input.write(contentsOf: data)
    }

    private func ended() {
        process = nil; input = nil; buffer.removeAll()
        if current != nil { current = nil; art = nil; onChange?() }
        // Started again if it stops (a macOS update can change what it relies on): soon at first, then rarely.
        failures += 1
        guard failures <= 20 else { return }
        let wait = min(60.0, pow(2.0, Double(min(failures, 6))))
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in self?.start() }
    }

    private func take(_ data: Data) {
        guard !data.isEmpty else { return }
        buffer.append(data)
        while let nl = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<nl]
            buffer.removeSubrange(buffer.startIndex...nl)
            if let v = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any] { read(v) }
        }
        // A runaway line (it never should be) is dropped rather than kept growing.
        if buffer.count > 8 * 1024 * 1024 { buffer.removeAll() }
    }

    private func read(_ v: [String: Any]) {
        failures = 0
        func num(_ k: String) -> Double { let n = (v[k] as? NSNumber)?.doubleValue ?? 0; return n.isFinite && n >= 0 ? n : 0 }
        let title = ((v["title"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard v["none"] == nil, !title.isEmpty else {
            if current != nil { current = nil; art = nil; onChange?() }
            return
        }
        let at = num("at")
        let item = Item(title: String(title.prefix(512)), artist: String(((v["artist"] as? String) ?? "").prefix(512)),
                        duration: num("duration"), elapsed: num("elapsed"), at: at > 0 ? Date(timeIntervalSince1970: at) : Date(),
                        rate: num("rate"), playing: (v["playing"] as? NSNumber)?.boolValue ?? false,
                        bundle: (v["bundle"] as? String) ?? "", name: (v["name"] as? String) ?? "",
                        artHash: (v["artHash"] as? NSNumber)?.intValue ?? 0)
        if let b64 = v["art"] as? String, let data = Data(base64Encoded: b64) {
            let type = (v["artType"] as? String).flatMap { ["image/jpeg", "image/png", "image/heic", "image/webp"].contains($0) ? $0 : nil } ?? "image/jpeg"
            art = (item.artHash, data, type)
        } else if item.artHash == 0 {
            art = nil
        }
        guard item != current else { return }
        current = item
        onChange?()
    }
}
