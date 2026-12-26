import Foundation
import Testing
@testable import CollageKit

@Suite struct AutoTests {
    @Test func assignsTheCheapest() {
        #expect(AutoLayout.assign([[4, 1, 3], [2, 0, 5], [3, 2, 2]]) == [1, 0, 2])
        #expect(AutoLayout.assign([[1, 9, 9, 0]]) == [3])
    }

    /// Faces stay whole in every cell of every photo frame, wherever the person stands.
    @Test(arguments: Frames.photo.map(\.id)) func facesAreWhole(_ id: String) {
        for (w, h) in [(3000, 4000), (4000, 3000)] {
            for x in [0.2, 0.5, 0.75] {
                let a = asset("a", w, h) {
                    $0.faces = [Box(x, 0.35, 0.07, 0.07 * Double(w) / Double(h))]
                    $0.bodies = [Box(x - 0.08, 0.33, 0.22, 0.5)]
                }
                for aspect in [0.8, 1.0, 9.0 / 16] {
                    for (i, c) in Frames.find(id).layout(aspect: aspect).cells.enumerated() {
                        let f = AutoFrame.best(a.info, aspect: a.aspect, in: CellShape(c, canvasAspect: aspect))
                        #expect(f.faceCut == 0, "\(id) cell \(i), photo \(w)x\(h), face at \(x), canvas \(aspect)")
                    }
                }
            }
        }
    }
    @Test func aLargeSubjectIsNotZoomed() {
        let a = asset("a") { $0.faces = [Box(0.35, 0.2, 0.3, 0.25)]; $0.bodies = [Box(0.1, 0.15, 0.8, 0.85)] }
        let f = AutoFrame.best(a.info, aspect: a.aspect, in: CellShape(Outline(.unit), canvasAspect: 0.8))
        #expect(f.placement.zoom == 1 && f.faceCut == 0)
    }
    @Test func aTinyPersonComesCloserButTheBackgroundStays() {
        let a = asset("a") { $0.faces = [Box(0.5, 0.6, 0.015, 0.012)]; $0.bodies = [Box(0.48, 0.6, 0.06, 0.12)] }
        let f = AutoFrame.best(a.info, aspect: a.aspect, in: CellShape(Outline(.unit), canvasAspect: 0.8))
        #expect(f.placement.zoom > 1 && f.placement.zoom <= 2 && f.subject < 0.1 && f.bodyCut == 0)
    }
    @Test func offersDifferentFrames() {
        for n in 1...11 {
            let photos = (0..<n).map { shot("p\($0)", scene: 1, $0) }
            let c = AutoLayout.choices(photos, aspect: 0.8)
            #expect(!c.isEmpty)
            for k in c { #expect(Set(k.collage.assets) == Set(photos.map(\.id)) && k.collage.assets.count == n) }
            if n == 3 { #expect(Set(c.prefix(4).map { Frames.find($0.collage.frame).family }).count >= 3) }
        }
    }
}

@Suite struct SorterTests {
    func check(_ s: Sorting, _ photos: [Asset]) { #expect(s.photos.sorted() == photos.map(\.id).sorted(), "every photo is in one place") }

    @Test func mixedPhotosBecomeGroups() {
        let sea = (0..<4).map { shot("sea\($0)", scene: 1, $0) }, city = (0..<4).map { shot("city\($0)", scene: 8, $0, hour: 5) }
        let old = (0..<3).map { shot("old\($0)", scene: 13, $0, hour: -9000, people: false) }
        let photos = [sea, city, old].flatMap { $0 }.shuffled()
        let s = Sorter.sort(photos)
        check(s, photos)
        #expect(s.aside.isEmpty && s.groups.count == 3)
        func group(_ p: String) -> SortGroup? { s.groups.first { $0.photos.contains { $0.hasPrefix(p) } } }
        #expect(Set(group("sea")?.photos ?? []) == Set(sea.map(\.id)))
        #expect(group("sea")?.larger != nil && group("sea")?.larger == group("city")?.larger, "the same day: one larger collage")
        #expect(group("old")?.larger == nil, "another year: a separate collage")
        #expect(s.plans.count == 2)
    }
    @Test func theOddPhotoIsSetAside() {
        let photos = (0..<4).map { shot("a\($0)", scene: 2, $0) } + [shot("odd", scene: 11, hour: 900, people: false)]
        let s = Sorter.sort(photos)
        check(s, photos)
        #expect(s.aside == [SetAside(photo: "odd", reason: .noMatch)])
        var o = SortOptions(); o.filters.remove(.noMatch)
        #expect(Sorter.sort(photos, o).aside.isEmpty)
    }
    @Test func faultsAndDuplicates() {
        var photos = (0..<3).map { shot("a\($0)", scene: 2, $0) }
        func bad(_ id: String, _ f: (inout PhotoInfo) -> Void) -> Asset { var a = shot(id, scene: 2, 1); a.info.hash = 5; f(&a.info); return a }
        photos += [bad("blur") { $0.sharpness = 3 }, bad("dark") { $0.tone.l = 2 }, bad("screen") { $0.screenshot = true }]
        var tiny = shot("tiny", scene: 2, 2); tiny.width = 200; photos.append(tiny)
        var twin = shot("twin", scene: 2, 0); twin.info.sharpness = 5000; photos.append(twin)
        let s = Sorter.sort(photos)
        check(s, photos)
        let why = Dictionary(uniqueKeysWithValues: s.aside.map { ($0.photo, $0) })
        #expect(why["blur"]?.reason == .blurry && why["dark"]?.reason == .exposure && why["screen"]?.reason == .screenshot && why["tiny"]?.reason == .small)
        #expect(why["a0"] == SetAside(photo: "a0", reason: .duplicate, kept: "twin"), "the sharper one is kept")
        var o = SortOptions(); o.filters = []
        #expect(Sorter.sort(photos, o).aside.isEmpty)
    }
    @Test func thereIsAlwaysACollage() {
        let photos = (0..<6).map { shot("x\($0)", scene: $0 * 2, hour: Double($0) * 5000, people: $0 % 2 == 0) }
        var o = SortOptions(); o.strictness = 1
        let s = Sorter.sort(photos, o)
        check(s, photos)
        #expect(s.groups.contains { $0.photos.count >= 2 })
        #expect(Sorter.sort([], o).photos.isEmpty)
        #expect(Sorter.sort([photos[0]], o).groups.count == 1)
    }
    @Test func aLargeGroupBecomesALargerCollage() {
        let photos = (0..<20).map { shot("p\($0)", scene: 3, $0, hour: Double($0) * 0.05) }
        var o = SortOptions(); o.filters = []
        let s = Sorter.sort(photos, o)
        check(s, photos)
        #expect(s.groups.allSatisfy { $0.photos.count <= 9 && $0.larger != nil } && s.plans.count == 1)
    }
    @Test func theUserCanOverrule() {
        let photos = (0..<4).map { shot("a\($0)", scene: 2, $0) } + (0..<4).map { shot("b\($0)", scene: 9, $0, hour: 3) } + [shot("odd", scene: 13, hour: 9000, people: false)]
        var s = Sorter.sort(photos)
        let a = s.groups[0].id, b = s.groups[1].id
        s.move("odd", to: a); check(s, photos)
        #expect(s.groups[0].photos.contains("odd") && s.aside.isEmpty)
        s.setAside("a0"); check(s, photos)
        s.separate(a); check(s, photos)
        #expect(s.groups.allSatisfy { $0.larger == nil }, "one group alone is not a larger collage")
        s.join(a, with: b); #expect(s.plans.count == 1)
        s.split(a); check(s, photos); #expect(s.groups.count == 3)
        s.merge(a, into: b); check(s, photos)
        s.move("a1", to: nil); check(s, photos)
        s.move("nobody", to: b); check(s, photos)
        s.move("a2", to: UUID()); check(s, photos)
    }
    @Test func morePhotosLeaveTheGroupsAsTheyAre() {
        let a = (0..<4).map { shot("a\($0)", scene: 2, $0) }, b = (0..<20).map { shot("b\($0)", scene: 9, $0) }
        var o = SortOptions(); o.filters = []
        var s = Sorter.sort(a, o)
        s.setAside("a1")
        let before = s.groups
        s.append(Sorter.sort(b, o))
        check(s, a + b)
        #expect(Array(s.groups.prefix(before.count)) == before && s.plans.count == 2)
    }
    @Test func projectsHoldEveryGroupedPhoto() {
        let photos = (0..<20).map { shot("p\($0)", scene: 3, $0) } + (0..<3).map { shot("q\($0)", scene: 12, $0, hour: 9000, people: false) }
        var o = SortOptions(); o.filters = []
        let s = Sorter.sort(photos, o)
        let made = Builder.projects(s, photos: photos, size: CanvasSize.presets[0], look: Look(scope: .all))
        #expect(made.count == 2)
        var tones = Set<ToneStats>()
        for c in made {
            #expect(!c.isEmpty)
            for p in c { #expect(Set(p.root.assets + p.tray) == Set(p.assets.keys)); tones.insert(p.target(for: [0])!) }
        }
        #expect(tones.count == 1, "separate collages share one tone")
        #expect(made[0][0].root.hasCollages)
        // a hand-made group larger than any frame, and more than four groups in a larger collage
        let big = Sorting(groups: [SortGroup(photos: photos.map(\.id))], aside: [])
        for p in Builder.projects(big, photos: photos, size: CanvasSize.presets[1])[0] { #expect(p.tray.count == 12) }
        let five = Sorting(groups: (0..<5).map { SortGroup(photos: ["p\($0 * 2)", "p\($0 * 2 + 1)"], larger: 0) }, aside: [])
        for p in Builder.projects(five, photos: photos, size: CanvasSize.presets[1])[0] { #expect(p.tray.count == 2) }
    }
}

@Suite struct GalleryTests {
    @Test func aWholeGalleryBecomesEvents() {
        var photos: [Asset] = []
        for day in 0..<40 { // each day: 30 photos of two scenes, and one odd photo
            for i in 0..<30 { photos.append(shot("d\(day)-\(i)", scene: day % 6 + (i % 2) * 7, i, hour: Double(day * 48) + Double(i) * 0.05)) }
            photos.append(shot("odd\(day)", scene: 14, day, hour: Double(day * 48) + 1, people: false))
        }
        var none = shot("undated", scene: 14, 1, people: false); none.info.taken = nil
        photos.append(none)
        var o = SortOptions(); o.filters = [.noMatch]
        let e = Gallery.sort(photos.shuffled(), o)
        #expect(e.flatMap(\.sorting.photos).sorted() == photos.map(\.id).sorted(), "every photo is in one place")
        #expect(e.filter { !$0.mixed }.count == 40)
        #expect(e.filter { !$0.mixed }.allSatisfy { !$0.sorting.groups.isEmpty && $0.from! <= $0.to! })
        #expect(e.filter(\.mixed).flatMap(\.sorting.groups).flatMap(\.photos).contains("undated"), "odd photos that are alike still meet")
        #expect(Gallery.sort([]).isEmpty && Gallery.sort([photos[0]], o)[0].sorting.groups.isEmpty)
    }
    @Test func aBusyDayIsSplit() {
        let photos = (0..<700).map { shot("p\($0)", scene: 3, $0, hour: Double($0) * 0.01) }
        let e = Gallery.events(photos)
        #expect(e.allSatisfy { $0.count <= 120 && $0.count > 10 } && e.flatMap { $0.map(\.id) } == photos.map(\.id))
    }
    @Test func differentPhotosAreNotForcedTogether() {
        let photos = (0..<4).map { shot("x\($0)", scene: $0 * 3, hour: Double($0) * 5000, people: $0 % 2 == 0) }
        let e = Gallery.sort(photos)
        #expect(e.flatMap(\.sorting.groups).isEmpty && e.flatMap(\.sorting.aside).count == 4)
    }
}

@Suite struct ToneTests {
    @Test func labGoesBothWays() {
        for (r, g, b) in [(0.1, 0.5, 0.9), (1.0, 1, 1), (0, 0, 0), (0.8, 0.6, 0.5)] {
            let l = Lab.from(r, g, b), c = Lab.rgb(l.0, l.1, l.2)
            #expect(abs(c.0 - r) < 0.002 && abs(c.1 - g) < 0.002 && abs(c.2 - b) < 0.002)
        }
    }
    func at(_ t: [Float], _ r: Int, _ g: Int, _ b: Int) -> [Double] { let i = ((b * 25 + g) * 25 + r) * 4; return (0..<3).map { Double(t[i + $0]) } }

    @Test func gradingIsLimited() {
        let s = ToneStats(l: 20, a: -40, b: -40, spread: 5, chroma: 5), t = ToneStats(l: 95, a: 40, b: 40, spread: 60, chroma: 90)
        let k = Grade.table(from: s, to: t, strength: 1, people: false)
        #expect(k.count == 25 * 25 * 25 * 4 && k.allSatisfy { $0 >= 0 && $0 <= 1 })
        #expect(at(k, 0, 0, 0).allSatisfy { $0 < 0.02 } && at(k, 24, 24, 24).allSatisfy { $0 > 0.98 }, "black and white stay")
        let same = Grade.table(from: s, to: t, strength: 0, people: true)
        #expect(zip(at(same, 6, 12, 18), [0.25, 0.5, 0.75]).allSatisfy { abs($0 - $1) < 0.01 })
    }
    @Test func skinChangesLess() {
        let s = ToneStats.neutral, t = Preset.cool.target
        func change(_ people: Bool) -> Double { zip(at(Grade.table(from: s, to: t, strength: 1, people: people), 20, 15, 12), [20.0 / 24, 15.0 / 24, 12.0 / 24]).reduce(0) { $0 + abs($1.0 - $1.1) } }
        #expect(change(true) < change(false) * 0.6)
    }
    @Test func aFaceNobodyFoundDoesNotTurnGray() {
        // a sunset pulled toward a blue scene
        let k = Grade.table(from: ToneStats(l: 60, a: 14, b: 38, spread: 15, chroma: 42), to: ToneStats(l: 50, a: -4, b: -6, spread: 20, chroma: 26), strength: 0.7, people: false)
        let c = at(k, 19, 14, 11)
        #expect(c[0] - c[2] > 0.16, "without protection it is 0.12")
    }
    @Test func scopes() throws {
        var a = asset("a"), b = asset("b"), c = asset("c")
        a.info.tone.l = 20; b.info.tone.l = 40; c.info.tone.l = 90
        var p = Project(name: "t", root: Collage(frame: "larger-side"))
        try p.nest([0], frame: "columns-2")
        p.add([a, b, c])
        #expect(p.target(for: [0, 0]) == nil)
        p.look.scope = .each
        #expect(p.target(for: [0, 0])?.l == 30 && p.target(for: [1])?.l == 90)
        p.look.scope = .all
        #expect(p.target(for: [0, 0])?.l == 50 && p.target(for: [1])?.l == 50)
        p.look.source = .reference("c")
        #expect(p.target(for: [0, 1])?.l == 90)
    }
    @Test func measures() {
        func image(_ f: (Int, Int) -> (UInt8, UInt8, UInt8)) -> PhotoInfo {
            var px = [UInt8]()
            for y in 0..<128 { for x in 0..<128 { let c = f(x, y); px += [c.0, c.1, c.2, 255] } }
            var i = PhotoInfo(); Measure.read(px, width: 128, height: 128, into: &i); return i
        }
        let sharp = image { x, y in (x / 8 + y / 8) % 2 == 0 ? (240, 240, 240) : (20, 20, 20) }
        let soft = image { x, _ in (UInt8(x), UInt8(x), UInt8(x)) }
        let blue = image { _, _ in (20, 60, 200) }
        #expect(sharp.sharpness > 500 && soft.sharpness < 5)
        #expect(blue.tone.b < -40 && blue.tone.spread < 1 && blue.thumb.count == 192)
        #expect(soft.hash == 0)
    }
}
