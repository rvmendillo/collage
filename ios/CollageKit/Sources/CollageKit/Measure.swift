import Foundation

/// What the app measured in a photo. Boxes are in unit space, y down.
public struct PhotoInfo: Codable, Hashable, Sendable {
    public var faces: [Box] = []
    public var bodies: [Box] = []
    public var salient: [Box] = []
    /// Scene labels with their confidence.
    public var labels: [String: Double] = [:]
    /// Vision's feature print, when it is available.
    public var print: [Float] = []
    public var tone = ToneStats.neutral
    /// The photo at 8 x 8, in Lab: a plain likeness for when there is no feature print.
    public var thumb: [Float] = []
    public var hash: UInt64 = 0
    public var sharpness = 1000.0
    public var taken: Date?
    public var screenshot = false
    public init() {}
    public var hasPeople: Bool { !faces.isEmpty || !bodies.isEmpty }
}

public enum Measure {
    /// Tone, likeness, hash and sharpness from RGBA bytes (sRGB, rows from the top).
    public static func read(_ px: [UInt8], width w: Int, height h: Int, into info: inout PhotoInfo) {
        guard w >= 16, h >= 16, px.count >= w * h * 4 else { return }
        var luma = [Double](repeating: 0, count: w * h)
        for i in 0..<w * h { luma[i] = 0.299 * Double(px[i * 4]) + 0.587 * Double(px[i * 4 + 1]) + 0.114 * Double(px[i * 4 + 2]) }

        // tone, from about 64 x 64 samples
        var n = 0.0, sl = 0.0, sll = 0.0, sa = 0.0, sb = 0.0, sc = 0.0
        let step = max(1, min(w, h) / 64)
        for y in stride(from: step / 2, to: h, by: step) {
            for x in stride(from: step / 2, to: w, by: step) {
                let i = (y * w + x) * 4
                let (l, a, b) = Lab.from(Double(px[i]) / 255, Double(px[i + 1]) / 255, Double(px[i + 2]) / 255)
                n += 1; sl += l; sll += l * l; sa += a; sb += b; sc += (a * a + b * b).squareRoot()
            }
        }
        info.tone = ToneStats(l: sl / n, a: sa / n, b: sb / n, spread: max(0, sll / n - pow(sl / n, 2)).squareRoot(), chroma: sc / n)

        func mean(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ f: (Int) -> Double) -> Double {
            var s = 0.0, k = 0.0
            for y in y0..<max(y0 + 1, y1) { for x in x0..<max(x0 + 1, x1) { s += f(y * w + x); k += 1 } }
            return s / k
        }
        info.thumb = (0..<64).flatMap { k -> [Float] in
            let i = k % 8, j = k / 8
            let b = (i * w / 8, j * h / 8, (i + 1) * w / 8, (j + 1) * h / 8)
            let c = (0..<3).map { ch in mean(b.0, b.1, b.2, b.3) { Double(px[$0 * 4 + ch]) / 255 } }
            let (l, p, q) = Lab.from(c[0], c[1], c[2])
            return [Float(l), Float(p), Float(q)]
        }
        // difference hash: is each of 9 x 8 tiles brighter than the next
        var hash: UInt64 = 0
        for j in 0..<8 {
            let row = (0..<9).map { i in mean(i * w / 9, j * h / 8, (i + 1) * w / 9, (j + 1) * h / 8) { luma[$0] } }
            for i in 0..<8 { hash = hash << 1 | (row[i] > row[i + 1] ? 1 : 0) }
        }
        info.hash = hash
        // the sharpest of 8 x 8 tiles, so that a soft background does not count as blur
        var top = 0.0
        for j in 0..<8 {
            for i in 0..<8 {
                var s = 0.0, ss = 0.0, k = 0.0
                for y in max(1, j * h / 8)..<min(h - 1, (j + 1) * h / 8) {
                    for x in max(1, i * w / 8)..<min(w - 1, (i + 1) * w / 8) {
                        let p = y * w + x
                        let v = 4 * luma[p] - luma[p - 1] - luma[p + 1] - luma[p - w] - luma[p + w]
                        s += v; ss += v * v; k += 1
                    }
                }
                if k > 0 { top = max(top, ss / k - pow(s / k, 2)) }
            }
        }
        info.sharpness = top
    }
}
