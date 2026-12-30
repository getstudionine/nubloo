import AppKit
import SwiftUI

/// The window where a desktop is put together: every widget, as it will look, a click away.
@MainActor
final class Studio {
    private var window: NSWindow?
    private let widgets: WidgetController, renderer: Renderer
    init(widgets: WidgetController, renderer: Renderer) { self.widgets = widgets; self.renderer = renderer }

    /// `quietly` puts it behind everything, for tests.
    func show(quietly: Bool = false) {
        if window == nil {
            let w = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1010, height: 720), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Widget Studio"; w.titlebarAppearsTransparent = true; w.isReleasedWhenClosed = false
            w.contentMinSize = CGSize(width: 800, height: 480); w.appearance = NSAppearance(named: .darkAqua); w.center(); w.setFrameAutosaveName("Studio")
            window = w
        }
        // Made anew each time, so it shows the wallpaper there is now.
        window?.contentView = NSHostingView(rootView: StudioView(widgets: widgets, backdrop: backdrop()))
        if quietly { window?.orderBack(nil) } else { NSApp.activate(); window?.makeKeyAndOrderFront(nil) }
    }

    private func backdrop() -> NSImage? {
        let world = widgets.from.world, size = CGSize(width: 1280, height: 900)
        var u = Uniforms(); u.res = .init(Float(size.width), Float(size.height), 47, 1); u.scene = .init(0, Float(world.scene.rawValue), 1, 0)
        world.moment.fill(&u, aspect: size.width / size.height); u.extra.y = 3.7
        return renderer.image(u, to: world.texture, width: Int(size.width), height: Int(size.height)).map { NSImage(cgImage: $0, size: size) }
    }
}

/// Hold a view's own values (no @State in this build setup).
private final class LookBox: ObservableObject { @Published var look = WidgetLook() }
private final class HoverBox: ObservableObject { @Published var over = false }

struct StudioView: View {
    @ObservedObject var widgets: WidgetController
    let backdrop: NSImage?
    @StateObject private var box = LookBox()
    private var look: WidgetLook { box.look }

    var body: some View {
        VStack(spacing: 0) {
            bar.padding(.horizontal, 24).padding(.top, 38).padding(.bottom, 16)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    ForEach(WidgetGroup.allCases, id: \.self) { g in
                        VStack(alignment: .leading, spacing: 12) {
                            Text(g.title).font(.system(size: 20, weight: .bold))
                            Flow(gap: 18) { ForEach(Design.allCases.filter { $0.group == g }, id: \.self) { Pick(design: $0, look: look, widgets: widgets) } }
                        }
                    }
                }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(.white)
        .background {
            ZStack { if let backdrop { Image(nsImage: backdrop).resizable().aspectRatio(contentMode: .fill).blur(radius: 26, opaque: true) }; Color.black.opacity(0.36) }.ignoresSafeArea()
        }
        .ignoresSafeArea()
    }

    private var bar: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                HStack(spacing: 7) {
                    ForEach(WidgetStyle.allCases, id: \.self) { s in
                        Button { box.look.style = s } label: { chip(s) }.buttonStyle(.plain).help(s.title).accessibilityLabel(s.title)
                            .accessibilityAddTraits(look.style == s ? .isSelected : [])
                    }
                }
                Spacer(minLength: 0)
                Button("Use on All") { widgets.lookForAll(look) }.disabled(widgets.items.isEmpty).help("Gives every widget on your desktop this style, colour and typeface")
                Button("Go Back") { widgets.goBack() }.disabled(widgets.before == nil).help("Returns to the desktop before the last big change")
                Button("Surprise Me") { widgets.surprise() }.buttonStyle(.borderedProminent).help("Puts a new mix on your desktop")
            }
            HStack(spacing: 18) {
                HStack(spacing: 7) {
                    ForEach(WidgetColour.allCases, id: \.self) { c in
                        Button { box.look.colour = c } label: { swatch(c) }.buttonStyle(.plain).help(c.title).accessibilityLabel(c.title)
                            .accessibilityAddTraits(look.colour == c ? .isSelected : [])
                    }
                }
                Picker("Typeface", selection: $box.look.type) { ForEach(WidgetType.allCases, id: \.self) { Text($0.title).fontDesign($0.design) } }.labelsHidden().fixedSize()
            }
        }
    }

    /// A style as a small tile of it, with its accent.
    private func chip(_ s: WidgetStyle) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return ZStack {
            if let p = s.palette {
                shape.fill(LinearGradient(colors: [Color(p.top), Color(p.bottom)], startPoint: .top, endPoint: .bottom)); shape.strokeBorder(.white.opacity(0.25))
                Circle().fill(Color(p.accent)).frame(width: 9)
            } else if s == .glass { shape.fill(.white.opacity(0.22)); shape.strokeBorder(.white.opacity(0.6)) } else { shape.strokeBorder(.white.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [3, 2])) }
            shape.inset(by: -3).stroke(.white, lineWidth: look.style == s ? 2 : 0)
        }.frame(width: 26, height: 26).contentShape(shape.inset(by: -3))
    }

    private func swatch(_ c: WidgetColour) -> some View {
        ZStack {
            if let v = c.rgb { Circle().fill(Color(red: Double(v.x), green: Double(v.y), blue: Double(v.z))) } else {
                let s = look.style.palette?.accent ?? widgets.from.world.sceneColour
                Circle().fill(Color(red: Double(s.x), green: Double(s.y), blue: Double(s.z)))
                Image(systemName: "sparkle").font(.system(size: 10, weight: .bold)).foregroundStyle(.black.opacity(0.7))
            }
            Circle().inset(by: -3).stroke(.white, lineWidth: look.colour == c ? 2 : 0)
        }.frame(width: 20, height: 20).contentShape(Circle().inset(by: -4))
    }
}

private struct Pick: View {
    let design: Design, look: WidgetLook
    @ObservedObject var widgets: WidgetController
    @StateObject private var hover = HoverBox()
    private var over: Bool { hover.over }
    var body: some View {
        let s = design.size.points, count = widgets.items.filter { $0.design == design }.count
        Button { widgets.add(design, look: look) } label: {
            VStack(spacing: 7) {
                WidgetFace(item: WidgetItem(design: design, look: look), from: widgets.from, standIn: true)
                    .allowsHitTesting(false).scaleEffect(0.78).frame(width: s.width * 0.78, height: s.height * 0.78)
                    .scaleEffect(over ? 1.03 : 1).animation(.easeOut(duration: 0.15), value: over)
                HStack(spacing: 5) {
                    Text(design.title).font(.system(size: 12, weight: .medium))
                    if over { Image(systemName: "plus.circle.fill").font(.system(size: 12)) }
                    else if count > 0 { Text(count == 1 ? "On desktop" : "\(count) on desktop").font(.system(size: 11)).opacity(0.65) }
                }.frame(height: 16)
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover.over = $0 }.accessibilityLabel("Add \(design.title) to the desktop")
    }
}

/// Rows that wrap.
private struct Flow: Layout {
    var gap: CGFloat
    private func rows(_ width: CGFloat, _ views: Subviews) -> (size: CGSize, at: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, tall: CGFloat = 0, wide: CGFloat = 0, at: [CGPoint] = []
        for v in views {
            let s = v.sizeThatFits(.unspecified)
            if x > 0, x + s.width > width { x = 0; y += tall + gap; tall = 0 }
            at.append(CGPoint(x: x, y: y)); x += s.width + gap; tall = max(tall, s.height); wide = max(wide, x - gap)
        }
        return (CGSize(width: wide, height: y + tall), at)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { rows(proposal.width ?? 900, subviews).size }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, rows(b.width, subviews).at) { v.place(at: CGPoint(x: b.minX + p.x, y: b.minY + p.y), proposal: .unspecified) }
    }
}
