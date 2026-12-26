import Foundation

public enum Family: String, Codable, CaseIterable, Sendable {
    case grid, slanted, curved, shapes, composite
    public var title: String {
        switch self {
        case .grid: "Grid"
        case .slanted: "Slanted"
        case .curved: "Curved"
        case .shapes: "Shapes"
        case .composite: "Larger"
        }
    }
}

/// The cells of a frame in unit space, and the lines between them.
public struct FrameLayout: Sendable {
    public let cells: [Outline]
    public let separators: [[Outline]] // for each cell, the edges it shares with others

    init(_ paths: [Outline]) {
        let cells = paths.map(\.clockwise)
        let flats = cells.map { $0.flat() }
        self.cells = cells
        separators = cells.indices.map { i in
            cells[i].edges.compactMap { from, seg in
                let mid: Pt, dir: Pt
                switch seg {
                case .line(let q): mid = from.lerp(q, 0.5); dir = q - from
                case .curve(let b, let c, let d):
                    let k = Cubic(from, b, c, d)
                    mid = k.at(0.5); dir = k.at(0.52) - k.at(0.48)
                }
                guard dir.length > 1e-9 else { return nil }
                let n = Pt(dir.y, -dir.x) * (0.012 / dir.length) // outwards, for a clockwise outline with y down
                let out = mid + n
                let shared = flats.indices.contains { $0 != i && Outline.inside(flats[$0], out) }
                return shared ? Outline(from, [seg]) : nil
            }
        }
    }
}

public struct Frame: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let family: Family
    public let count: Int
    /// Whether the cells cover the whole canvas. When not, they form a shape on the background.
    public let full: Bool
    private let make: @Sendable (Double) -> [Outline]

    init(_ id: String, _ name: String, _ family: Family, _ count: Int, full: Bool = true, _ make: @escaping @Sendable (Double) -> [Outline]) {
        self.id = id; self.name = name; self.family = family; self.count = count; self.full = full; self.make = make
    }
    /// The cells for a canvas with this width / height.
    public func layout(aspect: Double) -> FrameLayout { FrameLayout(make(max(0.1, min(10, aspect)))) }
}

private let canvas = [Pt(0, 0), Pt(1, 0), Pt(1, 1), Pt(0, 1)]

/// Rows of cells: each row has a height and the widths of its cells (any unit).
private func rows(_ r: [(Double, [Double])], in b: Box = .unit) -> [Outline] {
    var out: [Outline] = [], y = b.y
    let th = r.reduce(0) { $0 + $1.0 }
    for (h, ws) in r {
        let hh = b.h * h / th, tw = ws.reduce(0, +)
        var x = b.x
        for w in ws { out.append(Outline(Box(x, y, b.w * w / tw, hh))); x += b.w * w / tw }
        y += hh
    }
    return out
}
private func columns(_ c: [(Double, [Double])], in b: Box = .unit) -> [Outline] {
    var out: [Outline] = [], x = b.x
    let tw = c.reduce(0) { $0 + $1.0 }
    for (w, hs) in c {
        let ww = b.w * w / tw, th = hs.reduce(0, +)
        var y = b.y
        for h in hs { out.append(Outline(Box(x, y, ww, b.h * h / th))); y += b.h * h / th }
        x += ww
    }
    return out
}
private func ones(_ n: Int) -> [Double] { Array(repeating: 1, count: n) }

/// Cuts a polygon into bands from top to bottom. Each cut runs from the left edge height to the right edge height.
private func bands(_ poly: [Pt], _ cuts: [(Double, Double)]) -> [[Pt]] {
    var out: [[Pt]] = [], rest = poly
    for (l, r) in cuts {
        let (up, down) = cut(rest, Pt(0, l), Pt(1, r))
        out.append(up); rest = down
    }
    return out + [rest]
}
/// Cuts a polygon into columns from left to right. Each cut runs from the top x to the bottom x.
private func strips(_ poly: [Pt], _ cuts: [(Double, Double)]) -> [[Pt]] {
    var out: [[Pt]] = [], rest = poly
    for (t, b) in cuts {
        let (right, left) = cut(rest, Pt(t, 0), Pt(b, 1))
        out.append(left); rest = right
    }
    return out + [rest]
}
private func paths(_ p: [[Pt]]) -> [Outline] { p.map { Outline($0) } }

/// A regular hexagon with flat top and bottom, radius r in units of the canvas width.
private func hexagon(_ cx: Double, _ cy: Double, _ r: Double, _ aspect: Double) -> Outline {
    Outline((0..<6).map { i in
        let a = Double(i) * .pi / 3
        return Pt(cx + r * cos(a), cy + r * sin(a) * aspect)
    })
}

private func wave(_ x: Double, _ amp: Double) -> [Cubic] {
    let a = Pt(x - amp, 0), m = Pt(x + amp * 0.9, 0.46), n = Pt(x + amp * 0.7, 0.74), z = Pt(x - amp * 0.1, 1)
    return [
        Cubic(a, Pt(x - amp * 0.9, 0.2), Pt(x + amp * 0.9, 0.24), m),
        Cubic(m, Pt(x + amp * 0.9, 0.58), Pt(x + amp * 0.2, 0.64), n),
        Cubic(n, Pt(x + amp * 1.3, 0.86), Pt(x, 0.86), z),
    ]
}
/// Columns between curves that run from top to bottom.
private func between(_ curves: [[Cubic]]) -> [Outline] {
    var out: [Outline] = []
    for i in 0...curves.count {
        let left: [Cubic]? = i == 0 ? nil : curves[i - 1]
        let right: [Cubic]? = i == curves.count ? nil : curves[i]
        var segs: [Seg] = []
        if let right { segs.append(.line(right[0].a)); segs += right.map(\.seg) } else { segs += [.line(Pt(1, 0)), .line(Pt(1, 1))] }
        if let left { segs.append(.line(left.last!.d)); segs += left.reversed().map(\.reversed.seg) } else { segs += [.line(Pt(0, 1)), .line(Pt(0, 0))] }
        out.append(Outline(left?.first?.a ?? Pt(0, 0), segs))
    }
    return out
}
private func flip(_ p: [Outline]) -> [Outline] { p.map { $0.map { Pt($0.y, $0.x) } } }

private func arcs4() -> [Outline] {
    let a = Cubic(Pt(0.61, 0), Pt(0.60, 0.22), Pt(0.50, 0.40), Pt(0.335, 0.5))
    let (a1, a2) = a.split(0.6)
    let p1 = a1.d, p2 = a.d
    let b1 = Cubic(Pt(0, 0.405), Pt(0.13, 0.405), Pt(0.245, 0.44), p2)
    let b2 = Cubic(p2, Pt(0.50, 0.60), Pt(0.59, 0.78), Pt(0.59, 1))
    let c = Cubic(p1, Pt(0.63, 0.49), Pt(0.80, 0.585), Pt(1, 0.585))
    return [
        Outline(Pt(0, 0), [.line(a.a), a1.seg, a2.seg, b1.reversed.seg]),
        Outline(a.a, [.line(Pt(1, 0)), .line(c.d), c.reversed.seg, a1.reversed.seg]),
        Outline(b1.a, [b1.seg, b2.seg, .line(Pt(0, 1))]),
        Outline(p1, [c.seg, .line(Pt(1, 1)), .line(b2.d), b2.reversed.seg, a2.reversed.seg]),
    ]
}

/// Two upright arcs and one lying arc: six cells, like the seams of a ball.
private func barrel6() -> [Outline] {
    let l = Cubic(Pt(0.215, 0), Pt(0.365, 0.33), Pt(0.365, 0.67), Pt(0.215, 1))
    let r = Cubic(Pt(0.785, 0), Pt(0.635, 0.33), Pt(0.635, 0.67), Pt(0.785, 1))
    let h = Cubic(Pt(0, 0.56), Pt(0.33, 0.40), Pt(0.67, 0.40), Pt(1, 0.56))
    let (lt, h1) = l.meet(h), (rt, h2) = r.meet(h)
    var (lu, ld) = l.split(lt), (ru, rd) = r.split(rt)
    var (hl, rest) = h.split(h1)
    var (hm, hr) = rest.split((h2 - h1) / (1 - h1))
    let p = hl.d, q = hm.d // the crossings, made exactly equal on both curves
    lu.d = p; ld.a = p; rest.a = p; hm.a = p
    ru.d = q; rd.a = q; hr.a = q; hl.d = p
    return [
        Outline(Pt(0, 0), [.line(lu.a), lu.seg, hl.reversed.seg]),
        Outline(lu.a, [.line(ru.a), ru.seg, hm.reversed.seg, lu.reversed.seg]),
        Outline(ru.a, [.line(Pt(1, 0)), .line(hr.d), hr.reversed.seg, ru.reversed.seg]),
        Outline(hl.a, [hl.seg, ld.seg, .line(Pt(0, 1))]),
        Outline(p, [hm.seg, rd.seg, .line(ld.d), ld.reversed.seg]),
        Outline(q, [hr.seg, .line(Pt(1, 1)), .line(rd.d), rd.reversed.seg]),
    ]
}

/// A dome over two or three columns.
private func dome(_ n: Int) -> [Outline] {
    let k = Cubic(Pt(0, 0.62), Pt(0.3, 0.44), Pt(0.7, 0.44), Pt(1, 0.62))
    var out = [Outline(Pt(0, 0), [.line(Pt(1, 0)), .line(k.d), k.reversed.seg])]
    var rest = k
    for i in 1...n {
        let end = Double(i) / Double(n)
        if i == n { out.append(Outline(rest.a, [rest.seg, .line(Pt(1, 1)), .line(Pt(rest.a.x, 1))])); break }
        // the point of the curve above this column edge
        var lo = 0.0, hi = 1.0
        for _ in 0..<50 { let m = (lo + hi) / 2; if rest.at(m).x < end { lo = m } else { hi = m } }
        let (a, b) = rest.split(lo)
        out.append(Outline(a.a, [a.seg, .line(Pt(a.d.x, 1)), .line(Pt(a.a.x, 1))]))
        rest = b
    }
    return out
}

private func circlePath(_ aspect: Double, _ r: Double) -> [Cubic] { // clockwise from the top
    let ry = aspect <= 1 ? r * aspect : r, rx = aspect <= 1 ? r : r / aspect, k = 0.5522847498
    let c = Pt(0.5, 0.5)
    func p(_ x: Double, _ y: Double) -> Pt { Pt(c.x + x * rx, c.y + y * ry) }
    return [
        Cubic(p(0, -1), p(k, -1), p(1, -k), p(1, 0)), Cubic(p(1, 0), p(1, k), p(k, 1), p(0, 1)),
        Cubic(p(0, 1), p(-k, 1), p(-1, k), p(-1, 0)), Cubic(p(-1, 0), p(-1, -k), p(-k, -1), p(0, -1)),
    ]
}
/// A circle in the middle of four quarters.
private func porthole(_ aspect: Double) -> [Outline] {
    let q = circlePath(aspect, 0.31)
    let t = Pt(0.5, 0), r = Pt(1, 0.5), b = Pt(0.5, 1), l = Pt(0, 0.5)
    return [
        Outline(Pt(0, 0), [.line(t), .line(q[0].a), q[3].reversed.seg, .line(l)]),
        Outline(t, [.line(Pt(1, 0)), .line(r), .line(q[0].d), q[0].reversed.seg]),
        Outline(q[0].a, q.map(\.seg)),
        Outline(l, [.line(q[2].d), q[2].reversed.seg, .line(b), .line(Pt(0, 1))]),
        Outline(r, [.line(Pt(1, 1)), .line(b), .line(q[1].d), q[1].reversed.seg]),
    ]
}

private func diamond5() -> [Outline] {
    let t = Pt(0.5, 0.08), r = Pt(0.92, 0.5), b = Pt(0.5, 0.92), l = Pt(0.08, 0.5)
    let tt = Pt(0.5, 0), rr = Pt(1, 0.5), bb = Pt(0.5, 1), ll = Pt(0, 0.5)
    return [
        Outline([Pt(0, 0), tt, t, l, ll]), Outline([tt, Pt(1, 0), rr, r, t]), Outline([t, r, b, l]),
        Outline([ll, l, b, bb, Pt(0, 1)]), Outline([r, rr, Pt(1, 1), bb, b]),
    ]
}

private func triangles11() -> [Outline] {
    let l = 0.2275, r = 0.7725, u = 1.0 / 3, d = 2.0 / 3
    return [
        Outline(Box(0, 0, l, 0.5)), Outline(Box(0, 0.5, l, 0.5)),
        Outline([Pt(l, 0), Pt(0.5, 0), Pt(l, u)]), Outline([Pt(0.5, 0), Pt(r, u), Pt(l, u)]), Outline([Pt(0.5, 0), Pt(r, 0), Pt(r, u)]),
        Outline(Box(l, u, r - l, u)),
        Outline([Pt(l, d), Pt(0.5, 1), Pt(l, 1)]), Outline([Pt(l, d), Pt(r, d), Pt(0.5, 1)]), Outline([Pt(r, d), Pt(r, 1), Pt(0.5, 1)]),
        Outline(Box(r, 0, 1 - r, 0.5)), Outline(Box(r, 0.5, 1 - r, 0.5)),
    ]
}

private func pyramid(_ cuts: [(Double, Double)]) -> [Outline] { paths(bands([Pt(0.5, 0.08), Pt(0.94, 0.92), Pt(0.06, 0.92)], cuts)) }

/// Hexagons at grid positions, scaled to fit the canvas and keep their shape. Positions are in units of the radius.
private func hexes(_ at: [Pt], _ aspect: Double) -> [Outline] {
    let xs = at.map(\.x), ys = at.map(\.y), s = 3.0.squareRoot() / 2
    let w = xs.max()! - xs.min()! + 2, h = ys.max()! - ys.min()! + 2 * s
    let r = min(0.94 / w, 0.94 / (h * aspect))
    let mx = (xs.max()! + xs.min()!) / 2, my = (ys.max()! + ys.min()!) / 2
    return at.map { hexagon(0.5 + ($0.x - mx) * r, 0.5 + ($0.y - my) * r * aspect, r, aspect) }
}

public enum Frames {
    private static let s3 = 3.0.squareRoot()

    public static let all: [Frame] = grid + slanted + curved + shapes + composite
    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    public static func find(_ id: String) -> Frame { byID[id] ?? all[0] }
    /// Frames for photos (the composite ones are for collages).
    public static let photo: [Frame] = all.filter { $0.family != .composite }
    public static func forCount(_ n: Int) -> [Frame] { photo.filter { $0.count == n } }
    public static let maxCount = photo.map(\.count).max()!

    static let grid: [Frame] = [
        Frame("single", "Single", .grid, 1) { _ in [Outline(Box.unit)] },
        Frame("columns-2", "Side by side", .grid, 2) { _ in columns([(1, [1]), (1, [1])]) },
        Frame("rows-2", "Stacked", .grid, 2) { _ in rows([(1, [1]), (1, [1])]) },
        Frame("rows-3", "Three rows", .grid, 3) { _ in rows([(1, [1]), (1, [1]), (1, [1])]) },
        Frame("columns-3", "Three columns", .grid, 3) { _ in rows([(1, ones(3))]) },
        Frame("hero-2", "Large and two", .grid, 3) { _ in rows([(1.6, [1]), (1, [1, 1])]) },
        Frame("side-2", "Tall and two", .grid, 3) { _ in columns([(1.3, [1]), (1, [1, 1])]) },
        Frame("grid-4", "Four", .grid, 4) { _ in rows([(1, [1, 1]), (1, [1, 1])]) },
        Frame("hero-3", "Large and three", .grid, 4) { _ in rows([(2, [1]), (1, ones(3))]) },
        Frame("side-3", "Tall and three", .grid, 4) { _ in columns([(1.8, [1]), (1, ones(3))]) },
        Frame("brick-4", "Brick", .grid, 4) { _ in rows([(1, [1.6, 1]), (1, [1, 1.6])]) },
        Frame("hero-4", "Large and four", .grid, 5) { _ in rows([(1.4, [1]), (0.6, ones(4))]) },
        Frame("two-one-two", "Two, one, two", .grid, 5) { _ in rows([(1, [1, 1]), (1, [1]), (1, [1, 1])]) },
        Frame("grid-6", "Six", .grid, 6) { a in a > 1 ? rows([(1, ones(3)), (1, ones(3))]) : rows([(1, [1, 1]), (1, [1, 1]), (1, [1, 1])]) },
        Frame("mosaic-6", "Mosaic six", .grid, 6) { _ in rows([(1, [1]), (1, [2, 1])], in: Box(0, 0, 1, 0.66)) + rows([(1, ones(3))], in: Box(0, 0.66, 1, 0.34)) },
        Frame("mosaic-7", "Mosaic seven", .grid, 7) { _ in rows([(1, ones(3)), (1.3, [1]), (1, ones(3))]) },
        Frame("columns-8", "Two columns of four", .grid, 8) { _ in columns([(1, [1, 1.4, 1, 1.4]), (1, [1.4, 1, 1.4, 1])]) },
        Frame("grid-9", "Nine", .grid, 9) { _ in rows([(1, ones(3)), (1, ones(3)), (1, ones(3))]) },
        Frame("park-9", "Day out", .grid, 9) { _ in
            rows([(1, ones(3))], in: Box(0, 0, 1, 0.245))
                + columns([(1, [2, 1])], in: Box(0, 0.245, 1.0 / 3, 0.505)) + columns([(1, [1, 2])], in: Box(1.0 / 3, 0.245, 2.0 / 3, 0.505))
                + rows([(1, [1, 1])], in: Box(0, 0.75, 1, 0.25))
        },
        Frame("family-10", "Family wall", .grid, 10) { _ in columns([(1, [2, 2, 2, 3, 3]), (1, [3, 3, 2, 2, 2])]) },
    ]

    static let slanted: [Frame] = [
        Frame("slant-2", "Slash", .slanted, 2) { _ in paths(strips(canvas, [(0.6, 0.4)])) },
        Frame("tilt-2", "Tilt", .slanted, 2) { _ in paths(bands(canvas, [(0.57, 0.43)])) },
        Frame("diagonal-3", "Diagonal", .slanted, 3) { _ in
            let b = bands(canvas, [(0.37, 0.63)]), s = cut(b[0], Pt(0.615, 0), Pt(0.503, 0.5))
            return paths([s.right, s.left, b[1]])
        },
        Frame("lean-3", "Lean", .slanted, 3) { _ in
            let s = strips(canvas, [(0.46, 0.54)])
            return paths([s[0]] + bands(s[1], [(0.535, 0.46)]))
        },
        Frame("slashes-3", "Slashes", .slanted, 3) { _ in paths(strips(canvas, [(0.42, 0.26), (0.74, 0.58)])) },
        Frame("steps-3", "Steps", .slanted, 3) { _ in paths(bands(canvas, [(0.38, 0.28), (0.62, 0.72)])) },
        Frame("pinwheel-4", "Tilted four", .slanted, 4) { _ in
            let s = strips(canvas, [(0.55, 0.45)])
            return paths(bands(s[0], [(0.45, 0.55)]) + bands(s[1], [(0.45, 0.55)]))
        },
        Frame("shard-4", "Shards", .slanted, 4) { _ in
            let b = bands(canvas, [(0.36, 0.28), (0.66, 0.74)])
            return paths([b[0]] + strips(b[1], [(0.56, 0.44)]) + [b[2]])
        },
        Frame("skew-5", "Skewed five", .slanted, 5) { _ in
            let b = bands(canvas, [(0.36, 0.30), (0.64, 0.70)])
            return paths(strips(b[0], [(0.55, 0.45)]) + [b[1]] + strips(b[2], [(0.55, 0.45)]))
        },
        Frame("skew-6", "Skewed six", .slanted, 6) { _ in
            let s = strips(canvas, [(0.495, 0.30)])
            return paths(bands(s[0], [(0.30, 0.402), (0.703, 0.60)]) + bands(s[1], [(0.303, 0.417), (0.713, 0.585)]))
        },
        Frame("skew-7", "Skewed seven", .slanted, 7) { _ in
            let s = strips(canvas, [(0.44, 0.56)])
            return paths(bands(s[0], [(0.29, 0.25), (0.48, 0.52), (0.78, 0.74)]) + bands(s[1], [(0.36, 0.30), (0.66, 0.72)]))
        },
        Frame("skew-8", "Skewed eight", .slanted, 8) { _ in
            let s = strips(canvas, [(0.42, 0.575)])
            return paths(bands(s[0], [(0.293, 0.225), (0.465, 0.53), (0.797, 0.73)]) + bands(s[1], [(0.282, 0.21), (0.455, 0.535), (0.787, 0.72)]))
        },
    ]

    static let curved: [Frame] = [
        Frame("wave-2", "Wave", .curved, 2) { _ in between([wave(0.485, 0.065)]) },
        Frame("tide-2", "Tide", .curved, 2) { _ in flip(between([wave(0.5, 0.06)])) },
        Frame("waves-3", "Waves", .curved, 3) { _ in between([wave(0.33, 0.045), wave(0.66, 0.045)]) },
        Frame("tides-3", "Tides", .curved, 3) { _ in flip(between([wave(0.33, 0.04), wave(0.66, 0.04)])) },
        Frame("dome-3", "Dome and two", .curved, 3) { _ in dome(2) },
        Frame("dome-4", "Dome and three", .curved, 4) { _ in dome(3) },
        Frame("arcs-4", "Arcs", .curved, 4) { _ in arcs4() },
        Frame("porthole-5", "Porthole", .curved, 5) { porthole($0) },
        Frame("barrel-6", "Ball", .curved, 6) { _ in barrel6() },
    ]

    static let shapes: [Frame] = [
        Frame("pyramid-3", "Pyramid", .shapes, 3, full: false) { _ in pyramid([(0.50, 0.29), (0.63, 0.66)]) },
        Frame("pyramid-4", "Tall pyramid", .shapes, 4, full: false) { _ in pyramid([(0.46, 0.34), (0.58, 0.62), (0.77, 0.73)]) },
        Frame("hexagons-3", "Hexagons", .shapes, 3, full: false) { a in hexes([Pt(0, 0), Pt(0, s3), Pt(1.5, s3 / 2)], a) },
        Frame("hexagons-4", "Four hexagons", .shapes, 4, full: false) { a in hexes([Pt(0, 0), Pt(1.5, -s3 / 2), Pt(1.5, s3 / 2), Pt(3, 0)], a) },
        Frame("hexagons-7", "Honeycomb", .shapes, 7, full: false) { a in
            hexes([Pt(0, 0), Pt(0, -s3), Pt(1.5, -s3 / 2), Pt(1.5, s3 / 2), Pt(0, s3), Pt(-1.5, s3 / 2), Pt(-1.5, -s3 / 2)], a)
        },
        Frame("diamond-5", "Diamond", .shapes, 5) { _ in diamond5() },
        Frame("triangles-11", "Triangles", .shapes, 11) { _ in triangles11() },
    ]

    static let composite: [Frame] = [
        Frame("larger-2x2", "Two by two", .composite, 4) { _ in rows([(1, [1, 1]), (1, [1, 1])]) },
        Frame("larger-side", "Side by side", .composite, 2) { _ in rows([(1, [1, 1])]) },
        Frame("larger-stack", "Stacked", .composite, 2) { _ in rows([(1, [1]), (1, [1])]) },
        Frame("larger-hero", "Large and two", .composite, 3) { _ in rows([(1.2, [1]), (1, [1, 1])]) },
        Frame("larger-rows", "Three rows", .composite, 3) { _ in rows([(1, [1]), (1, [1]), (1, [1])]) },
        Frame("larger-lean", "Lean", .composite, 3) { _ in
            let s = strips(canvas, [(0.47, 0.53)])
            return paths([s[0]] + bands(s[1], [(0.52, 0.48)]))
        },
    ]
}
