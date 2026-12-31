import AppKit

if let i = CommandLine.arguments.firstIndex(of: "--shots"), CommandLine.arguments.count > i + 1 {
    do { try Shots.run(CommandLine.arguments[i + 1]); exit(0) } catch { print("\(error)"); exit(1) }
}

if let i = CommandLine.arguments.firstIndex(of: "--setups"), CommandLine.arguments.count > i + 1 {
    do { try MainActor.assumeIsolated { try SetupPictures.run(CommandLine.arguments[i + 1]) }; exit(0) } catch { print("\(error)"); exit(1) }
}

if let i = CommandLine.arguments.firstIndex(of: "--widgets"), CommandLine.arguments.count > i + 1 {
    do { try MainActor.assumeIsolated { try SetupPictures.sheet(CommandLine.arguments[i + 1]) }; exit(0) } catch { print("\(error)"); exit(1) }
}

if let i = CommandLine.arguments.firstIndex(of: "--pulse"), CommandLine.arguments.count > i + 1 {
    do { try MainActor.assumeIsolated { try Shots.pulse(CommandLine.arguments[i + 1]) }; exit(0) } catch { print("\(error)"); exit(1) }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var world: World!, wallpaper: WallpaperController!, widgets: WidgetController!, item: NSStatusItem!, gallery: Gallery!

    func applicationDidFinishLaunching(_ n: Notification) {
        do {
            let renderer = try Renderer()
            world = World(renderer: renderer); wallpaper = WallpaperController(renderer: renderer, world: world)
            widgets = WidgetController(from: Sources(world: world, stats: Stats(), agenda: Agenda()))
        } catch {
            let a = NSAlert(); a.messageText = "Nubloo can't draw on this Mac"; a.informativeText = error.localizedDescription; a.runModal()
            NSApp.terminate(nil); return
        }
        wallpaper.glass = { [weak self] in self?.widgets.glass ?? [] }
        widgets.onChange = { [weak self] dragging in self?.wallpaper.placeGlass(dragging: dragging) }
        widgets.show(); world.start()
        gallery = Gallery(world: world, wallpaper: wallpaper, widgets: widgets)
        gallery.model.addPictures = { [weak self] in self?.addPictures() }
        gallery.model.use = { [weak self] in self?.use($0) }
        MainMenu.install(self, open: #selector(openGallery), add: #selector(addFromMenu), find: #selector(find), settings: #selector(openSettings))
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "water.waves", accessibilityDescription: "Nubloo")
        let menu = NSMenu(); menu.delegate = self; item.menu = menu
        // Opened by a person, the window shows. Opened by the Mac at login, only the wallpaper does.
        let event = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = event?.eventID == kAEOpenApplication && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if CommandLine.arguments.contains("--studio") { gallery.model.picking = true; gallery.model.side = .widgets }
        if CommandLine.arguments.contains(where: ["--quiet", "--studio"].contains) { gallery.show(quietly: true) }
        else if !atLogin, !CommandLine.arguments.contains(where: ["--try", "--report"].contains) { gallery.show() }
        if let i = CommandLine.arguments.firstIndex(of: "--press") { gallery.press(Array(CommandLine.arguments[(i + 1)...])) }
        if let i = CommandLine.arguments.firstIndex(of: "--use"), let s = Setup.here.first(where: { $0.id == CommandLine.arguments.last }), i > 0 { use(s) }
        if CommandLine.arguments.contains("--try") { Trial.run(widgets) }
        if CommandLine.arguments.contains("--pause") { wallpaper.paused = true }
        if CommandLine.arguments.contains("--report") { report() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool { gallery?.show(); return false }
    @objc private func openGallery() { gallery.show() }
    @objc private func openSettings() { gallery.show(); gallery.model.settings = true }
    @objc private func find() { gallery.show(); gallery.model.finding += 1 }
    @objc private func addFromMenu() { addPictures() }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add(menu, "Open Nubloo", false) { $0.gallery.show() }
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "Setups"))
        for s in Setup.here { add(menu, s.name, false, tip: s.line) { $0.use(s) } }
        if NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.studionine.cooper") == nil {
            add(menu, "Get Cooper for the Matching Dock…", false) { _ in NSWorkspace.shared.open(URL(string: "https://getstudionine.com/cooper")!) }
        }
        menu.addItem(.separator())
        // The favourites, or a few to start with. The rest are in the window.
        let liked = gallery.model.walls.filter { gallery.model.liked.contains($0.id) }
        menu.addItem(.sectionHeader(title: liked.isEmpty ? "Wallpapers" : "Favourites"))
        for w in liked.isEmpty ? Array(gallery.model.walls.prefix(6)) : liked { add(menu, w.name, world.current == w.id, tip: w.line) { $0.world.show(w) } }
        add(menu, "Next Wallpaper", false) { $0.gallery.model.surprise() }
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "Widgets"))
        add(menu, "Add Widgets…", false) { $0.gallery.model.picking = true; $0.gallery.model.side = .widgets; $0.gallery.show() }
        add(menu, "Surprise Me", false, tip: "Puts a new mix of widgets on your desktop") { $0.widgets.surprise() }
        if widgets.before != nil { add(menu, "Go Back to the Last Desktop", false) { $0.widgets.goBack() } }
        if !widgets.items.isEmpty { add(menu, "Remove All Widgets", false) { $0.widgets.replace([]) } }
        menu.addItem(.separator())
        let time = sub(menu, "Sky Time")
        add(time, "Now", world.tryTime == nil) { $0.world.tryTime = nil }
        for t in World.TryTime.allCases { add(time, t.rawValue.capitalized, world.tryTime == t) { $0.world.tryTime = t } }
        let sky = sub(menu, "Sky Weather")
        add(sky, "Now", world.tryWeather == nil) { $0.world.tryWeather = nil }
        for t in World.TryWeather.allCases { add(sky, t.rawValue.capitalized, world.tryWeather == t) { $0.world.tryWeather = t } }
        add(menu, "Pause Motion", wallpaper.paused) { $0.wallpaper.paused.toggle() }
        menu.addItem(.separator())
        if let p = world.place {
            add(menu, "Weather for \(p.name) by Open-Meteo", false) { _ in NSWorkspace.shared.open(URL(string: "https://open-meteo.com")!) }
        }
        menu.addItem(withTitle: "Quit Nubloo", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    /// The wallpaper and the widgets of a setup. Its dock is Cooper's to change.
    private func use(_ s: Setup) {
        world.tryTime = s.time
        if s.id == "crimson", let p = world.picture, Photos.id(p) == nil {} else if let p = s.picture { world.show(picture: p) } else { world.show(s.scene) }
        widgets.replace(s.widgets(in: widgets.area))
    }

    private func addPictures() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.image]; panel.allowsMultipleSelection = true
        panel.message = "Nubloo keeps its own copy of the pictures you choose."
        NSApp.activate()
        guard panel.runModal() == .OK else { return }
        do {
            let names = try panel.urls.map(Pictures.add)
            gallery.model.reload()
            if let last = names.last { world.show(picture: last) }
        } catch { NSAlert(error: error).runModal() }
    }

    private func add(_ m: NSMenu, _ title: String, _ on: Bool, tip: String? = nil, _ run: @escaping (AppDelegate) -> Void) {
        MenuAction.add(m, title, on: on, tip: tip) { [unowned self] in run(self) }
    }
    private func sub(_ m: NSMenu, _ title: String) -> NSMenu { MenuAction.sub(m, title) }

    /// `--report`: prints once a second what is drawn, for tests.
    private func report() {
        setvbuf(stdout, nil, _IOLBF, 0)
        var before: [Int] = []
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let now = self.wallpaper.windows.map(\.canvas.frames)
                let fps = zip(now, before.count == now.count ? before : now).map { $0 - $1 }; before = now
                print("fps", fps, "gpu", String(format: "%.1f ms", self.wallpaper.gpuCost), "shows", self.world.picture ?? self.world.scene.title, "pace", self.wallpaper.windows.map { "\($0.canvas.pace)" }, "weather", self.world.weather?.words ?? "none",
                      "playing", self.world.track.map { $0.playing } as Any, "cpu", self.widgets.from.stats.cpu, "memory", self.widgets.from.stats.memory, "disk", self.widgets.from.stats.disk, "battery", self.widgets.from.stats.battery?.level as Any, "sun", self.world.sun(at: Date()).elevation.rounded())
            }
        }
    }
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(Settings.inDock ? .regular : .accessory)
app.run()
