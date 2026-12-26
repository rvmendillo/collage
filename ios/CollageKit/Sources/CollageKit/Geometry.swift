import Foundation

public struct Pt: Codable, Hashable, Sendable {
    public var x, y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    static func + (a: Pt, b: Pt) -> Pt { Pt(a.x + b.x, a.y + b.y) }
    static func - (a: Pt, b: Pt) -> Pt { Pt(a.x - b.x, a.y - b.y) }
    static func * (a: Pt, k: Double) -> Pt { Pt(a.x * k, a.y * k) }
    func lerp(_ b: Pt, _ t: Double) -> Pt { Pt(x + (b.x - x) * t, y + (b.y - y) * t) }
    var length: Double { (x * x + y * y).squareRoot() }
}

public struct Box: Codable, Hashable, Sendable {
    public var x, y, w, h: Double
    public init(_ x: Double, _ y: Double, _ w: Double, _ h: Double) { self.x = x; self.y = y; self.w = w; self.h = h }
    public static let unit = Box(0, 0, 1, 1)
    public var maxX: Double { x + w }
    public var maxY: Double { y + h }
    public var mid: Pt { Pt(x + w / 2, y + h / 2) }
    public var area: Double { max(0, w) * max(0, h) }
    public var aspect: Double { h > 0 ? w / h : 1 }

    public func inset(_ d: Double) -> Box { Box(x + d, y + d, max(0, w - 2 * d), max(0, h - 2 * d)) }
    public func union(_ b: Box) -> Box {
        let x0 = min(x, b.x), y0 = min(y, b.y)
        return Box(x0, y0, max(maxX, b.maxX) - x0, max(maxY, b.maxY) - y0)
    }
    public func intersection(_ b: Box) -> Box {
        let x0 = max(x, b.x), y0 = max(y, b.y)
        return Box(x0, y0, max(0, min(maxX, b.maxX) - x0), max(0, min(maxY, b.maxY) - y0))
    }
    public func contains(_ p: Pt) -> Bool { p.x >= x && p.x <= maxX && p.y >= y && p.y <= maxY }
}

/// One piece of an outline, from the end of the piece before it.
public enum Seg: Codable, Hashable, Sendable {
    case line(Pt)
    case curve(Pt, Pt, Pt)
    public var end: Pt {
        switch self {
        case .line(let p): p
        case .curve(_, _, let p): p
        }
    }
}

/// A cubic Bezier curve.
public struct Cubic: Hashable, Sendable {
    var a, b, c, d: Pt
    init(_ a: Pt, _ b: Pt, _ c: Pt, _ d: Pt) { self.a = a; self.b = b; self.c = c; self.d = d }

    func at(_ t: Double) -> Pt {
        let u = 1 - t
        return a * (u * u * u) + b * (3 * u * u * t) + c * (3 * u * t * t) + d * (t * t * t)
    }
    func split(_ t: Double) -> (Cubic, Cubic) {
        let ab = a.lerp(b, t), bc = b.lerp(c, t), cd = c.lerp(d, t)
        let abc = ab.lerp(bc, t), bcd = bc.lerp(cd, t), m = abc.lerp(bcd, t)
        return (Cubic(a, ab, abc, m), Cubic(m, bcd, cd, d))
    }
    var reversed: Cubic { Cubic(d, c, b, a) }
    var seg: Seg { .curve(b, c, d) }

    /// The parameters where two curves that cross once meet.
    func meet(_ o: Cubic) -> (Double, Double) {
        var best = (0.5, 0.5), step = 0.5
        for round in 0..<12 {
            let n = round == 0 ? 40 : 8
            let from = best
            var bestD = Double.infinity
            for i in 0...n {
                for j in 0...n {
                    let s = min(1, max(0, from.0 + step * (2 * Double(i) / Double(n) - 1)))
                    let t = min(1, max(0, from.1 + step * (2 * Double(j) / Double(n) - 1)))
                    let e = (at(s) - o.at(t)).length
                    if e < bestD { bestD = e; best = (s, t) }
                }
            }
            step *= round == 0 ? 0.06 : 0.3
        }
        return best
    }
}

/// A closed outline (a cell) or an open line (a separator).
public struct Outline: Codable, Hashable, Sendable {
    public var start: Pt
    public var segs: [Seg]
    public init(_ start: Pt, _ segs: [Seg]) { self.start = start; self.segs = segs }
    public init(_ points: [Pt]) { self.init(points[0], points.dropFirst().map { .line($0) }) }
    public init(_ b: Box) { self.init([Pt(b.x, b.y), Pt(b.maxX, b.y), Pt(b.maxX, b.maxY), Pt(b.x, b.maxY)]) }

    /// The pieces of a closed outline, each with its start, including the closing line.
    var edges: [(from: Pt, seg: Seg)] {
        var out: [(Pt, Seg)] = [], p = start
        for s in segs { out.append((p, s)); p = s.end }
        if (p - start).length > 1e-9 { out.append((p, .line(start))) }
        return out
    }

    public func flat(_ steps: Int = 16) -> [Pt] {
        var out = [start], p = start
        for s in segs {
            switch s {
            case .line(let q): out.append(q)
            case .curve(let b, let c, let d):
                let k = Cubic(p, b, c, d)
                for i in 1...steps { out.append(k.at(Double(i) / Double(steps))) }
            }
            p = s.end
        }
        if out.count > 1, (out[out.count - 1] - start).length < 1e-9 { out.removeLast() }
        return out
    }

    public var box: Box {
        let p = flat()
        let xs = p.map(\.x), ys = p.map(\.y)
        return Box(xs.min()!, ys.min()!, xs.max()! - xs.min()!, ys.max()! - ys.min()!)
    }

    public func map(_ f: (Pt) -> Pt) -> Outline {
        Outline(f(start), segs.map {
            switch $0 {
            case .line(let p): .line(f(p))
            case .curve(let a, let b, let c): .curve(f(a), f(b), f(c))
            }
        })
    }
    /// From unit space into a box.
    public func placed(in b: Box) -> Outline { map { Pt(b.x + $0.x * b.w, b.y + $0.y * b.h) } }

    public func contains(_ p: Pt) -> Bool { Outline.inside(flat(), p) }

    static func inside(_ poly: [Pt], _ p: Pt) -> Bool {
        var hit = false, j = poly.count - 1
        for i in poly.indices {
            let a = poly[i], b = poly[j]
            if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { hit.toggle() }
            j = i
        }
        return hit
    }
    static func area(_ p: [Pt]) -> Double {
        var s = 0.0
        for i in p.indices { let a = p[i], b = p[(i + 1) % p.count]; s += a.x * b.y - b.x * a.y }
        return s / 2
    }
    public var area: Double { abs(Outline.area(flat())) }

    /// The same outline, always in the same turning direction, so that outlines can be joined.
    var clockwise: Outline {
        guard Outline.area(flat()) < 0 else { return self }
        var out: [Seg] = []
        for (from, seg) in edges.reversed() {
            switch seg {
            case .line: out.append(.line(from))
            case .curve(let b, let c, _): out.append(.curve(c, b, from))
            }
        }
        return Outline(start, out)
    }
}

/// Cuts a convex polygon along the line through a and b: the part to the left and the part to the right when walking
/// from a to b (y points down).
func cut(_ poly: [Pt], _ a: Pt, _ b: Pt) -> (left: [Pt], right: [Pt]) {
    let d = b - a
    func side(_ p: Pt) -> Double { d.x * (p.y - a.y) - d.y * (p.x - a.x) } // > 0: right
    var l: [Pt] = [], r: [Pt] = []
    for i in poly.indices {
        let p = poly[i], q = poly[(i + 1) % poly.count], sp = side(p), sq = side(q)
        if sp <= 1e-12 { l.append(p) }
        if sp >= -1e-12 { r.append(p) }
        if (sp < -1e-12 && sq > 1e-12) || (sp > 1e-12 && sq < -1e-12) {
            let m = p.lerp(q, sp / (sp - sq))
            l.append(m); r.append(m)
        }
    }
    return (l, r)
}
