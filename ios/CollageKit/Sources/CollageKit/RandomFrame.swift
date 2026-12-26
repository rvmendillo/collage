import Foundation

/// Frames that no list holds. The id says all there is to know (cells, canvas shape and seed), so a saved project, the
/// preview and the export always get the same cells. Saved projects depend on this: a change to the drawing below
/// changes their frames, and needs a new prefix.
extension Frames {
    static let randomPrefix = "random-"

    /// The id of a random frame, made to suit a canvas of this shape.
    public static func random(_ count: Int, aspect: Double, seed: UInt64) -> String {
        let n = min(maxCount, max(2, count)), a = Int((min(5, max(0.2, aspect)) * 100).rounded())
        return "\(randomPrefix)\(n)-\(a)-\(seed % 1_000_000_000)"
    }

    static func madeUp(_ id: String) -> Frame? {
        guard id.hasPrefix(randomPrefix) else { return nil }
        if let f = memory.get(id) { return f }
        let p = id.dropFirst(randomPrefix.count).split(separator: "-", omittingEmptySubsequences: false)
        guard p.count == 3, let n = Int(p[0]), (2...maxCount).contains(n), let a = Int(p[1]), (20...500).contains(a), let seed = UInt64(p[2]) else { return nil }
        var draw = Draw(state: seed &+ UInt64(n) << 40 &+ UInt64(a) << 48, aspect: Double(a) / 100)
        let (family, cells) = draw.frame(n)
        let f = Frame(id, "Random", family, n, fixed: FrameLayout(cells))
        memory.put(id, f)
        return f
    }
    private static let memory = Memory()
}

extension Frame {
    public var isRandom: Bool { id.hasPrefix(Frames.randomPrefix) }
}

/// Keeps the last random frames: every drawing of a collage asks for its frame.
private final class Memory: @unchecked Sendable {
    private let lock = NSLock()
    private var frames: [String: Frame] = [:]
    func get(_ id: String) -> Frame? { lock.withLock { frames[id] } }
    func put(_ id: String, _ f: Frame) { lock.withLock { if frames.count >= 256 { frames = [:] }; frames[id] = f } }
}

/// Cuts the canvas in two, then the parts, until there are enough cells.
private struct Draw {
    var state: UInt64
    let aspect: Double

    /// SplitMix64, written out here because the one of the system may change.
    private mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    private mutating func number(_ from: Double, _ to: Double) -> Double { from + (to - from) * Double(next() >> 11) / 9_007_199_254_740_992 }

    mutating func frame(_ n: Int) -> (Family, [Outline]) {
        let kind = next() % 3
        var best: [[Pt]] = [], least = Double.infinity
        for _ in 0..<40 {
            let c = split([Pt(0, 0), Pt(1, 0), Pt(1, 1), Pt(0, 1)], n, slant: kind == 1 ? 0.13 : 0)
            // no slivers, and no cells much smaller than the others
            let bad = c.map { p -> Double in
                let b = Outline(p).box, r = b.aspect * aspect
                return max(max(r, 1 / r) / (n == 2 ? 3 : 2.6), 0.45 / (abs(Outline.area(p)) * Double(n)))
            }.max()!
            if bad < least { least = bad; best = c }
            if bad <= 1 { break }
        }
        switch kind {
        case 0: return (.grid, best.map { Outline($0) })
        case 1: return (.slanted, best.map { Outline($0) })
        default: return (.curved, bend(best))
        }
    }

    private mutating func split(_ p: [Pt], _ n: Int, slant: Double) -> [[Pt]] {
        guard n > 1 else { return [p] }
        let low = max(1, n / 3), k = low + Int(next() % UInt64(n - 2 * low + 1))
        let at = min(0.78, max(0.22, Double(k) / Double(n) * number(0.72, 1.35)))
        let b = Outline(p).box, d = number(-slant, slant)
        let sideBySide = b.w * aspect > b.h * number(0.55, 1.4)
        let first: [Pt], second: [Pt]
        if sideBySide {
            let x = b.x + b.w * at, s = cut(p, Pt(x - d * b.w, b.y), Pt(x + d * b.w, b.maxY))
            (first, second) = (s.right, s.left)
        } else {
            let y = b.y + b.h * at, s = cut(p, Pt(b.x, y - d * b.h), Pt(b.maxX, y + d * b.h))
            (first, second) = (s.left, s.right)
        }
        return split(first, k, slant: slant) + split(second, n - k, slant: slant)
    }

    /// Bends the cuts in waves. The canvas edge stays straight, and cells that touch stay together: they get the same
    /// points along the line they share.
    private mutating func bend(_ cells: [[Pt]]) -> [Outline] {
        let s = number(0.035, 0.065), t = number(0.035, 0.065), u = number(0, 2 * .pi), v = number(0, 2 * .pi)
        func move(_ p: Pt) -> Pt {
            Pt(p.x + s * sin(.pi * p.x) * sin(2 * .pi * p.y + u), p.y + t * sin(.pi * p.y) * sin(2 * .pi * p.x + v))
        }
        let corners = cells.flatMap { $0 }, steps = 40.0
        return cells.map { c in
            var out: [Pt] = []
            for i in c.indices {
                let p = c[i], q = c[(i + 1) % c.count], d = q - p, len = d.length
                guard len > 1e-9 else { continue }
                out.append(move(p))
                if (p.x == q.x && (p.x == 0 || p.x == 1)) || (p.y == q.y && (p.y == 0 || p.y == 1)) { continue }
                var on = corners.compactMap { k -> Double? in // corners of other cells on this line
                    let e = k - p, along = (e.x * d.x + e.y * d.y) / (len * len)
                    return abs(e.x * d.y - e.y * d.x) / len < 1e-9 && along > 1e-6 && along < 1 - 1e-6 ? along : nil
                }
                let flat = abs(d.x) > abs(d.y), a = flat ? p.x : p.y, z = flat ? q.x : q.y
                for k in Int((min(a, z) * steps).rounded(.down))...Int((max(a, z) * steps).rounded(.up)) {
                    let r = (Double(k) / steps - a) / (z - a)
                    if r > 1e-6, r < 1 - 1e-6 { on.append(r) }
                }
                on.sort()
                var last = 0.0
                for r in on where r - last > 1e-6 { out.append(move(p.lerp(q, r))); last = r }
            }
            return Outline(out)
        }
    }
}

extension AutoLayout {
    /// A random frame for these photos: of a few, the one that shows them best.
    static func random(_ photos: [Asset], aspect: Double, style: Style, seed: UInt64) -> Collage? {
        let use = Array(photos.prefix(Frames.maxCount))
        return (0..<4).map { fill(Frames.find(Frames.random(use.count, aspect: aspect, seed: seed &+ $0 &* 7919)), use, aspect: aspect, style: style) }
            .min { $0.cost < $1.cost }?.collage
    }
}

extension Project {
    /// Gives a collage a random frame. Photos get the cells that suit them; whatever else is in it keeps its order.
    /// A collage of one cell has nothing to cut, and stays as it is.
    public mutating func randomize(_ at: [Int], seed: UInt64) {
        guard let c = collage(at), c.slots.count > 1 else { return }
        let photos = c.assets.compactMap { assets[$0] }
        if !c.hasCollages, photos.count > 1, photos.count <= Frames.maxCount, let new = AutoLayout.random(photos, aspect: canvasAspect(at), style: c.style, seed: seed) {
            put(at, new)
        } else {
            var id: String, n = seed
            repeat { id = Frames.random(c.slots.count, aspect: canvasAspect(at), seed: n); n &+= 1 }
                while c.hasCollages && Frames.find(id).family != .grid // slants and waves would cut into the photos of a collage inside
            setFrame(at, id)
        }
    }
    /// Random frames for the collage and every collage in it.
    public mutating func randomizeAll(seed: UInt64) {
        randomize([], seed: seed)
        for i in root.slots.indices { if case .collage = root.slots[i] { randomize([i], seed: seed &+ UInt64(i + 1) &* 104_729) } }
    }
}
