import AppKit
import Combine
import NublooCore
import ServiceManagement
import SwiftUI

enum Settings {
    static var inDock: Bool {
        get { UserDefaults.standard.object(forKey: "inDock") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "inDock") }
    }
    static var savesBattery: Bool {
        get { UserDefaults.standard.bool(forKey: "savesBattery") }
        set { UserDefaults.standard.set(newValue, forKey: "savesBattery") }
    }
}

/// Nubloo's main window: every wallpaper, by group or by search, one click from the desktop.
@MainActor
final class Gallery {
    let model: GalleryModel
    private var window: NSWindow?
    init(world: World, wallpaper: WallpaperController, widgets: WidgetController) { model = GalleryModel(world: world, wallpaper: wallpaper, widgets: widgets) }

    /// `quietly` puts it behind everything, for tests.
    func show(quietly: Bool = false) {
        model.reload(); model.thumbs.renew(); model.photos.load(keeping: model.liked)
        if window == nil {
            let w = PanelWindow(contentRect: CGRect(x: 0, y: 0, width: 1260, height: 780), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Nubloo"; w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true; w.isReleasedWhenClosed = false
            w.contentMinSize = CGSize(width: 1040, height: 600); w.appearance = NSAppearance(named: .aqua); w.center(); w.setFrameAutosaveName("Main")
            w.contentView = NSHostingView(rootView: MainView(model: model, world: model.world, thumbs: model.thumbs, widgets: model.widgets))
            window = w
        }
        if quietly { window?.orderBack(nil) } else { NSApp.activate(); window?.makeKeyAndOrderFront(nil) }
    }

    /// For tests: `--press x,y x,y` clicks those points of the window, from its top left, with events only this window gets.
    func press(_ points: [String]) {
        for (i, s) in points.enumerated() {
            let n = s.split(separator: ",").compactMap { Double($0) }; guard n.count == 2 else { continue }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3 + Double(i) * 2) { [self] in
                guard let w = window else { return }
                let at = CGPoint(x: n[0], y: w.frame.height - n[1])
                for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    if let e = NSEvent.mouseEvent(with: t, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { w.sendEvent(e) }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in print("pressed \(s): library \(model.library), side \(model.side), picking \(model.picking), widgets \(model.widgets.items.count), tune \(model.world.tune), shows \(model.world.current ?? "none"), settings \(model.settings)"); fflush(stdout) }
            }
        }
    }
}

/// Keeps the three window buttons inside the first panel.
private final class PanelWindow: NSWindow {
    override func layoutIfNeeded() { super.layoutIfNeeded(); place() }
    override func update() { super.update(); place() }
    private func place() {
        for (i, k) in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].enumerated() {
            guard let b = standardWindowButton(k), let bar = b.superview else { continue }
            let at = CGPoint(x: 21 + CGFloat(i) * 20, y: bar.bounds.height - 28 - b.frame.height / 2)
            if b.frame.origin != at { b.setFrameOrigin(at) }
        }
    }
}

@MainActor
final class GalleryModel: ObservableObject {
    let world: World, thumbs: Thumbs, renderer: Renderer
    private let wallpaper: WallpaperController
    enum Library: String, CaseIterable { case wallpapers, pictures, liked; var title: String { ["Wallpapers", "My pictures", "Liked"][Self.allCases.firstIndex(of: self)!] } }
    enum Side: String, CaseIterable { case wallpaper, widgets, setups; var title: String { rawValue.capitalized } }
    @Published var library = Library.wallpapers
    @Published var side = Side.wallpaper
    /// Whether the widget picker is open under the desktop.
    @Published var picking = false
    @Published var chosen: UUID?
    /// How the next widget will look.
    @Published var look = WidgetLook()
    var dragFrom: CGPoint?
    private var follow: AnyCancellable?
    @Published var words = ""
    @Published var settings = false
    @Published var over: String?
    /// Goes up when the search field should take the keyboard.
    @Published var finding = 0
    @Published private(set) var mine: [Wall] = []
    @Published private(set) var liked = Set(UserDefaults.standard.stringArray(forKey: "liked") ?? [])
    @Published private(set) var problem: String?
    var addPictures = {}, use: (Setup) -> Void = { _ in }

    let widgets: WidgetController
    init(world: World, wallpaper: WallpaperController, widgets: WidgetController) {
        self.world = world; self.wallpaper = wallpaper; self.widgets = widgets; renderer = wallpaper.renderer; thumbs = Thumbs(world: world, renderer: renderer); reload()
        follow = photos.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
    }

    let photos = Photos()
    var walls: [Wall] { photos.walls + Wall.live + mine }
    var shown: [Wall] {
        walls.filter { w in
            (words.isEmpty || w.matches(words)) && (library == .liked ? liked.contains(w.id) : (w.group == .pictures) == (library == .pictures))
        }
    }
    func reload() { let now = Wall.mine(); if now != mine { mine = now } }
    func like(_ w: Wall) {
        if liked.remove(w.id) == nil { liked.insert(w.id) }
        UserDefaults.standard.set(liked.sorted(), forKey: "liked")
    }
    /// Widgets in the colours of a picture, with the user's other pictures in the photo widgets.
    func match(_ file: String) {
        if world.picture != file { world.show(picture: file) }
        let others = mine.compactMap(\.picture).filter { $0 != file }.shuffled(), area = widgets.area
        Task {
            let c = await Task.detached(priority: .userInitiated) { Pictures.colour(file) }.value
            widgets.replace(Match.widgets(for: c, photos: Array(others.prefix(3)), in: area))
        }
    }
    func surprise() { if let w = walls.filter({ $0.id != world.current }).randomElement() { world.show(w) } }

    /// Moves the user's picture to the Trash, from where it can be put back.
    func remove(_ w: Wall) {
        guard let p = w.picture else { return }
        if world.picture == p { world.show(Wall.all[0]) }
        NSWorkspace.shared.recycle([Pictures.folder.appendingPathComponent(p)]) { _, error in
            Task { @MainActor in
                if let error { NSAlert(error: error).runModal() } else { self.liked.remove(w.id); UserDefaults.standard.set(self.liked.sorted(), forKey: "liked"); self.thumbs.forget(w.id) }
                self.reload()
            }
        }
    }
    /// Copies a photo in for one widget. The wallpaper stays as it is.
    func addPhoto(to id: UUID) {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.image]; panel.message = "Nubloo keeps its own copy of the photo you choose."
        guard panel.runModal() == .OK, let u = panel.url else { return }
        do { let n = try Pictures.add(u); reload(); widgets.edit(id) { $0.picture = n } } catch { NSAlert(error: error).runModal() }
    }
    func drop(_ files: [URL]) -> Bool {
        let good = files.filter { NSImage(contentsOf: $0) != nil }; guard !good.isEmpty else { return false }
        do { let names = try good.map(Pictures.add); reload(); library = .pictures; if let n = names.last { world.show(picture: n) }; return true }
        catch { NSAlert(error: error).runModal(); return false }
    }

    /// The chosen widget's look, or the one the next widget gets.
    var shownLook: WidgetLook { widgets.items.first { $0.id == chosen }?.look ?? look }
    func restyle(_ edit: (inout WidgetLook) -> Void) {
        if let c = chosen, widgets.items.contains(where: { $0.id == c }) { widgets.change(c, edit) } else { edit(&look) }
    }
    var savesBattery: Bool { get { Settings.savesBattery } set { objectWillChange.send(); Settings.savesBattery = newValue; wallpaper.savesBattery = newValue } }
    var inDock: Bool {
        get { Settings.inDock }
        set {
            objectWillChange.send(); Settings.inDock = newValue; NSApp.setActivationPolicy(newValue ? .regular : .accessory)
            if !newValue { DispatchQueue.main.async { NSApp.activate() } }   // leaving the Dock hides the window otherwise
        }
    }
    var atLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send(); problem = nil
            do { if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { problem = error.localizedDescription }
        }
    }
}

let accent = Color(red: 0.80, green: 0.33, blue: 0.17)

/// The wallpaper itself, small and moving, only while the pointer is on its card.
struct LivePreview: NSViewRepresentable {
    let wall: Wall, model: GalleryModel
    func makeNSView(context: Context) -> PreviewView { PreviewView(wall: wall, world: model.world, renderer: model.renderer) }
    func updateNSView(_ v: PreviewView, context: Context) {}
    static func dismantleNSView(_ v: PreviewView, coordinator: ()) { v.end() }
}

final class PreviewView: NSView {
    private let wall: Wall, world: World, renderer: Renderer, metal = CAMetalLayer()
    private var link: CADisplayLink?, start = 0.0
    init(wall: Wall, world: World, renderer: Renderer) {
        self.wall = wall; self.world = world; self.renderer = renderer
        super.init(frame: .zero)
        metal.device = renderer.device; metal.pixelFormat = Renderer.format; metal.colorspace = CGColorSpace(name: CGColorSpace.sRGB); metal.isOpaque = true
        layer = metal; wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() {
        guard window != nil, link == nil else { return }
        let l = displayLink(target: self, selector: #selector(tick)); l.preferredFrameRateRange = .init(minimum: 30, maximum: 30, preferred: 30); l.add(to: .main, forMode: .common); link = l
    }
    func end() { link?.invalidate(); link = nil }
    @objc private func tick(_ l: CADisplayLink) {
        guard bounds.width > 0 else { return }
        if start == 0 { start = l.timestamp }
        let s = CGSize(width: bounds.width * 2, height: bounds.height * 2); if metal.drawableSize != s { metal.drawableSize = s }
        guard let d = metal.nextDrawable() else { return }
        // A little faster than the desktop, so the movement can be seen at this size. It starts where the still picture was taken.
        renderer.draw(wall.uniforms(world, width: s.width, height: s.height, clock: 47 + (l.timestamp - start) * 2.5), into: d.texture, present: d)
    }
}

struct SettingsView: View {
    @ObservedObject var model: GalleryModel
    @ObservedObject var world: World
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Settings").font(.system(size: 15, weight: .bold))
            row("Open at login", nil, Binding { model.atLogin } set: { model.atLogin = $0 })
            if let p = model.problem { Text(p).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            row("Show in the Dock", "Nubloo is always in the menu bar.", Binding { model.inDock } set: { model.inDock = $0 })
            Divider()
            row("Save battery", "One frame a minute when not plugged in.", Binding { model.savesBattery } set: { model.savesBattery = $0 })
            Text("Nubloo stops drawing by itself when windows cover the desktop.").font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.padding(16).frame(width: 290)
    }
    private func row(_ name: String, _ line: String?, _ on: Binding<Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) { Text(name).font(.system(size: 13)); if let line { Text(line).font(.system(size: 11)).foregroundStyle(.secondary) } }
            Spacer()
            Toggle(name, isOn: on).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }
}

/// The menus at the top of the screen, while Nubloo is in front.
@MainActor
enum MainMenu {
    static func install(_ target: AnyObject, open: Selector, add: Selector, find: Selector, settings: Selector) {
        let bar = NSMenu()
        func menu(_ title: String, _ items: [(String, Selector, String, AnyObject?)?]) {
            let m = NSMenu(title: title), i = NSMenuItem(title: title, action: nil, keyEquivalent: ""); i.submenu = m; bar.addItem(i)
            for x in items { if let x { let n = NSMenuItem(title: x.0, action: x.1, keyEquivalent: x.2); n.target = x.3; m.addItem(n) } else { m.addItem(.separator()) } }
        }
        menu("Nubloo", [("About Nubloo", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), "", nil), nil, ("Settings…", settings, ",", target), nil,
                       ("Hide Nubloo", #selector(NSApplication.hide(_:)), "h", nil), ("Quit Nubloo", #selector(NSApplication.terminate(_:)), "q", nil)])
        menu("File", [("Open Gallery", open, "0", target), ("Add Pictures…", add, "o", target), nil, ("Close Window", #selector(NSWindow.performClose(_:)), "w", nil)])
        menu("Edit", [("Undo", Selector(("undo:")), "z", nil), ("Redo", Selector(("redo:")), "Z", nil), nil, ("Cut", #selector(NSText.cut(_:)), "x", nil), ("Copy", #selector(NSText.copy(_:)), "c", nil),
                      ("Paste", #selector(NSText.paste(_:)), "v", nil), ("Select All", #selector(NSText.selectAll(_:)), "a", nil), nil, ("Find", find, "f", target)])
        menu("Window", [("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m", nil), ("Zoom", #selector(NSWindow.performZoom(_:)), "", nil)])
        NSApp.mainMenu = bar; NSApp.windowsMenu = bar.items.last?.submenu
    }
}
