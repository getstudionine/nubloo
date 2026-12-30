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

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var world: World!, wallpaper: WallpaperController!, widgets: WidgetController!, studio: Studio!, item: NSStatusItem!

    func applicationDidFinishLaunching(_ n: Notification) {
        do {
            let renderer = try Renderer()
            world = World(renderer: renderer); wallpaper = WallpaperController(renderer: renderer, world: world)
            widgets = WidgetController(from: Sources(world: world, stats: Stats(), agenda: Agenda())); studio = Studio(widgets: widgets, renderer: renderer)
        } catch {
            let a = NSAlert(); a.messageText = "Drift can't draw on this Mac"; a.informativeText = error.localizedDescription; a.runModal()
            NSApp.terminate(nil); return
        }
        wallpaper.glass = { [weak self] in self?.widgets.glass ?? [] }
        widgets.onChange = { [weak self] dragging in self?.wallpaper.placeGlass(dragging: dragging) }
        widgets.show(); world.start()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "water.waves", accessibilityDescription: "Drift")
        let menu = NSMenu(); menu.delegate = self; item.menu = menu
        if let i = CommandLine.arguments.firstIndex(of: "--use"), let s = Setup.here.first(where: { $0.id == CommandLine.arguments.last }), i > 0 { use(s) }
        if CommandLine.arguments.contains("--try") { Trial.run(widgets) }
        if CommandLine.arguments.contains("--studio") { studio.show(quietly: true) }
        if CommandLine.arguments.contains("--pause") { wallpaper.paused = true }
        if CommandLine.arguments.contains("--report") { report() }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(.sectionHeader(title: "Setups"))
        for s in Setup.here { add(menu, s.name, false, tip: s.line) { $0.use(s) } }
        if NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.studionine.cooper") == nil {
            add(menu, "Get Cooper for the Matching Dock…", false) { _ in NSWorkspace.shared.open(URL(string: "https://getstudionine.com/cooper")!) }
        }
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "Wallpaper"))
        for s in SceneKind.drawn { add(menu, s.title, world.scene == s, tip: s.about) { $0.world.show(s) } }
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "Your Pictures"))
        for p in Pictures.all() { add(menu, Pictures.title(p), world.picture == p) { $0.world.show(picture: p) } }
        add(menu, "Add Pictures…", false) { $0.addPictures() }
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "Widgets"))
        add(menu, "Widget Studio…", false) { $0.studio.show() }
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
        menu.addItem(withTitle: "Quit Drift", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    /// The wallpaper and the widgets of a setup. Its dock is Cooper's to change.
    private func use(_ s: Setup) {
        world.tryTime = s.time
        if let p = s.picture { world.show(picture: p) } else { world.show(s.scene) }
        widgets.replace(s.widgets(in: widgets.area))
    }

    private func addPictures() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.image]; panel.allowsMultipleSelection = true
        panel.message = "Drift keeps its own copy of the pictures you choose."
        NSApp.activate()
        guard panel.runModal() == .OK else { return }
        do {
            let names = try panel.urls.map(Pictures.add)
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
app.setActivationPolicy(.accessory)
app.run()
