import AppKit
import NublooCore

/// `--try`: drives the widgets on the desktop without a pointer, prints what is wrong, and quits.
/// It changes the saved widgets, so save and restore the settings around it (scripts/try.sh does).
@MainActor
enum Trial {
    static func run(_ w: WidgetController) {
        var bad = 0
        func check(_ name: String, _ ok: Bool) { print(ok ? "ok    \(name)" : "FAIL  \(name)"); if !ok { bad += 1 } }
        func apart(_ all: [WidgetItem]) -> Bool {
            !all.indices.contains { i in all.indices.contains { $0 > i && all[i].frame.intersects(all[$0].frame) } }
        }
        w.replace([])
        check("an empty desktop has no glass", w.glass.isEmpty)
        let some: [Design] = [.dayArc, .dial, .player, .year, .week, .gauges, .moon, .cell]
        for d in some { w.add(d, look: WidgetLook()) }
        check("added widgets have windows", w.items.allSatisfy { w.window($0.id)?.isVisible == true })
        check("added widgets do not overlap", apart(w.items))
        check("each glass one has its panel, the dial a round one", w.glass.count == some.count && w.glass[1].corner == 82)

        let dial = w.items[1], home = dial.frame.origin, win = w.window(dial.id)!, start = win.frame.origin
        win.setFrameOrigin(CGPoint(x: start.x + 9, y: start.y - 8)); w.drop(win)
        check("dropped a little off, it lines up again", w.items[1].frame.origin == home)
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))   // it slides there
        check("its window is there too", win.frame.origin == start)
        win.setFrameOrigin(CGPoint(x: start.x + 45, y: start.y)); w.drop(win)
        check("dropped far from any line, it stays", abs(w.items[1].x - home.x - 45) < 1)

        w.change(dial.id) { $0.style = .paper; $0.type = .serif }
        check("a paper one has no glass", w.glass.count == some.count - 1)
        check("its menu has every choice", w.options(dial.id)?.items.compactMap(\.submenu).map { $0.items.count } ==
              [WidgetStyle.allCases.count, WidgetColour.allCases.count, WidgetType.allCases.count, Design.allCases.filter { $0.size == .small }.count - 1])
        let was = w.items
        w.remove(dial.id); check("removed", w.items.count == some.count - 1 && w.window(dial.id) == nil)
        w.goBack(); check("and brought back as it was", w.items == was && w.window(dial.id) != nil)

        let saved = UserDefaults.standard.data(forKey: "widgets").flatMap(WidgetController.read)
        check("saved as shown", saved == w.items)
        check("an unknown design is skipped, the rest kept", WidgetController.read(Data(String(data: try! JSONEncoder().encode(was), encoding: .utf8)!
            .replacingOccurrences(of: "\"moon\"", with: "\"fromTheFuture\"").utf8))?.count == some.count - 1)

        check("the old dark style is now night", (try? JSONDecoder().decode(WidgetLook.self, from: Data(#"{"style":"ink","colour":"auto","type":"standard"}"#.utf8)))?.style == .night)

        let hues: [(RGB, WidgetStyle)] = [([0.8, 0.1, 0.1], .crimson), ([0.9, 0.6, 0.2], .apricot), ([0.2, 0.7, 0.3], .cream), ([0.2, 0.4, 0.9], .paper), ([0.6, 0.3, 0.9], .lilac), ([0.9, 0.3, 0.7], .rose), ([0.5, 0.5, 0.5], .paper)]
        check("each colour finds its style", hues.allSatisfy { Match.styles(for: $0.0).accent == $0.1 })

        for (name, area) in [("a big screen", CGSize(width: 1920, height: 1050)), ("a MacBook Air", CGSize(width: 1470, height: 880)), ("a small one", CGSize(width: 1280, height: 770))] {
            let bounds = CGRect(origin: .zero, size: area)
            check("surprises fit \(name)", (0..<200).allSatisfy { _ in
                let s = Arranger.surprise(in: area); return s.count >= 3 && apart(s) && s.allSatisfy { bounds.contains($0.frame) } && Set(s.map(\.design)).count == s.count
            })
            for n in 0...3 {
                let s = Match.widgets(for: [0.8, 0.1, 0.1], photos: Array(["a.jpg", "b.jpg", "c.jpg"].prefix(n)), in: area)
                check("a match with \(n) photos fits \(name)", apart(s) && s.allSatisfy { bounds.contains($0.frame) } && s.compactMap(\.picture).count == n)
            }
            for setup in Setup.shipped { let s = setup.widgets(in: area); check("\(setup.name) fits \(name)", apart(s) && s.allSatisfy { bounds.contains($0.frame) }) }
        }
        print(bad == 0 ? "all passed" : "\(bad) failed"); fflush(stdout); exit(bad == 0 ? 0 : 1)
    }
}
