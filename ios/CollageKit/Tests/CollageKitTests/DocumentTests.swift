import Foundation
import Testing
@testable import CollageKit

@Suite struct DocumentTests {
    func project(_ frame: String = "grid-4", _ n: Int = 4) -> Project {
        let a = (0..<n).map { asset("p\($0)") }
        var p = Project(name: "t", root: Collage(frame: frame))
        p.add(a)
        return p
    }
    /// Every photo is on the canvas or in the tray, never in both.
    func whole(_ p: Project) -> Bool {
        Set(p.root.assets).union(p.tray) == Set(p.assets.keys) && Set(p.root.assets).isDisjoint(with: p.tray)
    }

    @Test func savesAndOpensTheSame() throws {
        var p = project()
        try p.nest([1], frame: "arcs-4")
        p.look = Look(scope: .all, source: .preset(.warm))
        let back = try JSONDecoder().decode(Project.self, from: JSONEncoder().encode(p))
        #expect(back == p)
    }
    @Test func aPhotoAlwaysCoversItsCell() {
        var dice = Dice(s: 7)
        for _ in 0..<500 {
            let cell = Box(10, 20, .random(in: 20...300, using: &dice), .random(in: 20...300, using: &dice))
            let pl = Placement(zoom: .random(in: 0...9, using: &dice), focus: Pt(.random(in: -1...2, using: &dice), .random(in: -1...2, using: &dice)))
            let aspect = Double.random(in: 0.3...3, using: &dice)
            let f = pl.frame(photo: aspect, in: cell)
            #expect(f.x <= cell.x + 1e-6 && f.y <= cell.y + 1e-6 && f.maxX >= cell.maxX - 1e-6 && f.maxY >= cell.maxY - 1e-6)
            #expect(abs(f.aspect - aspect) < 1e-6)
        }
        let w = Placement(whole: true).frame(photo: 3, in: Box(0, 0, 100, 100))
        #expect(abs(w.w - 100) < 1e-9 && abs(w.h - 100 / 3) < 1e-9)
    }
    @Test func fewerCellsSendPhotosToTheTray() {
        var p = project()
        p.setFrame([], "slant-2")
        #expect(p.root.assets == ["p0", "p1"] && p.tray == ["p2", "p3"] && whole(p))
        p.setFrame([], "grid-6")
        #expect(p.root.slots.filter { $0 == .empty }.count == 4 && whole(p))
    }
    @Test func placeAndClear() throws {
        var p = project()
        try p.clear([1])
        #expect(p.content([1]) == .empty && p.tray == ["p1"] && whole(p))
        try p.place("p1", [0])
        #expect(p.tray == ["p0"] && whole(p))
        p.add([asset("new")])
        #expect(p.content([1]) != .empty && whole(p))
        p.add([asset("more")])
        #expect(p.tray.contains("more") && whole(p))
        p.forget("more"); p.forget("p2")
        #expect(p.assets["more"] == nil && p.assets["p2"] != nil && whole(p))
        try p.place("p2", [2]) // its own cell
        #expect(whole(p))
    }
    @Test func swapBetweenLevels() throws {
        var p = project()
        try p.nest([0], frame: "columns-2")
        try p.swap([0, 0], [3])
        #expect(p.collage([0])?.assets == ["p3"] && whole(p))
        #expect(throws: EditError.tooDeep) { try p.swap([0], [0, 1]) }
        #expect(throws: EditError.tooDeep) { try p.swap([0, 1], [0]) }
        try p.swap([0], [2])
        #expect(p.collage([2]) != nil && whole(p))
        #expect(throws: EditError.noSuchSlot) { try p.swap([9], [0]) }
    }
    @Test func twoLevelsAtMost() throws {
        var p = project()
        try p.nest([0], frame: "columns-2")
        #expect(throws: EditError.tooDeep) { try p.nest([0, 0], frame: "columns-2") }
        var q = project()
        #expect(throws: EditError.tooDeep) { try q.insert(p, [0]) }
        let small = Project(name: "s", root: Collage(frame: "columns-2", contents: [.photo(PlacedPhoto("x"))]), assets: [asset("x")])
        try q.insert(small, [0])
        #expect(q.collage([0])?.assets == ["x"] && q.tray == ["p0"] && whole(q))
    }
    @Test func sceneFindsCells() throws {
        var p = project("larger-2x2")
        try p.nest([3], frame: "columns-2")
        let s = CollageScene(p, width: 1080, height: 1350)
        #expect(s.cells.count == 5 && s.groups.count == 1)
        #expect(s.hit(Pt(10, 10))?.slot == [0])
        #expect(s.hit(Pt(1070, 1340))?.slot == [3, 1])
        p.setFrame([], "pyramid-4")
        #expect(CollageScene(p, width: 1080, height: 1350).hit(Pt(5, 5)) == nil)
    }
    @Test func logosAreShownWhole() {
        var p = project(), logo = asset("logo", 900, 300)
        logo.file = "logo.png"
        p.setFrame([], "columns-2"); p.setFrame([], "grid-4")
        p.add([logo])
        #expect(p.content([2]) == .photo(PlacedPhoto("logo", Placement(whole: true))))
    }
    @Test func cropsAndArranges() {
        var p = project()
        p.setPlacement([0], Placement(zoom: 2, focus: Pt(-5, 9)))
        guard case .photo(let a)? = p.content([0]) else { Issue.record("no photo"); return }
        #expect(a.placement.zoom == 2 && a.placement.focus.x > 0 && a.placement.focus.y < 1)
        p.autoCrop([0])
        #expect(p.content([0]) == .photo(PlacedPhoto("p0")))
        p.arrange([], choice: 1)
        #expect(whole(p) && p.root.assets.count == 4)
    }
    @Test func linkedPhotosGetACopy() {
        var p = project(), a = asset("lib"); a.file = "ph:1/L0"; a.info.print = [1, 2]
        p.add([a])
        #expect(p.assets["lib"]?.isLinked == true && p.assets["lib"]?.info.print == [])
        p.relink("lib", file: "x.jpg", width: 30, height: 40)
        #expect(p.assets["lib"]?.isLinked == false && p.files.contains("x.jpg"))
    }
    @Test func customSizeIsHeld() {
        let s = CanvasSize.custom(1, 99999)
        #expect(s.width == 320 && s.height == 4096)
    }
}
