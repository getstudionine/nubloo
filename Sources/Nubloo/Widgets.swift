import AppKit
import Combine
import NublooCore
import SwiftUI

/// A menu item that runs a closure.
final class MenuAction: NSObject {
    private let run: () -> Void
    private init(_ run: @escaping () -> Void) { self.run = run }
    @objc private func go() { run() }
    @discardableResult
    static func add(_ menu: NSMenu, _ title: String, on: Bool = false, enabled: Bool = true, tip: String? = nil, _ run: @escaping () -> Void) -> NSMenuItem {
        let a = MenuAction(run), i = NSMenuItem(title: title, action: enabled ? #selector(go) : nil, keyEquivalent: "")
        i.target = a; i.representedObject = a; i.state = on ? .on : .off; i.toolTip = tip; menu.addItem(i); return i
    }
    static func sub(_ menu: NSMenu, _ title: String) -> NSMenu {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: ""), s = NSMenu(); i.submenu = s; menu.addItem(i); return s
    }
}

/// A widget on the desktop, above the icons. A glass one is drawn by the wallpaper under it; this window holds the rest.
@MainActor
final class WidgetWindow: NSPanel {
    let id: UUID
    init(id: UUID) {
        self.id = id
        super.init(contentRect: CGRect(x: 0, y: 0, width: 10, height: 10), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        isOpaque = false; backgroundColor = .clear; hasShadow = false; hidesOnDeactivate = false; canHide = false
        isReleasedWhenClosed = false; isMovableByWindowBackground = true; animationBehavior = .none
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class WidgetHost: NSHostingView<WidgetFace> {
    var options: () -> NSMenu? = { nil }
    override var mouseDownCanMoveWindow: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func rightMouseDown(with event: NSEvent) { if let m = options() { NSMenu.popUpContextMenu(m, with: event, for: self) } }
}

@MainActor
final class WidgetController: NSObject, ObservableObject, NSWindowDelegate {
    let from: Sources
    private let store = UserDefaults.standard
    @Published private(set) var items: [WidgetItem] = []
    /// How the desktop was before the last big change, to go back to.
    @Published private(set) var before: [WidgetItem]?
    private var windows: [UUID: WidgetWindow] = [:]
    /// Told when a panel appears, goes or moves; true while one is being dragged.
    var onChange: ((Bool) -> Void)?
    private var settle: Timer?, sliding = false

    init(from: Sources) {
        self.from = from; super.init()
        if let d = store.data(forKey: "widgets"), let saved = Self.read(d) { items = saved } else { items = Setup.start.widgets(in: area) }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.show() }
        }
    }

    /// A design this version doesn't know is left out; the others stay.
    static func read(_ data: Data) -> [WidgetItem]? {
        struct Lenient: Decodable { var item: WidgetItem?; init(from d: Decoder) throws { item = try? WidgetItem(from: d) } }
        return (try? JSONDecoder().decode([Lenient].self, from: data))?.compactMap(\.item)
    }

    // MARK: The free area of the main screen, which places are counted from

    private var free: CGRect { NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 860) }
    var area: CGSize { free.size }
    private func onScreen(_ f: CGRect) -> CGRect { CGRect(x: free.minX + f.minX, y: free.maxY - f.maxY, width: f.width, height: f.height) }
    private func offScreen(_ f: CGRect) -> CGRect { CGRect(x: f.minX - free.minX, y: free.maxY - f.maxY, width: f.width, height: f.height) }

    /// The glass panels and how round they are.
    var glass: [(frame: CGRect, corner: CGFloat)] {
        items.filter { $0.look.style == .glass }.compactMap { i in windows[i.id].map { ($0.frame, i.design.corner) } }
    }

    // MARK: Changing them

    func add(_ design: Design, look: WidgetLook) {
        let p = Arranger.free(design.size.points, among: items.map(\.frame), in: area)
        items.append(WidgetItem(design: design, look: look, x: p.x, y: p.y)); save()
        if design == .upNext || design == .planner { from.agenda.ask() }
        if design == .reminders { from.agenda.askReminders() }
    }
    func edit(_ id: UUID, _ change: (inout WidgetItem) -> Void) { if let i = items.firstIndex(where: { $0.id == id }) { change(&items[i]); save() } }
    func remove(_ id: UUID) { before = items; items.removeAll { $0.id == id }; save() }
    func change(_ id: UUID, _ edit: (inout WidgetLook) -> Void) { if let i = items.firstIndex(where: { $0.id == id }) { edit(&items[i].look); save() } }
    func lookForAll(_ look: WidgetLook) { before = items; for i in items.indices { items[i].look = look }; save() }
    /// Moves one from the window's small desktop. `done` lines it up with the others and keeps it.
    func move(_ id: UUID, to p: CGPoint, done: Bool) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        let s = items[i].frame.size
        items[i].x = min(max(0, p.x), max(0, area.width - s.width)); items[i].y = min(max(0, p.y), max(0, area.height - s.height))
        if done { let q = Arranger.snap(items[i].frame, to: items.filter { $0.id != id }.map(\.frame)); items[i].x = q.x; items[i].y = q.y; save() } else { show() }
    }
    func replace(_ new: [WidgetItem]) { before = items; items = new; save() }
    func surprise() { replace(Arranger.surprise(in: area)) }
    func goBack() { if let b = before { before = items; items = b; save() } }

    private func save() { if let d = try? JSONEncoder().encode(items) { store.set(d, forKey: "widgets") }; show() }

    // MARK: Windows

    func show() {
        for (id, w) in windows where !items.contains(where: { $0.id == id }) { w.delegate = nil; w.close(); windows[id] = nil }
        for item in items {
            let w = windows[item.id] ?? WidgetWindow(id: item.id), new = windows[item.id] == nil
            windows[item.id] = w; w.delegate = nil
            var f = onScreen(item.frame)
            if !NSScreen.screens.contains(where: { let v = $0.visibleFrame.intersection(f); return v.width > 50 && v.height > 40 }) {
                // Its screen is gone. Shown on this one for now; its own place is kept for when the screen is back.
                f = onScreen(CGRect(origin: Arranger.free(item.frame.size, among: items.filter { $0.id != item.id }.map(\.frame), in: area), size: item.frame.size))
            }
            w.setFrame(f, display: true)
            let face = WidgetFace(item: item, from: from)
            if let host = w.contentView as? WidgetHost { host.rootView = face } else {
                let host = WidgetHost(rootView: face); host.sizingOptions = []
                host.options = { [weak self] in self?.options(item.id) }; w.contentView = host
            }
            w.delegate = self
            if new { w.orderFrontRegardless() }
        }
        from.stats.running = items.contains { $0.design.needsStats }
        from.agenda.running = items.contains { [.upNext, .planner, .reminders].contains($0.design) }
        onChange?(false)
    }

    func options(_ id: UUID) -> NSMenu? {
        guard let item = items.first(where: { $0.id == id }) else { return nil }
        let m = NSMenu()
        m.addItem(.sectionHeader(title: item.design.title))
        let style = MenuAction.sub(m, "Style"), colour = MenuAction.sub(m, "Colour"), type = MenuAction.sub(m, "Typeface")
        for s in WidgetStyle.allCases { MenuAction.add(style, s.title, on: item.look.style == s) { [weak self] in self?.change(id) { $0.style = s } } }
        for c in WidgetColour.allCases { MenuAction.add(colour, c.title, on: item.look.colour == c) { [weak self] in self?.change(id) { $0.colour = c } } }
        for t in WidgetType.allCases { MenuAction.add(type, t.title, on: item.look.type == t) { [weak self] in self?.change(id) { $0.type = t } } }
        let swap = MenuAction.sub(m, "Swap For")
        for d in Design.allCases where d.size == item.design.size && d != item.design {
            MenuAction.add(swap, "\(d.title) (\(d.group.title))") { [weak self] in
                guard let self, let i = items.firstIndex(where: { $0.id == id }) else { return }
                items[i].design = d; save(); if d == .upNext || d == .planner { from.agenda.ask() }; if d == .reminders { from.agenda.askReminders() }
            }
        }
        m.addItem(.separator())
        MenuAction.add(m, "Use This Look on All") { [weak self] in self?.lookForAll(item.look) }
        MenuAction.add(m, "Remove") { [weak self] in self?.remove(id) }
        return m
    }

    func windowDidMove(_ n: Notification) {
        guard !sliding, let w = n.object as? WidgetWindow else { return }
        onChange?(true)
        wait(for: w)
    }

    /// Once the button is up: lines the widget up and keeps its place.
    private func wait(for w: WidgetWindow) {
        settle?.invalidate()
        settle = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: false) { [weak self, weak w] _ in
            MainActor.assumeIsolated {
                guard let self, let w else { return }
                if NSEvent.pressedMouseButtons & 1 != 0 { return self.wait(for: w) }
                self.drop(w)
            }
        }
    }

    func drop(_ w: WidgetWindow) {
        guard let i = items.firstIndex(where: { $0.id == w.id }) else { return }
        let p = Arranger.snap(offScreen(w.frame), to: items.filter { $0.id != w.id }.map(\.frame))
        items[i].x = p.x; items[i].y = p.y
        if let d = try? JSONEncoder().encode(items) { store.set(d, forKey: "widgets") }
        sliding = true
        NSAnimationContext.runAnimationGroup({ c in
            c.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.16; w.animator().setFrame(onScreen(items[i].frame), display: true)
        }, completionHandler: { [weak self] in MainActor.assumeIsolated { self?.sliding = false; self?.onChange?(false) } })
    }

    func window(_ id: UUID) -> WidgetWindow? { windows[id] }
}
