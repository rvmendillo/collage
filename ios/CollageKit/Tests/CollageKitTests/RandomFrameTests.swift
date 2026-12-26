import Foundation
import Testing
@testable import CollageKit

@Suite struct RandomFrameTests {
    static let aspects = [0.5625, 0.8, 1, 1.91]
    private func every(_ seeds: Range<UInt64>, _ check: (Frame, Double) -> Void) {
        for n in 2...Frames.maxCount { for a in Self.aspects { for s in seeds { check(Frames.find(Frames.random(n, aspect: a, seed: s)), a) } } }
    }

    @Test func cellsFillTheCanvasOnce() {
        var dice = Dice(s: 42)
        every(0..<12) { f, a in
            let cells = f.layout(aspect: a).cells
            #expect(f.isRandom && cells.count == f.count)
            let flats = cells.map { $0.flat() }
            #expect(abs(cells.reduce(0) { $0 + $1.area } - 1) < 1e-6, "\(f.id)")
            for _ in 0..<300 {
                let p = Pt(.random(in: 0...1, using: &dice), .random(in: 0...1, using: &dice))
                #expect(flats.filter { Outline.inside($0, p) }.count == 1, "\(f.id) at \(p)")
            }
        }
    }
    @Test func cellsAreLargeEnoughAndNotSlivers() {
        every(0..<60) { f, a in
            for c in f.layout(aspect: a).cells {
                let r = c.box.aspect * a
                #expect(c.area * Double(f.count) > 0.3 && max(r, 1 / r) < 3.2, "\(f.id): \(c.area * Double(f.count)) \(r)")
            }
        }
    }
    @Test func bordersRunOnlyBetweenCells() {
        every(0..<12) { f, a in
            let l = f.layout(aspect: a)
            #expect(l.separators.allSatisfy { !$0.isEmpty }, "\(f.id)")
            for p in l.separators.joined().map({ $0.flat() }) {
                #expect(!p.allSatisfy { $0.x < 1e-6 } && !p.allSatisfy { $0.x > 1 - 1e-6 } && !p.allSatisfy { $0.y < 1e-6 } && !p.allSatisfy { $0.y > 1 - 1e-6 }, "\(f.id)")
            }
        }
    }
    @Test func seedsGiveDifferentFramesOfEveryKind() {
        let f = (0..<60).map { Frames.find(Frames.random(5, aspect: 0.8, seed: $0)) }
        #expect(Set(f.map { $0.layout(aspect: 0.8).cells }).count > 55)
        #expect(Set(f.map(\.family)) == [.grid, .slanted, .curved])
    }
    /// Saved projects hold only the id. When this fails, their frames have changed.
    @Test func anIdAlwaysMeansTheSameCells() {
        let c = Frames.find("random-4-80-7").layout(aspect: 0.8).cells.map(\.box)
        #expect(c == Frames.find("random-4-80-7").layout(aspect: 2).cells.map(\.box), "also on a canvas of another shape")
        let known = [
            Box(0, 0, 0.403894779, 0.381094810), Box(0.324707981, 0, 0.675292019, 0.427958562),
            Box(0, 0.360261716, 0.515799268, 0.639738284), Box(0.422884293, 0.381094810, 0.577115707, 0.618905190),
        ]
        let off = zip(c, known).map { (x: Box, y: Box) -> Double in max(abs(x.x - y.x), abs(x.y - y.y), abs(x.w - y.w), abs(x.h - y.h)) }
        #expect(c.count == known.count && off.max()! < 1e-6, "\(c)")
    }
    @Test(arguments: ["random-", "random-1-80-7", "random-12-80-7", "random-4-0-7", "random-4-80", "random-4-80-x", "random-4-80-7-1"]) func aBrokenIdIsNotAFrame(_ id: String) {
        #expect(!Frames.find(id).isRandom)
    }

    @Test func randomizingKeepsEveryPhotoAndPeopleWhole() throws {
        let photos = (0..<6).map { shot("p\($0)", scene: $0 % 3, $0) }
        for seed in 0..<10 as Range<UInt64> {
            var p = Project(name: "", size: CanvasSize.presets[0], root: AutoLayout.choices(photos, aspect: 0.8)[0].collage, assets: photos)
            p.root.style.border = 0.03
            p.randomize([], seed: seed)
            #expect(Frames.find(p.root.frame).isRandom && p.tray.isEmpty && p.root.style.border == 0.03)
            #expect(Set(p.root.assets) == Set(photos.map(\.id)) && p.root.slots.count == 6)
            #expect(try JSONDecoder().decode(Project.self, from: JSONEncoder().encode(p)) == p)
            let cells = Frames.find(p.root.frame).layout(aspect: 0.8).cells
            for (c, s) in zip(cells, p.root.slots) {
                guard case .photo(let ph) = s else { Issue.record("an empty cell"); continue }
                #expect(AutoFrame.best(p.assets[ph.asset]!.info, aspect: 0.75, in: CellShape(c, canvasAspect: 0.8)).faceCut == 0)
            }
        }
    }
    @Test func aLargerCollageGetsRandomFramesInside() throws {
        let photos = (0..<8).map { shot("p\($0)", scene: $0 % 4, $0) }
        var p = Project(name: "", size: CanvasSize.presets[0], root: Collage(frame: "larger-side"), assets: photos)
        for i in 0..<2 { try p.insert(Project(name: "", size: p.size, root: AutoLayout.choices(Array(photos[i * 4..<i * 4 + 4]), aspect: 1)[0].collage, assets: photos), [i]) }
        for seed in 0..<12 as Range<UInt64> {
            p.randomizeAll(seed: seed)
            #expect(p.root.hasCollages && p.tray.isEmpty && Set(p.root.assets).count == 8)
            #expect(Frames.find(p.root.frame).isRandom && Frames.find(p.root.frame).family == .grid, "straight cells do not cut into the collages")
            for i in 0..<2 { #expect(Frames.find(p.collage([i])!.frame).isRandom) }
        }
    }
    @Test func anEmptyCollageCanBeRandomAndASinglePhotoStays() {
        var p = Project(name: "", size: CanvasSize.presets[0], root: Collage(frame: "grid-4"))
        p.randomize([], seed: 1)
        #expect(p.root.slots.count == 4 && Frames.find(p.root.frame).isRandom)
        var q = Project(name: "", size: CanvasSize.presets[0], root: Collage(frame: "single", contents: [.photo(PlacedPhoto("a"))]), assets: [shot("a", scene: 0)])
        q.randomize([], seed: 1)
        #expect(q.root.frame == "single" && q.root.assets == ["a"])
    }

    /// Draws random frames, to check by eye: RANDOM_SHEET=file.svg swift test --filter randomSheet
    @Test func randomSheet() throws {
        guard let out = ProcessInfo.processInfo.environment["RANDOM_SHEET"] else { return }
        var svg = ""
        for n in 2...Frames.maxCount { for s in 0..<9 {
            let l = Frames.find(Frames.random(n, aspect: 0.8, seed: UInt64(s))).layout(aspect: 0.8)
            func d(_ o: Outline) -> String { "M" + o.flat().map { "\($0.x * 120) \($0.y * 150)" }.joined(separator: "L") }
            svg += "<g transform='translate(\(s * 132 + 8),\((n - 2) * 162 + 8))'>"
            for (i, c) in l.cells.enumerated() { svg += "<path d='\(d(c))Z' fill='hsl(\(i * 47 % 360) 55% 58%)'/>" }
            for c in l.separators.joined() { svg += "<path d='\(d(c))' fill='none' stroke='#fff' stroke-width='3' stroke-linecap='square'/>" }
            svg += "</g>"
        } }
        try "<svg xmlns='http://www.w3.org/2000/svg' width='1200' height='1636'>\(svg)</svg>".write(toFile: out, atomically: true, encoding: .utf8)
    }
}
