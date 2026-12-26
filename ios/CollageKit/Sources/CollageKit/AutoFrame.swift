import Foundation

/// A cell, sampled on a grid over its own box.
public struct CellShape: Sendable {
    static let n = 40
    /// Width over height of the cell's box, as seen on the canvas.
    public let aspect: Double
    /// The part of the canvas the cell covers.
    public let area: Double
    let inside: [Bool]
    let fill: Double

    public init(_ cell: Outline, canvasAspect: Double) {
        let b = cell.box, poly = cell.flat(), n = Self.n
        aspect = b.aspect * canvasAspect
        area = cell.area
        var m = [Bool](repeating: false, count: n * n), hits = 0
        for j in 0..<n {
            for i in 0..<n where Outline.inside(poly, Pt(b.x + (Double(i) + 0.5) / Double(n) * b.w, b.y + (Double(j) + 0.5) / Double(n) * b.h)) {
                m[j * n + i] = true; hits += 1
            }
        }
        // one sample in from the edge, so that the border does not touch a face
        inside = (0..<n * n).map { k in
            let i = k % n, j = k / n
            return i > 0 && j > 0 && i < n - 1 && j < n - 1 && m[k] && m[k - 1] && m[k + 1] && m[k - n] && m[k + n]
        }
        fill = Double(hits) / Double(n * n)
    }
    func holds(_ x: Double, _ y: Double) -> Bool {
        guard x >= 0, y >= 0, x < 1, y < 1 else { return false }
        return inside[Int(y * Double(Self.n)) * Self.n + Int(x * Double(Self.n))]
    }
}

public struct Framing: Sendable {
    public var placement: Placement
    public var cost: Double
    /// The parts of the faces, and of the bodies, that are outside the cell.
    public var faceCut, bodyCut: Double
    /// The part of the cell that people cover.
    public var subject: Double
}

/// Finds the crop that keeps faces, then bodies, whole and leaves background in view.
public enum AutoFrame {
    /// A subject larger than this part of the cell hides too much of the place.
    static let roomy = 0.5

    public static func best(_ info: PhotoInfo, aspect: Double, in cell: CellShape) -> Framing {
        let heads = info.faces.map(head), bodies = info.bodies.isEmpty ? heads : info.bodies
        let headPts = heads.map(oval), bodyPts = bodies.map { grid($0, 6) }
        let spots = info.salient.map { grid($0, 4) }
        var best: Framing?
        for zoom in bodies.isEmpty ? [1.0] : [1, 1.12, 1.25, 1.45, 1.7, 2] {
            let s = Placement(zoom: zoom).size(photo: aspect, cell: cell.aspect)
            for fy in stops(s.h) {
                for fx in stops(s.w) {
                    func out(_ groups: [[Pt]]) -> Double {
                        var total = 0.0
                        for g in groups {
                            var miss = 0
                            for p in g where !cell.holds(0.5 + (p.x - fx) * s.w, 0.5 + (p.y - fy) * s.h) { miss += 1 }
                            total += Double(miss) / Double(g.count)
                        }
                        return groups.isEmpty ? 0 : total / Double(groups.count)
                    }
                    let faceCut = out(headPts), bodyCut = out(bodyPts)
                    var cost = (faceCut > 0 ? 4 : 0) + faceCut * 12 + bodyCut * 4 + out(spots) * (bodies.isEmpty ? 2 : 0.4) + (zoom - 1) * 0.8
                    var part = 0.0
                    if let all = bodies.dropFirst().reduce(bodies.first, { $0?.union($1) }) {
                        let covered = bodies.reduce(0) { $0 + $1.area } * s.w * s.h
                        part = min(1, covered / max(0.05, cell.fill))
                        cost += max(0, part - roomy) * 4
                        // a tiny person far away: come a little closer
                        cost += max(0, 0.3 - all.h * s.h) * 8
                        let c = Pt(0.5 + (all.mid.x - fx) * s.w, 0.5 + (all.mid.y - fy) * s.h)
                        cost += abs(c.x - 0.5) * 0.5 + abs(c.y - 0.55) * 0.3
                    } else {
                        cost += (abs(fx - 0.5) + abs(fy - 0.5)) * 0.3
                    }
                    if best == nil || cost < best!.cost - 1e-9 {
                        best = Framing(placement: Placement(zoom: zoom, focus: Pt(fx, fy)), cost: cost, faceCut: faceCut, bodyCut: bodyCut, subject: part)
                    }
                }
            }
        }
        return best!
    }

    /// The face with hair and chin.
    static func head(_ f: Box) -> Box { Box(f.x - f.w * 0.12, f.y - f.h * 0.4, f.w * 1.24, f.h * 1.5).intersection(.unit) }

    /// Points around and in a head: heads are round, so the corners of the box do not count.
    private static func oval(_ b: Box) -> [Pt] {
        [1, 0.55].flatMap { r in
            (0..<12).map { k in
                let a = Double(k) * .pi / 6
                return Pt(b.mid.x + cos(a) * b.w / 2 * r, b.mid.y + sin(a) * b.h / 2 * r)
            }
        }
    }
    private static func grid(_ b: Box, _ n: Int) -> [Pt] {
        (0..<n * n).map { Pt(b.x + b.w * Double($0 % n) / Double(n - 1), b.y + b.h * Double($0 / n) / Double(n - 1)) }
    }
    /// Positions of the cell's middle over a photo that is `size` cells long.
    private static func stops(_ size: Double) -> [Double] {
        let half = 0.5 / size
        guard half < 0.4999 else { return [0.5] }
        let n = min(24, max(6, Int(((size - 1) * 16).rounded(.up))))
        return (0...n).map { half + (1 - 2 * half) * Double($0) / Double(n) }
    }
}

/// Chooses frames and gives each photo the cell that suits it.
public enum AutoLayout {
    public struct Choice: Sendable {
        public let collage: Collage
        public let cost: Double
    }

    /// The best frames for these photos, best first, with different kinds of frame near the top.
    public static func choices(_ photos: [Asset], aspect: Double, style: Style = Style(), limit: Int = 6) -> [Choice] {
        guard !photos.isEmpty else { return [] }
        let use = Array(photos.prefix(Frames.maxCount))
        var frames = Frames.forCount(use.count)
        if frames.isEmpty { // no frame with exactly this many cells: the next one up
            let n = Frames.photo.map(\.count).filter { $0 > use.count }.min() ?? Frames.maxCount
            frames = Frames.forCount(n)
        }
        var ranked = frames.map { fill($0, use, aspect: aspect, style: style) }.sorted { ($0.cost, $0.collage.frame) < ($1.cost, $1.collage.frame) }
        var out: [Choice] = [], seen: [Family: Int] = [:]
        while !ranked.isEmpty, out.count < limit {
            // each repeat of a family counts against it, so the choices look different from each other
            let i = ranked.indices.min { a, b in
                func c(_ k: Int) -> Double { ranked[k].cost + 0.35 * Double(seen[Frames.find(ranked[k].collage.frame).family] ?? 0) }
                return c(a) < c(b)
            }!
            let pick = ranked.remove(at: i)
            seen[Frames.find(pick.collage.frame).family, default: 0] += 1
            out.append(pick)
        }
        return out
    }

    static func fill(_ frame: Frame, _ photos: [Asset], aspect: Double, style: Style) -> Choice {
        let shapes = frame.layout(aspect: aspect).cells.map { CellShape($0, canvasAspect: aspect) }
        let table = photos.map { p in shapes.map { AutoFrame.best(p.info, aspect: p.aspect, in: $0) } }
        let costs = zip(photos, table).map { p, row in
            zip(row, shapes).map { f, s in f.cost + shapeCost(p.aspect, s.aspect) }
        }
        let cell = assign(costs)
        var slots = [Content](repeating: .empty, count: frame.count), total = 0.0
        for (i, c) in cell.enumerated() {
            slots[c] = .photo(PlacedPhoto(photos[i].id, photos[i].isLogo ? Placement(whole: true) : table[i][c].placement))
            total += costs[i][c]
        }
        // shapes leave part of the canvas empty; grids are the plain choice
        let kind = frame.full ? (frame.family == .grid ? 0.15 : 0) : 0.3
        return Choice(collage: Collage(frame: frame.id, contents: slots, style: style), cost: total / Double(photos.count) + kind)
    }
    /// What is lost when a photo is cropped to a cell of another shape.
    private static func shapeCost(_ photo: Double, _ cell: Double) -> Double { (1 - min(photo, cell) / max(photo, cell)) * 1.2 }

    /// The cheapest way to give each row its own column (Hungarian method; no more rows than columns).
    static func assign(_ a: [[Double]]) -> [Int] {
        let n = a.count, m = a.first?.count ?? 0
        guard n > 0, n <= m else { return [] }
        var u = [Double](repeating: 0, count: n + 1), v = [Double](repeating: 0, count: m + 1)
        var p = [Int](repeating: 0, count: m + 1), way = p
        for i in 1...n {
            p[0] = i
            var j0 = 0
            var minv = [Double](repeating: .infinity, count: m + 1), used = [Bool](repeating: false, count: m + 1)
            repeat {
                used[j0] = true
                let i0 = p[j0]
                var delta = Double.infinity, j1 = 0
                for j in 1...m where !used[j] {
                    let cur = a[i0 - 1][j - 1] - u[i0] - v[j]
                    if cur < minv[j] { minv[j] = cur; way[j] = j0 }
                    if minv[j] < delta { delta = minv[j]; j1 = j }
                }
                for j in 0...m { if used[j] { u[p[j]] += delta; v[j] -= delta } else { minv[j] -= delta } }
                j0 = j1
            } while p[j0] != 0
            repeat { let j1 = way[j0]; p[j0] = p[j1]; j0 = j1 } while j0 != 0
        }
        var out = [Int](repeating: 0, count: n)
        for j in 1...m where p[j] > 0 { out[p[j] - 1] = j - 1 }
        return out
    }
}
