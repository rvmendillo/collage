import Foundation

/// One cell as drawn, in canvas points.
public struct SceneCell: Sendable {
    public let slot: [Int]
    public let path: Outline
    public let box: Box
    public let separators: [Outline]
    public let border: Double // width, in canvas points
    public let radius: Double
}

/// What to draw, in order.
public enum SceneOp: Sendable {
    case fill([Outline], RGBA)
    case photo(SceneCell, asset: String, frame: Box)
    case empty(SceneCell)
    /// Draw what follows, up to `pop`, inside this cell.
    case push(SceneCell)
    case pop
    /// The inline borders, drawn only over the cells.
    case borders([Outline], width: Double, RGBA, over: [Outline])
}

/// A project laid out at a size. Preview, export and touch all use this.
public struct CollageScene: Sendable {
    public private(set) var ops: [SceneOp] = []
    /// The cells that hold photos or nothing, for touch and VoiceOver.
    public private(set) var cells: [SceneCell] = []
    /// The cells of nested collages.
    public private(set) var groups: [SceneCell] = []
    public let width, height: Double

    public init(_ p: Project, width: Double, height: Double) {
        self.width = width; self.height = height
        draw(p.root, in: Box(0, 0, width, height), at: [], p)
    }

    private mutating func draw(_ c: Collage, in b: Box, at: [Int], _ p: Project) {
        let short = min(b.w, b.h), st = c.style
        if st.outer > 0 { ops.append(.fill([Outline(b)], st.color)) }
        let inner = b.inset(st.outer * short)
        ops.append(.fill([Outline(inner)], st.background))
        let layout = Frames.find(c.frame).layout(aspect: b.aspect)
        let paths = layout.cells.map { $0.placed(in: inner) }
        let lines = layout.separators.map { $0.map { $0.placed(in: inner) } }
        let border = st.border * short, radius = st.radius * short
        if radius > 0, border > 0 { ops.append(.fill(paths, st.color)) }
        for i in paths.indices {
            let cell = SceneCell(slot: at + [i], path: paths[i], box: paths[i].box, separators: lines[i], border: border, radius: radius)
            switch c.slots[i] {
            case .empty:
                cells.append(cell); ops.append(.empty(cell))
            case .photo(let ph):
                cells.append(cell)
                let aspect = p.assets[ph.asset]?.aspect ?? 1
                ops.append(.photo(cell, asset: ph.asset, frame: ph.placement.frame(photo: aspect, in: cell.box)))
            case .collage(let k):
                groups.append(cell)
                ops.append(.push(cell))
                draw(k, in: cell.box, at: at + [i], p)
                ops.append(.pop)
            }
        }
        if border > 0, radius == 0 { ops.append(.borders(lines.flatMap { $0 }, width: border, st.color, over: paths)) }
    }

    /// The cell under a point.
    public func hit(_ q: Pt) -> SceneCell? {
        guard let c = cells.last(where: { $0.path.contains(q) }) else { return nil }
        if c.slot.count == 2, let g = groups.first(where: { $0.slot == [c.slot[0]] }), !g.path.contains(q) { return nil }
        return c
    }
}
