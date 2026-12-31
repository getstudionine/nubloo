import NublooCore
import SwiftUI

/// Three panels: the wallpapers, the desktop as it is now, and how it looks and moves.
struct MainView: View {
    @ObservedObject var model: GalleryModel
    @ObservedObject var world: World
    @ObservedObject var thumbs: Thumbs
    @ObservedObject var widgets: WidgetController

    var body: some View {
        HStack(spacing: 8) {
            LibraryPanel(model: model, world: world, thumbs: thumbs).frame(width: 276).panel()
            VStack(spacing: 8) {
                Desk(model: model, world: world, widgets: widgets).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                if model.picking { Picker_(model: model, widgets: widgets).frame(height: 310).transition(.move(edge: .bottom).combined(with: .opacity)) }
            }.frame(maxWidth: .infinity)
            SidePanel(model: model, world: world, thumbs: thumbs, widgets: widgets).frame(width: 280).panel()
        }
        .padding(8).foregroundStyle(ink).tint(accent)
        .background(Color(white: 0.905)).ignoresSafeArea()
        .dropDestination(for: URL.self) { files, _ in model.drop(files) }
    }
}

private let ink = Color(red: 0.10, green: 0.11, blue: 0.13)
private extension View {
    func panel() -> some View { background(.white).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)) }
    func box() -> some View { padding(14).frame(maxWidth: .infinity, alignment: .leading).overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.black.opacity(0.06))) }
}
private struct Heading: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View { Text(text.uppercased()).font(.system(size: 10.5, weight: .bold)).kerning(0.7).foregroundStyle(ink.opacity(0.5)).accessibilityAddTraits(.isHeader) }
}
private struct Tabs<T: Hashable>: View {
    let all: [(T, String)]; @Binding var on: T
    var body: some View {
        HStack(spacing: 16) {
            ForEach(all, id: \.0) { t, name in
                Button { on = t } label: {
                    VStack(spacing: 7) {
                        Text(name).font(.system(size: 13, weight: on == t ? .bold : .medium)).foregroundStyle(ink.opacity(on == t ? 1 : 0.42)).fixedSize()
                        Capsule().fill(on == t ? accent : .clear).frame(height: 2)
                    }.fixedSize().contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(on == t ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }.overlay(alignment: .bottom) { Rectangle().fill(.black.opacity(0.06)).frame(height: 1).offset(y: 0.5) }
    }
}
private struct Tool: View {
    let symbol: String, name: String, run: () -> Void
    var body: some View {
        Button(action: run) { Image(systemName: symbol).font(.system(size: 14, weight: .medium)).foregroundStyle(ink.opacity(0.65)).frame(width: 28, height: 28).contentShape(Rectangle()) }
            .buttonStyle(.plain).help(name).accessibilityLabel(name)
    }
}

// MARK: Left

private struct LibraryPanel: View {
    @ObservedObject var model: GalleryModel
    @ObservedObject var world: World
    @ObservedObject var thumbs: Thumbs
    @FocusState private var typing: Bool
    private var now: Wall? {
        if let w = model.walls.first(where: { $0.id == world.current }) { return w }
        guard world.scene == .sky else { return nil }   // a time and weather of the user's own that no card has
        let t = world.tryTime?.rawValue, w = world.tryWeather?.rawValue
        return Wall(id: "sky:\(t ?? "now"):\(w ?? "now")", name: "Your Sky", line: "", group: .sky, kind: .sky, time: world.tryTime, weather: world.tryWeather)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Spacer()
                Tool(symbol: "plus", name: "Add pictures") { model.addPictures() }
                Tool(symbol: "gearshape", name: "Settings") { model.settings.toggle() }
                    .popover(isPresented: $model.settings, arrowEdge: .bottom) { SettingsView(model: model, world: world) }
            }.frame(height: 40)
            current.padding(.bottom, 16)
            Tabs(all: GalleryModel.Library.allCases.map { ($0, $0.title) }, on: $model.library)
            search.padding(.top, 12).padding(.bottom, 4)
            list
        }
        .padding(.horizontal, 14)
        .onChange(of: model.finding) { typing = true }
    }

    private var current: some View {
        HStack(spacing: 10) {
            Color(white: 0.85).frame(width: 40, height: 40).overlay { if let i = now.flatMap({ thumbs.images[$0.id] }) { Image(decorative: i, scale: 1).resizable().aspectRatio(contentMode: .fill) } }
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(now?.name ?? "Wallpaper").font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(world.trouble ?? (world.loading != nil ? "Getting the full photo…" : now?.picture.flatMap(Photos.id) != nil ? now!.line : "On your desktop")).font(.system(size: 11)).foregroundStyle(ink.opacity(0.5)).help(now?.line ?? "")
            }.lineLimit(2)
            Spacer(minLength: 0)
            if let now, now.id == world.current { heart(now) }
        }
        .padding(9).background(Color(white: 0.955), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onAppear { if let now { thumbs.want(now) } }.onChange(of: now?.id) { if let now { thumbs.want(now) } }
    }
    private func heart(_ w: Wall) -> some View {
        let on = model.liked.contains(w.id)
        return Tool(symbol: on ? "heart.fill" : "heart", name: on ? "Remove from liked" : "Add to liked") { model.like(w) }
    }

    private var search: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(ink.opacity(0.4))
            TextField("Search", text: $model.words).textFieldStyle(.plain).focused($typing).onExitCommand { model.words = ""; typing = false }
            if !model.words.isEmpty { Button { model.words = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(ink.opacity(0.35)) }.buttonStyle(.plain).accessibilityLabel("Clear search") }
        }
        .font(.system(size: 12.5)).padding(.horizontal, 9).frame(height: 29).background(Color(white: 0.955), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(typing ? accent.opacity(0.6) : .clear))
    }

    @ViewBuilder private var list: some View {
        let shown = model.shown
        if shown.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: !model.words.isEmpty ? "magnifyingglass" : model.library == .liked ? "heart" : "photo.on.rectangle.angled").font(.system(size: 26)).foregroundStyle(ink.opacity(0.3))
                Text(!model.words.isEmpty ? "Nothing matches “\(model.words)”" : model.library == .liked ? "Nothing liked yet" : "No pictures yet").font(.system(size: 13, weight: .semibold))
                if model.words.isEmpty {
                    Text(model.library == .liked ? "Point at a wallpaper and click its heart." : "Drop pictures anywhere in this window. They stay on this Mac.").font(.system(size: 11.5)).foregroundStyle(ink.opacity(0.55))
                    if model.library == .pictures { Button("Add Pictures…") { model.addPictures() }.controlSize(.small).padding(.top, 4) }
                }
            }.multilineTextAlignment(.center).padding(12).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if let p = model.photos.problem, model.library == .wallpapers { Text(p).font(.system(size: 11.5)).foregroundStyle(ink.opacity(0.55)).padding(.top, 6) }
                    ForEach(Wall.Group.allCases, id: \.self) { g in
                        let part = shown.filter { $0.group == g }
                        if !part.isEmpty {
                            if model.library != .pictures { Heading(g.title).padding(.top, 6) }
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                                ForEach(part) { Card(wall: $0, model: model, on: world.current == $0.id, over: model.over == $0.id, image: thumbs.images[$0.id]) }
                            }
                        }
                    }
                }.padding(.vertical, 8)
            }.scrollIndicators(.never)
        }
    }
}

private struct Card: View {
    let wall: Wall, model: GalleryModel, on: Bool, over: Bool, image: CGImage?
    private var liked: Bool { model.liked.contains(wall.id) }
    var body: some View {
        Button { model.world.show(wall) } label: {
            VStack(spacing: 6) {
                Color(white: 0.9).frame(height: 72)
                    .overlay { if let image { Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fill) } }
                    // Pointed at, a drawn wallpaper moves as it will on the desktop.
                    .overlay { if over, wall.picture == nil { LivePreview(wall: wall, model: model) } }
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay { if model.world.loading == wall.id { ProgressView().controlSize(.small).padding(7).background(.regularMaterial, in: Circle()) } }
                Text(wall.name).font(.system(size: 11.5, weight: on ? .bold : .medium)).lineLimit(1).padding(.bottom, 2)
            }
            .padding(5).background(on ? accent.opacity(0.09) : over ? Color(white: 0.965) : .white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? accent : .black.opacity(0.06), lineWidth: on ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help("\(wall.name): \(wall.line)")
        .overlay(alignment: .topTrailing) {
            if liked || over {
                Button { model.like(wall) } label: {
                    Image(systemName: liked ? "heart.fill" : "heart").font(.system(size: 10, weight: .bold)).foregroundStyle(.white).frame(width: 22, height: 22).background(.black.opacity(0.38), in: Circle()).contentShape(Circle())
                }.buttonStyle(.plain).padding(9).help(liked ? "Remove from liked" : "Add to liked").accessibilityLabel(liked ? "Remove \(wall.name) from liked" : "Add \(wall.name) to liked")
            }
        }
        .onHover { inside in if inside { model.over = wall.id } else if model.over == wall.id { model.over = nil } }
        .onAppear { model.thumbs.want(wall) }
        .contextMenu {
            Button(liked ? "Remove from Liked" : "Add to Liked") { model.like(wall) }
            if wall.group == .pictures, let p = wall.picture {
                Button("Use with Matching Widgets") { model.match(p) }
                Divider()
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Pictures.folder.appendingPathComponent(p)]) }
                Button("Move to Trash") { model.remove(wall) }
            }
        }
        .accessibilityLabel("\(wall.name), \(wall.line)").accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: Middle

/// The desktop, small: the same wallpaper engine, with the widgets where they are. They can be moved here too.
private struct Desk: View {
    @ObservedObject var model: GalleryModel
    @ObservedObject var world: World
    @ObservedObject var widgets: WidgetController

    var body: some View {
        GeometryReader { g in
            let area = widgets.area, top = 46.0, k = min((g.size.width - 24) / area.width, (g.size.height - top - 58) / area.height), left = (g.size.width - area.width * k) / 2
            let place = { (f: CGRect) in CGRect(x: left + f.minX * k, y: top + f.minY * k, width: f.width * k, height: f.height * k) }
            ZStack(alignment: .topLeading) {
                Engine(world: world, renderer: model.renderer, glass: widgets.items.filter { $0.look.style == .glass }.map { (place($0.frame), $0.design.corner * k) }, tune: world.tune, scene: world.current)
                    .contentShape(Rectangle()).onTapGesture { model.chosen = nil }
                ForEach(widgets.items) { item in
                    let f = place(item.frame), s = item.design.size.points
                    WidgetFace(item: item, from: widgets.from, stage: Stage(size: CGSize(width: g.size.width / k, height: g.size.height / k), origin: CGPoint(x: left / k, y: top / k))).frame(width: s.width, height: s.height).allowsHitTesting(false).scaleEffect(k).frame(width: f.width, height: f.height)
                        .overlay { if model.chosen == item.id { RoundedRectangle(cornerRadius: item.design.corner * k + 3, style: .continuous).inset(by: -4).strokeBorder(.white, lineWidth: 2) } }
                        .contentShape(Rectangle())
                        .onTapGesture { model.chosen = model.chosen == item.id ? nil : item.id; model.side = .widgets }
                        .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named("desk"))
                            .onChanged { d in
                                let from = model.dragFrom ?? CGPoint(x: item.x, y: item.y); model.dragFrom = from
                                widgets.move(item.id, to: CGPoint(x: from.x + d.translation.width / k, y: from.y + d.translation.height / k), done: false)
                            }
                            .onEnded { d in
                                let from = model.dragFrom ?? CGPoint(x: item.x, y: item.y); model.dragFrom = nil
                                widgets.move(item.id, to: CGPoint(x: from.x + d.translation.width / k, y: from.y + d.translation.height / k), done: true)
                            })
                        .contextMenu { Button("Remove \(item.design.title)") { widgets.remove(item.id) } }
                        .offset(x: f.minX, y: f.minY).accessibilityElement(children: .ignore).accessibilityLabel("\(item.design.title) widget").accessibilityAddTraits(.isButton)
                }
            }.coordinateSpace(name: "desk")
        }
        .overlay(alignment: .topLeading) { round("shuffle", "Surprise me") { model.surprise() }.padding(12) }
        .overlay(alignment: .topTrailing) {
            let still = world.tune.motion == .still
            round(still ? "play.fill" : "pause.fill", still ? "Start motion" : "Pause motion") { world.tune.motion = still ? .calm : .still }.padding(12)
        }
        .overlay(alignment: .bottom) {
            Button { withAnimation(.easeOut(duration: 0.22)) { model.picking.toggle() } } label: {
                Label(model.picking ? "Close Picker" : "Widget Picker", systemImage: model.picking ? "chevron.down" : "square.grid.2x2").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 15).frame(height: 34).background(.black.opacity(0.42), in: Capsule()).contentShape(Capsule())
            }.buttonStyle(.plain).padding(14)
        }
    }
    private func round(_ symbol: String, _ name: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: symbol).font(.system(size: 12, weight: .bold)).foregroundStyle(.white).frame(width: 32, height: 32).background(.black.opacity(0.35), in: Circle()).contentShape(Circle()) }
            .buttonStyle(.plain).help(name).accessibilityLabel(name)
    }
}

private struct Engine: NSViewRepresentable {
    let world: World, renderer: Renderer, glass: [(frame: CGRect, corner: CGFloat)], tune: World.Tune, scene: String?
    func makeNSView(context: Context) -> WallpaperView { WallpaperView(renderer: renderer, world: world) }
    func updateNSView(_ v: WallpaperView, context: Context) {
        v.glass = glass; let c = context.coordinator; c.view = v; c.still = tune.motion == .still
        DispatchQueue.main.async { c.set(); v.refresh() }
    }
    func makeCoordinator() -> Watch { Watch() }
    /// Lets it move only while the window can be seen.
    @MainActor final class Watch: NSObject {
        weak var view: WallpaperView?; var still = false
        override init() {
            super.init()
            NotificationCenter.default.addObserver(self, selector: #selector(changed), name: NSWindow.didChangeOcclusionStateNotification, object: nil)
        }
        @objc private func changed(_ n: Notification) { if n.object as? NSWindow === view?.window { set() } }
        func set() { view?.pace = still || view?.window?.occlusionState.contains(.visible) != true ? .still : .live }
    }
    static func dismantleNSView(_ v: WallpaperView, coordinator: Watch) { v.end() }
}

/// Every widget, under the desktop. A click adds one.
private struct Picker_: View {
    @ObservedObject var model: GalleryModel
    @ObservedObject var widgets: WidgetController
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Heading("Widgets"); Spacer()
                Text(widgets.items.count == 1 ? "1 on your desktop" : "\(widgets.items.count) on your desktop").font(.system(size: 11.5)).foregroundStyle(ink.opacity(0.55))
                if !widgets.items.isEmpty { Button("Remove all") { widgets.replace([]) }.controlSize(.small) }
                if widgets.before != nil { Button("Undo") { widgets.goBack() }.controlSize(.small) }
                Button("Surprise me") { widgets.surprise() }.controlSize(.small)
            }.padding(.horizontal, 14).frame(height: 40)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(WidgetGroup.allCases, id: \.self) { g in
                        Text(g.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(ink.opacity(0.7))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), spacing: 12)], spacing: 12) {
                            ForEach(Design.allCases.filter { $0.group == g }, id: \.self) { d in item(d) }
                        }
                    }
                }.padding(.horizontal, 14).padding(.bottom, 14)
            }
        }
    }
    private func item(_ d: Design) -> some View {
        let s = d.size.points, k = min(0.44, 80 / s.height, 150 / s.width), on = widgets.items.contains { $0.design == d }
        return Button { widgets.add(d, look: model.look) } label: {
            VStack(spacing: 6) {
                WidgetFace(item: WidgetItem(design: d, look: model.look), from: widgets.from, standIn: true).frame(width: s.width, height: s.height).allowsHitTesting(false).scaleEffect(k)
                    .frame(width: s.width * k, height: s.height * k).frame(maxWidth: .infinity).frame(height: 88)
                    .background(LinearGradient(colors: [Color(red: 0.22, green: 0.34, blue: 0.42), Color(red: 0.13, green: 0.20, blue: 0.28)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                HStack(spacing: 4) { if on { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(accent) }; Text(d.title).font(.system(size: 11.5, weight: .medium)) }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Add \(d.title) to the desktop")
    }
}

// MARK: Right

private struct SidePanel: View {
    @ObservedObject var model: GalleryModel
    @ObservedObject var world: World
    @ObservedObject var thumbs: Thumbs
    @ObservedObject var widgets: WidgetController

    var body: some View {
        VStack(spacing: 0) {
            Tabs(all: GalleryModel.Side.allCases.map { ($0, $0.title) }, on: $model.side).padding(.top, 16)
            ScrollView {
                VStack(spacing: 10) {
                    switch model.side { case .wallpaper: wallpaper; case .widgets: look; case .setups: setups }
                }.padding(.vertical, 12)
            }.scrollIndicators(.never)
        }.padding(.horizontal, 12)
    }

    @ViewBuilder private var wallpaper: some View {
        VStack(alignment: .leading, spacing: 10) {
            Heading("Motion")
            HStack(spacing: 8) {
                tile("Still", "pause.circle", world.tune.motion == .still) { world.tune.motion = .still }
                tile("Calm", "wind", world.tune.motion == .calm) { world.tune.motion = .calm }
                tile("Lively", "hare", world.tune.motion == .lively) { world.tune.motion = .lively }
            }
        }.box()
        if world.scene == .sky {
            VStack(alignment: .leading, spacing: 10) {
                Heading("Sky")
                choice("Time", World.TryTime.allCases.map { ($0, $0.rawValue.capitalized) }, $world.tryTime)
                choice("Weather", World.TryWeather.allCases.map { ($0, $0.rawValue.capitalized) }, $world.tryWeather)
            }.box()
        } else if !world.tint.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Heading("Colours")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 9) {
                    swatch(world.wall?.tint ?? [], nil)
                    ForEach(Wall.palettes.indices, id: \.self) { swatch(Wall.palettes[$0], $0) }
                }
            }.box()
        }
        PulseBox(world: world, ear: world.ear)
        VStack(alignment: .leading, spacing: 12) {
            Heading("Picture")
            slider("Brightness", $world.tune.brightness, 0.4...1.2); slider("Colour", $world.tune.colour, 0...1.5)
        }.box()
        VStack(alignment: .leading, spacing: 12) {
            Heading("Appearance")
            if world.scene != .sky { toggle("React to music", $world.tune.music) }
            toggle("Soft focus", $world.tune.soft); toggle("Dark edges", $world.tune.edges); toggle("Film grain", $world.tune.grain)
        }.box()
        if world.tune != World.Tune() { Button("Reset") { world.tune = World.Tune() }.controlSize(.small) }
    }

    @ViewBuilder private var look: some View {
        let l = model.shownLook, one = widgets.items.first { $0.id == model.chosen }
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(one?.design.title ?? "New widgets").font(.system(size: 13, weight: .semibold))
                Text(one == nil ? "Click a widget to change just that one." : "Drag it to move it.").font(.system(size: 11)).foregroundStyle(ink.opacity(0.55))
            }
            Spacer(minLength: 4)
            if let one { Button("Remove") { widgets.remove(one.id); model.chosen = nil }.controlSize(.small) }
        }.box()
        if let one, one.design == .note {
            VStack(alignment: .leading, spacing: 8) {
                Heading("Text")
                TextEditor(text: Binding { one.text ?? "" } set: { t in widgets.edit(one.id) { $0.text = t } }).font(.system(size: 13)).scrollContentBackground(.hidden)
                    .padding(6).frame(height: 92).background(Color(white: 0.955), in: RoundedRectangle(cornerRadius: 8, style: .continuous)).accessibilityLabel("Note text")
            }.box()
        }
        if let one, one.design == .photo || one.design == .photoWide {
            VStack(alignment: .leading, spacing: 8) {
                Heading("Photo")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(model.mine) { w in
                        Button { widgets.edit(one.id) { $0.picture = w.picture } } label: {
                            Color(white: 0.9).aspectRatio(1, contentMode: .fit).overlay { if let i = thumbs.images[w.id] { Image(decorative: i, scale: 1).resizable().aspectRatio(contentMode: .fill) } }
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(one.picture == w.picture ? accent : .clear, lineWidth: 2))
                        }.buttonStyle(.plain).accessibilityLabel(w.name).onAppear { thumbs.want(w) }
                    }
                    Button { model.addPhoto(to: one.id) } label: {
                        Color(white: 0.955).aspectRatio(1, contentMode: .fit).overlay { Image(systemName: "plus").foregroundStyle(ink.opacity(0.6)) }.clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }.buttonStyle(.plain).accessibilityLabel("Add a photo")
                }
            }.box()
        }
        VStack(alignment: .leading, spacing: 10) {
            Heading("Style")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 9) {
                ForEach(WidgetStyle.allCases, id: \.self) { s in
                    Button { model.restyle { $0.style = s } } label: { chip(s, l.style == s) }.buttonStyle(.plain).help(s.title).accessibilityLabel(s.title).accessibilityAddTraits(l.style == s ? .isSelected : [])
                }
            }
        }.box()
        VStack(alignment: .leading, spacing: 10) {
            Heading("Accent")
            HStack(spacing: 0) {
                ForEach(WidgetColour.allCases, id: \.self) { c in
                    let v = c.rgb ?? l.style.palette?.accent ?? world.sceneColour
                    Button { model.restyle { $0.colour = c } } label: { dot(Color(v), l.colour == c, spark: c == .auto) }.buttonStyle(.plain).help(c.title).accessibilityLabel(c.title).accessibilityAddTraits(l.colour == c ? .isSelected : [])
                    if c != WidgetColour.allCases.last { Spacer(minLength: 0) }
                }
            }
        }.box()
        VStack(alignment: .leading, spacing: 10) {
            Heading("Typeface")
            HStack(spacing: 6) {
                ForEach(WidgetType.allCases, id: \.self) { t in
                    Button { model.restyle { $0.type = t } } label: {
                        VStack(spacing: 3) { Text("Ag").font(.system(size: 18, weight: .semibold, design: t.design)); Text(t.title).font(.system(size: 9.5, weight: .medium)) }
                            .frame(maxWidth: .infinity).frame(height: 50).background(l.type == t ? accent.opacity(0.13) : Color(white: 0.955), in: RoundedRectangle(cornerRadius: 9, style: .continuous)).foregroundStyle(l.type == t ? accent : ink)
                    }.buttonStyle(.plain).accessibilityAddTraits(l.type == t ? .isSelected : [])
                }
            }
        }.box()
        if !widgets.items.isEmpty { Button("Use This Look on All") { widgets.lookForAll(l) }.controlSize(.small) }
    }

    @ViewBuilder private var setups: some View {
        VStack(spacing: 8) {
            Text("Make widgets in the colours of your wallpaper, with your other pictures in the photo widgets.").font(.system(size: 11.5)).foregroundStyle(ink.opacity(0.6)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Button("Match Widgets to Wallpaper") { if let p = model.world.picture { model.match(p) } }.controlSize(.small).disabled(model.world.picture == nil)
                .help(model.world.picture == nil ? "Choose a photo or one of your pictures first" : "Your widgets now can be put back below")
        }.frame(maxWidth: .infinity).box()
        ForEach(Setup.here, id: \.id) { s in
            let w = Wall(id: "setup:" + s.id, name: s.name, line: s.line, group: .sky, kind: s.scene, time: s.time, weather: s.scene == .sky ? .clear : nil, picture: s.picture)
            Button { model.use(s) } label: {
                VStack(alignment: .leading, spacing: 7) {
                    Color(white: 0.9).frame(height: 110).overlay { if let i = thumbs.images[w.id] { Image(decorative: i, scale: 1).resizable().aspectRatio(contentMode: .fill) } }
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    Text(s.name).font(.system(size: 13, weight: .semibold)).padding(.horizontal, 3)
                    if !s.line.isEmpty { Text(s.line).font(.system(size: 11)).foregroundStyle(ink.opacity(0.55)).padding(.horizontal, 3).multilineTextAlignment(.leading) }
                }.padding(6).padding(.bottom, 4).frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.black.opacity(0.07))).contentShape(Rectangle())
            }.buttonStyle(.plain).onAppear { thumbs.want(w) }
        }
        Text("A setup changes the wallpaper and the widgets together.").font(.system(size: 11)).foregroundStyle(ink.opacity(0.55)).multilineTextAlignment(.center)
        if widgets.before != nil { Button("Put My Widgets Back") { widgets.goBack() }.controlSize(.small) }
    }

    private func tile(_ name: String, _ symbol: String, _ on: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: 6) { Image(systemName: symbol).font(.system(size: 17)); Text(name).font(.system(size: 11, weight: .semibold)) }
                .frame(maxWidth: .infinity).frame(height: 60).foregroundStyle(on ? accent : ink.opacity(0.75)).background(on ? accent.opacity(0.13) : Color(white: 0.955), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func swatch(_ t: [Uniforms.F], _ index: Int?) -> some View {
        let on = world.tune.palette == index, c = t.map { Color(RGB($0.x, $0.y, $0.z)) }
        return Button { world.tune.palette = index } label: {
            Circle().fill(LinearGradient(colors: c, startPoint: .top, endPoint: .bottom)).frame(width: 22, height: 22).overlay(Circle().inset(by: -3).stroke(on ? accent : .clear, lineWidth: 2)).padding(3)
        }.buttonStyle(.plain).help(index == nil ? "Its own colours" : "Colours \(index! + 1)").accessibilityLabel(index == nil ? "Its own colours" : "Colours \(index! + 1)").accessibilityAddTraits(on ? .isSelected : [])
    }
    private func dot(_ c: Color, _ on: Bool, spark: Bool) -> some View {
        Circle().fill(c).overlay(Circle().strokeBorder(.black.opacity(0.1))).frame(width: 20, height: 20)
            .overlay { if spark { Image(systemName: "sparkle").font(.system(size: 9, weight: .bold)).foregroundStyle(.black.opacity(0.65)) } }
            .overlay(Circle().inset(by: -3).stroke(on ? accent : .clear, lineWidth: 2)).padding(3)
    }
    private func chip(_ s: WidgetStyle, _ on: Bool) -> some View {
        let r = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return ZStack {
            if let p = s.palette { r.fill(LinearGradient(colors: [Color(p.top), Color(p.bottom)], startPoint: .top, endPoint: .bottom)); r.strokeBorder(.black.opacity(0.1)); Circle().fill(Color(p.accent)).frame(width: 9) }
            else if s == .glass { r.fill(LinearGradient(colors: [Color(white: 0.93), Color(white: 0.78)], startPoint: .topLeading, endPoint: .bottomTrailing)); r.strokeBorder(.white, lineWidth: 1.5); r.strokeBorder(.black.opacity(0.12), lineWidth: 0.5) }
            else if s == .shade { r.fill(Color(red: 0.10, green: 0.16, blue: 0.34).opacity(0.22)); Text("A").font(.system(size: 14, weight: .bold)).foregroundStyle(Color(red: 0.07, green: 0.12, blue: 0.30)) }
            else { r.strokeBorder(ink.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [3, 2])) }
            r.inset(by: -3).stroke(on ? accent : .clear, lineWidth: 2)
        }.frame(width: 28, height: 28).padding(2).contentShape(Rectangle())
    }
    private func slider(_ name: String, _ v: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        VStack(spacing: 4) {
            HStack { Text(name).font(.system(size: 12.5, weight: .medium)); Spacer(); Text("\(Int((v.wrappedValue * 100).rounded()))%").font(.system(size: 12)).monospacedDigit().foregroundStyle(ink.opacity(0.6)) }
            Slider(value: v, in: range).controlSize(.small).labelsHidden().accessibilityLabel(name)
        }
    }
    private func toggle(_ name: String, _ on: Binding<Bool>) -> some View {
        HStack { Text(name).font(.system(size: 13, weight: .medium)); Spacer(); Toggle(name, isOn: on).labelsHidden().toggleStyle(.switch).controlSize(.small) }
    }
    private func choice<T: Hashable>(_ name: String, _ all: [(T, String)], _ on: Binding<T?>) -> some View {
        HStack {
            Text(name).font(.system(size: 13, weight: .medium)); Spacer()
            Picker(name, selection: on) { Text("Now").tag(T?.none); ForEach(all, id: \.0) { Text($0.1).tag(T?.some($0.0)) } }.labelsHidden().fixedSize().controlSize(.small)
        }
    }
}

/// Light that moves with the music, and why it is dark when it should not be.
private struct PulseBox: View {
    @ObservedObject var world: World
    @ObservedObject var ear: Ear
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Heading("Pulse")
            HStack {
                Text("Move with the music").font(.system(size: 13, weight: .medium))
                Spacer(minLength: 4)
                Toggle("Move with the music", isOn: Binding { world.tune.pulse == true } set: { world.tune.pulse = $0 }).labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            if world.tune.pulse == true {
                HStack {
                    Text("Strength").font(.system(size: 13, weight: .medium))
                    Slider(value: Binding { world.tune.strength ?? 1 } set: { world.tune.strength = $0 }, in: 0.3...1.6).controlSize(.small).accessibilityLabel("Pulse strength")
                }
            }
            Text(line).font(.system(size: 11)).foregroundStyle(ink.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
            if world.tune.pulse == true, ear.trouble == .silent {
                Button("Open Privacy Settings…") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!) }.controlSize(.small)
            }
        }.box()
    }
    private var line: String {
        guard world.tune.pulse == true else { return "Light rises from the bottom of your wallpaper with the bass, voices and drums, in the colour of the cover." }
        switch ear.trouble {
        case .old: return "Pulse needs macOS 14.2 or later."
        case .failed: return "Pulse can’t listen to this sound output. It tries again by itself."
        case .silent: return "Nothing heard yet. Allow Nubloo under System Audio Recording, or turn the song up."
        case nil:
            if world.tune.motion == .still { return "Paused, because Motion is set to Still." }
            return ear.listening ? "Listening to the song. The sound is never kept or sent anywhere." : "Starts when a song plays. macOS asks once to let Nubloo hear what your Mac plays."
        }
    }
}
