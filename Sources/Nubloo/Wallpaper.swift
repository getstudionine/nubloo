import AppKit
import Combine
import NublooCore
import IOKit.ps
import IOKit.pwr_mgt
import QuartzCore

/// One screen's wallpaper: a window behind the desktop icons that lets every click through.
/// The Mac's own wallpaper is never changed; it is there again when Nubloo quits.
@MainActor
final class WallpaperWindow: NSWindow {
    let canvas: WallpaperView

    init(screen: NSScreen, renderer: Renderer, world: World) {
        canvas = WallpaperView(renderer: renderer, world: world)
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        ignoresMouseEvents = true; isReleasedWhenClosed = false; hasShadow = false; animationBehavior = .none
        backgroundColor = .black; canHide = false
        contentView = canvas
        setFrame(screen.frame, display: true)
        orderFrontRegardless()
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class WallpaperView: NSView {
    private let renderer: Renderer, world: World, metal = CAMetalLayer()
    private var link: CADisplayLink?
    private var clock = 40.0, last = 0.0, windDrift = 0.0, music = 0.0, pulse = 0.0
    private var from = SceneKind.sky, to: SceneKind, fade = 1.0
    private var picture: String?, fromTexture: MTLTexture?, toTexture: MTLTexture?
    private var colour = RGB(0.3, 0.9, 0.62), fromTint: [Uniforms.F] = [], toTint: [Uniforms.F]
    /// The sky's own values, worked out twice a second instead of every frame.
    private var moment: Moment, momentAt = 0.0
    /// Glass panels on this screen, in points from its top left.
    var glass: [(frame: CGRect, corner: CGFloat)] = []
    private(set) var frames = 0

    enum Pace { case live, still, stopped }
    /// `still` draws once a minute, for Low Power Mode and Reduce Motion.
    var pace = Pace.stopped { didSet { if pace != oldValue { apply() } } }
    /// Twice as many frames while a widget is dragged, so its glass keeps up.
    var dragging = false { didSet { if dragging != oldValue { apply() } } }
    private var stillTimer: Timer?

    init(renderer: Renderer, world: World) {
        self.renderer = renderer; self.world = world; to = world.scene; from = world.scene; toTint = world.tint; moment = world.moment
        super.init(frame: .zero)
        metal.device = renderer.device; metal.pixelFormat = Renderer.format; metal.framebufferOnly = true
        metal.colorspace = CGColorSpace(name: CGColorSpace.sRGB); metal.isOpaque = true; metal.maximumDrawableCount = 2
        layer = metal; wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        size()
    }

    /// Pixels a point. Nubloo's own scenes are soft, so one is enough, a quarter of the work on a Retina screen.
    /// Pictures are cheap to draw and need every pixel.
    private var density = 1.0
    private func size() {
        density = to == .picture && (fade >= 1 || from == .picture) ? (window?.backingScaleFactor ?? 2) : 1
        let s = CGSize(width: bounds.width * density, height: bounds.height * density)
        if metal.drawableSize != s { metal.contentsScale = density; metal.drawableSize = s }
    }

    private func apply() {
        stillTimer?.invalidate(); stillTimer = nil
        let run = pace == .live || (dragging && pace != .stopped)
        if run, link == nil {
            let l = displayLink(target: self, selector: #selector(tick)); l.add(to: .main, forMode: .common); link = l; last = 0
        }
        setRate(); link?.isPaused = !run
        if !run { last = 0 }
        if pace == .still {
            draw(0)
            stillTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.draw(0) } }
        }
    }

    /// The scenes drift about a pixel a second, so 15 frames look the same as 30 and cost half. Quicker things get more:
    /// one wallpaper fading into another, and the aurora when it moves with music.
    private var rate: Float = 0
    private func setRate() {
        let new: Float = dragging ? 60 : fade < 1 || (to == .aurora && music > 0.02) || pulse > 0.01 || world.ear.listening || world.tune.motion == .lively ? 30 : 15
        guard let link, new != rate || link.preferredFrameRateRange.preferred != new else { return }
        rate = new; link.preferredFrameRateRange = .init(minimum: new, maximum: new, preferred: new)
    }

    /// Draws once now when nothing is moving, after a change in the menu or a widget that was moved.
    func refresh() { if pace == .still { momentAt = 0; fade = 1; to = world.scene; picture = world.picture; toTexture = world.texture; toTint = world.tint; draw(0) } else { momentAt = 0 } }

    func end() { link?.invalidate(); link = nil; stillTimer?.invalidate() }

    @objc private func tick(_ l: CADisplayLink) {
        let step = last == 0 ? 0 : min(l.timestamp - last, 0.1); last = l.timestamp
        draw(step)
    }

    private func draw(_ step: Double) {
        let quick = step * world.tune.speed
        clock += quick; if clock > 36000 { clock = 40 }
        if CACurrentMediaTime() - momentAt > 0.5 { moment = world.moment; momentAt = CACurrentMediaTime() }
        if world.scene != to || world.picture != picture || world.tint != toTint {
            from = to; fromTint = toTint; toTint = world.tint; fromTexture = toTexture; to = world.scene; picture = world.picture; toTexture = world.texture; fade = 0
        }
        fade = min(1, fade + step / 1.4)
        if fade >= 1 { fromTexture = nil }
        size()
        guard bounds.width > 0, let drawable = metal.nextDrawable() else { return }
        windDrift += quick * (0.006 + moment.wind * 0.0006)
        let playing = world.track?.playing == true && world.tune.music
        music += ((playing ? 1 : 0) - music) * min(1, step * 0.8)
        colour += (world.coverColour - colour) * Float(min(1, step * 0.8))
        var u = Uniforms()
        u.res = .init(Float(bounds.width * density), Float(bounds.height * density), Float(clock), Float(density))
        moment.fill(&u, aspect: bounds.width / bounds.height)
        u.extra.y = Float(windDrift); u.music = .init(Float(music), colour.x, colour.y, colour.z)
        u.scene = .init(Float(from.rawValue), Float(to.rawValue), Float(fade), 0); u.extra.w = world.steady ? 1 : 0
        pulse += ((world.ear.listening && world.track?.playing == true ? 1 : 0) - pulse) * min(1, step * 1.6)
        u.setPulse(world.ear.heard, show: pulse, strength: world.tune.strength ?? 1)
        world.tune.fill(&u); u.setTint(from: fromTint, to: toTint); u.setGlass(glass)
        renderer.draw(u, from: fromTexture, to: toTexture, into: drawable.texture, present: drawable); frames += 1
        setRate()
    }
}

/// Keeps one wallpaper on every screen and stops drawing whenever nobody can see it.
@MainActor
final class WallpaperController {
    let renderer: Renderer
    private let world: World
    private(set) var windows: [WallpaperWindow] = []
    private var asleep = false, locked = false
    private var watch: Timer?, bag = Set<AnyCancellable>()
    var gpuCost: Double { renderer.measuring = true; return renderer.lastCost }
    var paused: Bool { get { world.tune.motion == .still } set { world.tune.motion = newValue ? .still : .calm } }
    /// Asks for one frame a minute while the Mac runs on its battery.
    var savesBattery = Settings.savesBattery { didSet { update() } }
    private var onBattery: Bool { IOPSGetProvidingPowerSourceType(nil)?.takeUnretainedValue() as String? == kIOPMBatteryPowerKey }
    var glass: () -> [(frame: CGRect, corner: CGFloat)] = { [] }

    init(renderer: Renderer, world: World) {
        self.renderer = renderer; self.world = world
        let on = { (c: NotificationCenter, n: Notification.Name, f: @escaping (WallpaperController) -> Void) in
            c.publisher(for: n).receive(on: RunLoop.main).sink { [weak self] _ in MainActor.assumeIsolated { if let self { f(self) } } }.store(in: &self.bag)
        }
        on(.default, NSApplication.didChangeScreenParametersNotification) { $0.rebuild() }
        on(.default, NSWindow.didChangeOcclusionStateNotification) { $0.update() }
        on(.default, .NSProcessInfoPowerStateDidChange) { $0.update() }
        let ws = NSWorkspace.shared.notificationCenter
        on(ws, NSWorkspace.screensDidSleepNotification) { $0.asleep = true; $0.update() }
        on(ws, NSWorkspace.screensDidWakeNotification) { $0.asleep = false; $0.update(); $0.world.refreshWeather() }
        on(ws, NSWorkspace.accessibilityDisplayOptionsDidChangeNotification) { $0.update() }
        DistributedNotificationCenter.default().publisher(for: .init("com.apple.screenIsLocked")).receive(on: RunLoop.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.locked = true; self?.update() } }.store(in: &bag)
        DistributedNotificationCenter.default().publisher(for: .init("com.apple.screenIsUnlocked")).receive(on: RunLoop.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.locked = false; self?.update() } }.store(in: &bag)
        world.objectWillChange.receive(on: RunLoop.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.windows.forEach { $0.canvas.refresh() } } }.store(in: &bag)
        world.$tune.map(\.motion).removeDuplicates().dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in MainActor.assumeIsolated { self?.update() } }.store(in: &bag)
        world.$tune.map(\.pulse).removeDuplicates().dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in MainActor.assumeIsolated { self?.update() } }.store(in: &bag)
        world.$track.map { $0?.playing == true }.removeDuplicates().dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in MainActor.assumeIsolated { self?.update() } }.store(in: &bag)
        rebuild()
        // macOS says when a window is fully hidden, but not when only a strip under the menu bar is left.
        watch = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.update() } }
        watch?.tolerance = 0.5
    }

    private func rebuild() {
        let screens = NSScreen.screens
        if windows.map(\.frame) != screens.map(\.frame) {
            windows.forEach { $0.canvas.end(); $0.close() }
            windows = screens.map { WallpaperWindow(screen: $0, renderer: renderer, world: world) }
        }
        placeGlass(); update()
    }

    func placeGlass(dragging: Bool? = nil) {
        let all = glass()
        for w in windows {
            w.canvas.glass = all.filter { $0.frame.intersects(w.frame) }
                .map { (CGRect(x: $0.frame.minX - w.frame.minX, y: w.frame.maxY - $0.frame.maxY, width: $0.frame.width, height: $0.frame.height), $0.corner) }
            if let dragging { w.canvas.dragging = dragging }
            w.canvas.refresh()
        }
    }

    private func update() {
        let still = ProcessInfo.processInfo.isLowPowerModeEnabled || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || paused || (savesBattery && onBattery)
        let covers = asleep || locked ? [] : Self.bigWindows()
        for w in windows {
            let visible = w.occlusionState.contains(.visible) && !asleep && !locked && !Self.covered(w, by: covers)
            w.canvas.pace = !visible ? .stopped : still ? .still : .live
        }
        // Heard only while a song plays and a moving wallpaper is in sight.
        world.ear.want(world.tune.pulse == true && world.track?.playing == true && windows.contains { $0.canvas.pace == .live })
    }

    /// Frames of ordinary app windows, from the top left of the main screen.
    private static func bigWindows() -> [CGRect] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { w in
            guard w[kCGWindowLayer as String] as? Int == 0, (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.95,
                  let b = w[kCGWindowBounds as String] as? NSDictionary else { return nil }
            return CGRect(dictionaryRepresentation: b)
        }
    }

    /// Whether one window hides everything but the menu bar and the Dock's edge.
    private static func covered(_ w: NSWindow, by covers: [CGRect]) -> Bool {
        guard let screen = w.screen, let main = NSScreen.screens.first else { return false }
        return Cover.hides(free: screen.visibleFrame, mainHeight: main.frame.maxY, windows: covers)
    }
}
