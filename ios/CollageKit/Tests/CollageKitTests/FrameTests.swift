import Foundation
import Testing
@testable import CollageKit

@Suite struct FrameTests {
    static let aspects = CanvasSize.presets.map(\.aspect)

    @Test func thereIsAFrameForEveryCount() {
        #expect(Frames.all.count >= 80)
        #expect(Set(Frames.all.map(\.id)).count == Frames.all.count)
        for n in 1...11 { #expect(!Frames.forCount(n).isEmpty, "\(n) photos") }
        #expect(Frames.maxCount == 11)
    }

    @Test(arguments: Frames.all.map(\.id)) func cellsFillTheCanvasOnce(_ id: String) {
        let f = Frames.find(id)
        for a in Self.aspects {
            let l = f.layout(aspect: a)
            #expect(l.cells.count == f.count)
            #expect(l.cells.allSatisfy { $0.area > 0.01 })
            for c in l.cells { let b = c.box; #expect(b.x > -1e-6 && b.y > -1e-6 && b.maxX < 1 + 1e-6 && b.maxY < 1 + 1e-6) }
            let flats = l.cells.map { $0.flat(40) }
            var dice = Dice(s: 42), gaps = 0, overlaps = 0
            for _ in 0..<3000 {
                let p = Pt(.random(in: 0...1, using: &dice), .random(in: 0...1, using: &dice))
                let n = flats.filter { Outline.inside($0, p) }.count
                if n == 0 { gaps += 1 }
                if n > 1 { overlaps += 1 }
            }
            #expect(overlaps == 0, "\(id) at \(a)")
            if f.full { #expect(gaps == 0, "\(id) at \(a)") }
        }
    }

    @Test(arguments: Frames.all.map(\.id)) func bordersRunOnlyBetweenCells(_ id: String) {
        let f = Frames.find(id), l = f.layout(aspect: 0.8)
        let lines = l.separators.flatMap { $0 }
        let apart = ["arches", "bubbles", "prints"].contains { id.hasPrefix($0) } // these lie apart on the background
        #expect(!apart || lines.isEmpty)
        if f.count > 1, !apart { #expect(l.separators.allSatisfy { !$0.isEmpty }, "every cell touches another") }
        for s in lines {
            let p = s.flat()
            for edge in [p.allSatisfy { $0.x < 1e-6 }, p.allSatisfy { $0.x > 1 - 1e-6 }, p.allSatisfy { $0.y < 1e-6 }, p.allSatisfy { $0.y > 1 - 1e-6 }] {
                #expect(!edge, "a border on the canvas edge")
            }
        }
    }

    @Test func hexagonsKeepTheirShape() {
        for a in Self.aspects {
            let b = Frames.find("hexagons-3").layout(aspect: a).cells[0].box
            #expect(abs(b.aspect * a - 2 / 3.0.squareRoot()) < 1e-6)
        }
    }

    /// Draws every frame, to check by eye: SHEET=file.svg swift test --filter sheet
    @Test func sheet() throws {
        guard let out = ProcessInfo.processInfo.environment["SHEET"] else { return }
        let sizes: [(Double, Double)] = [(160, 200), (160, 160), (200, 112)]
        var svg = "", y = 10.0
        for f in Frames.all where f.family == .creative || ProcessInfo.processInfo.environment["SHEET_ALL"] != nil {
            var x = 10.0
            for (w, h) in sizes {
                var p = Project(name: "", size: CanvasSize("", Int(w), Int(h)), root: Collage(frame: f.id))
                if f.family == .composite { try p.nest([0], frame: "arcs-4"); try p.nest([1], frame: "skew-6") }
                p.root.style.border = 0.02
                svg += "<g transform='translate(\(x),\(y))'>" + draw(CollageScene(p, width: w, height: h)) + "</g>"
                x += 210
            }
            svg += "<text x='650' y='\(y + 40)' font-size='20'>\(f.id)</text>"
            y += 210
        }
        try "<svg xmlns='http://www.w3.org/2000/svg' width='900' height='\(y)' style='background:#ddd'>\(svg)</svg>".write(toFile: out, atomically: true, encoding: .utf8)
    }
    private func draw(_ s: CollageScene) -> String {
        func d(_ p: Outline, close: Bool = true) -> String {
            "M\(p.start.x) \(p.start.y)" + p.segs.map {
                switch $0 {
                case .line(let q): "L\(q.x) \(q.y)"
                case .curve(let a, let b, let c): "C\(a.x) \(a.y) \(b.x) \(b.y) \(c.x) \(c.y)"
                }
            }.joined() + (close ? "Z" : "")
        }
        var out = "", hue = 0
        for op in s.ops {
            switch op {
            case .fill(let p, _): out += "<path d='\(p.map { d($0) }.joined())' fill='#fff'/>"
            case .empty(let c): out += "<path d='\(d(c.path))' fill='hsl(\(hue * 47 % 360) 60% 60%)'/>"; hue += 1
            case .borders(let l, let w, _, _): out += l.map { "<path d='\(d($0, close: false))' fill='none' stroke='#fff' stroke-width='\(w)' stroke-linecap='square'/>" }.joined()
            default: break
            }
        }
        return out
    }
}
