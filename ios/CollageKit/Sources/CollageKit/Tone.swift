import Foundation

/// A photo's tone in CIE Lab.
public struct ToneStats: Codable, Hashable, Sendable {
    public var l, a, b: Double // means
    public var spread: Double // of lightness
    public var chroma: Double // mean
    public init(l: Double, a: Double, b: Double, spread: Double, chroma: Double) { self.l = l; self.a = a; self.b = b; self.spread = spread; self.chroma = chroma }
    public static let neutral = ToneStats(l: 55, a: 0, b: 2, spread: 22, chroma: 20)

    public static func average(_ s: [ToneStats]) -> ToneStats {
        guard !s.isEmpty else { return neutral }
        func m(_ k: KeyPath<ToneStats, Double>) -> Double { s.reduce(0) { $0 + $1[keyPath: k] } / Double(s.count) }
        return ToneStats(l: m(\.l), a: m(\.a), b: m(\.b), spread: m(\.spread), chroma: m(\.chroma))
    }
    /// 0 for the same tone, 1 for very different.
    public func distance(_ o: ToneStats) -> Double {
        let d = pow((l - o.l) / 40, 2) + pow((a - o.a) / 20, 2) + pow((b - o.b) / 25, 2) + pow((chroma - o.chroma) / 30, 2)
        return min(1, d.squareRoot())
    }
}

public enum Preset: String, Codable, CaseIterable, Sendable {
    case warm, cool, bright, vivid, soft, film
    public var title: String { rawValue.capitalized }
    public var target: ToneStats {
        switch self {
        case .warm: ToneStats(l: 60, a: 5, b: 16, spread: 22, chroma: 26)
        case .cool: ToneStats(l: 57, a: -3, b: -9, spread: 22, chroma: 22)
        case .bright: ToneStats(l: 70, a: 0, b: 3, spread: 22, chroma: 24)
        case .vivid: ToneStats(l: 56, a: 0, b: 2, spread: 27, chroma: 38)
        case .soft: ToneStats(l: 66, a: 2, b: 5, spread: 16, chroma: 14)
        case .film: ToneStats(l: 50, a: 2, b: 9, spread: 20, chroma: 17)
        }
    }
}

/// The color scheme of a project's photos. It never changes borders or backgrounds.
public struct Look: Codable, Hashable, Sendable {
    public enum Scope: String, Codable, CaseIterable, Sendable {
        case off, each, all
        public var title: String {
            switch self {
            case .off: "Off"
            case .each: "Each collage"
            case .all: "All the same"
            }
        }
    }
    public enum Source: Codable, Hashable, Sendable {
        case photos
        case reference(String)
        case preset(Preset)
        /// Fixed, so that separate collages made together share it.
        case shared(ToneStats)
    }
    public var scope: Scope = .off
    public var source: Source = .photos
    public var strength = 0.7
    public init(scope: Scope = .off, source: Source = .photos, strength: Double = 0.7) { self.scope = scope; self.source = source; self.strength = strength }
}

extension Project {
    /// The tone to grade the photo in this slot toward, or nil to leave it.
    public func target(for slot: [Int]) -> ToneStats? {
        guard look.scope != .off else { return nil }
        switch look.source {
        case .preset(let p): return p.target
        case .shared(let t): return t
        case .reference(let id): if let a = assets[id] { return a.info.tone }
        case .photos: break
        }
        let ids = look.scope == .each && slot.count == 2 ? collage([slot[0]])?.assets ?? [] : look.scope == .each ? root.slots.compactMap {
            if case .photo(let p) = $0 { p.asset } else { nil }
        } : root.assets
        return .average(ids.compactMap { assets[$0]?.info.tone })
    }
}

public enum Grade {
    public static let size = 25

    /// A lookup table (red fastest, RGBA floats) that moves a photo toward a target. Every step is limited, so a photo
    /// keeps its character. Skin hues change less, most of all where people were found.
    public static func table(from s: ToneStats, to t: ToneStats, strength: Double, people: Bool) -> [Float] {
        func hold(_ v: Double, _ lo: Double, _ hi: Double) -> Double { min(hi, max(lo, v)) }
        let k = hold(strength, 0, 1)
        let contrast = hold(t.spread / max(4, s.spread), 0.82, 1.22)
        let color = hold(t.chroma / max(4, s.chroma), 0.7, 1.35)
        let dl = hold((t.l - s.l) * 0.6, -14, 14), da = hold(t.a - s.a, -12, 12), db = hold(t.b - s.b, -14, 14)
        let n = size
        var out = [Float](); out.reserveCapacity(n * n * n * 4)
        for bi in 0..<n {
            for gi in 0..<n {
                for ri in 0..<n {
                    let r = Double(ri) / Double(n - 1), g = Double(gi) / Double(n - 1), b = Double(bi) / Double(n - 1)
                    let (l, x, y) = Lab.from(r, g, b)
                    var w = k
                    w *= 1 - (people ? 0.65 : 0.33) * skin(l, x, y) // people are not always found
                    // black stays black and white stays white: shifts fade out at both ends
                    let mid = min(1, min(l, 100 - l) / 25)
                    let l2 = l + w * mid * ((s.l - l) * (1 - contrast) + dl)
                    let x2 = x + w * (x * (color - 1) + da * mid), y2 = y + w * (y * (color - 1) + db * mid)
                    let (p, q, z) = Lab.rgb(hold(l2, 0, 100), x2, y2)
                    out += [Float(p), Float(q), Float(z), 1]
                }
            }
        }
        return out
    }
    /// How much a color looks like skin, 0 to 1.
    static func skin(_ l: Double, _ a: Double, _ b: Double) -> Double {
        let c = (a * a + b * b).squareRoot(), hue = atan2(b, a) * 180 / .pi
        func bump(_ v: Double, _ lo: Double, _ hi: Double, _ soft: Double) -> Double {
            max(0, min(1, min((v - lo) / soft + 1, (hi - v) / soft + 1)))
        }
        return bump(hue, 35, 72, 18) * bump(c, 12, 45, 10) * bump(l, 25, 88, 12)
    }
}

enum Lab {
    static func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    static func gamma(_ v: Double) -> Double { v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055 }
    private static func f(_ t: Double) -> Double { t > 0.008856451679 ? cbrt(t) : 7.787037037 * t + 16.0 / 116 }
    private static func inv(_ t: Double) -> Double { t > 0.2068965517 ? t * t * t : (t - 16.0 / 116) / 7.787037037 }

    static func from(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
        let R = linear(r), G = linear(g), B = linear(b)
        let x = f((0.4124564 * R + 0.3575761 * G + 0.1804375 * B) / 0.95047)
        let y = f(0.2126729 * R + 0.7151522 * G + 0.0721750 * B)
        let z = f((0.0193339 * R + 0.1191920 * G + 0.9503041 * B) / 1.08883)
        return (116 * y - 16, 500 * (x - y), 200 * (y - z))
    }
    static func rgb(_ l: Double, _ a: Double, _ b: Double) -> (Double, Double, Double) {
        let fy = (l + 16) / 116
        let x = inv(fy + a / 500) * 0.95047, y = inv(fy), z = inv(fy - b / 200) * 1.08883
        func c(_ v: Double) -> Double { min(1, max(0, gamma(max(0, v)))) }
        return (c(3.2404542 * x - 1.5371385 * y - 0.4985314 * z), c(-0.9692660 * x + 1.8760108 * y + 0.0415560 * z), c(0.0556434 * x - 0.2040259 * y + 1.0572252 * z))
    }
}
