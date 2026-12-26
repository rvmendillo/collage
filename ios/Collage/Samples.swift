#if DEBUG
import CollageKit
import CoreGraphics
import Foundation

/// Drawn pictures for the UI tests: scenes with a figure, in different places and colors. No real photo is in the repository.
enum Samples {
    static func incoming(_ n: Int) -> [Incoming] { (0..<n).map { i in Incoming(name: "Sample \(i + 1)") { try data(i) } } }

    static func data(_ i: Int) throws -> Data {
        guard let img = picture(i) else { throw ImportError.unreadable }
        return try AssetStore.encode(img, png: false, quality: 0.9)
    }
    static func picture(_ i: Int) -> CGImage? {
        let portrait = i % 3 != 1, w = portrait ? 900 : 1200, h = portrait ? 1200 : 900
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let W = Double(w), H = Double(h), scene = i / 3 % 4
        func color(_ r: Double, _ g: Double, _ b: Double) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: 1) }
        let sky = [color(0.42, 0.65, 0.9), color(0.95, 0.7, 0.45), color(0.75, 0.8, 0.84), color(0.2, 0.2, 0.42)][scene]
        let ground = [color(0.1, 0.6, 0.56), color(0.5, 0.35, 0.25), color(0.42, 0.44, 0.45), color(0.15, 0.35, 0.3)][scene]
        c.setFillColor(sky); c.fill(CGRect(x: 0, y: 0, width: W, height: H))
        c.setFillColor(ground); c.fill(CGRect(x: 0, y: 0, width: W, height: H * 0.45))
        for k in 0..<14 { // clouds or buildings, and ripples, each picture its own
            let x = Double((k * 197 + i * 131) % w), y = H * (0.5 + 0.035 * Double((k * 5 + i * 3) % 13))
            c.setFillColor(CGColor(gray: 1, alpha: 0.55))
            if scene == 2 { c.fill(CGRect(x: x, y: H * 0.45, width: 70, height: y * 0.5)) } else { c.fillEllipse(in: CGRect(x: x, y: y, width: 190, height: 56)) }
            c.setFillColor(CGColor(gray: 1, alpha: 0.2))
            c.fill(CGRect(x: x, y: H * 0.03 * Double(k % 13), width: 160, height: 6))
        }
        // the figure
        let x = W * (0.35 + 0.1 * Double(i % 4)), s = H * 0.09
        c.setFillColor(color(0.96, 0.52, 0.12)); c.fill(CGRect(x: x - s, y: H * 0.12, width: 2 * s, height: H * 0.3))
        c.setFillColor(color(0.8, 0.6, 0.48)); c.fillEllipse(in: CGRect(x: x - s * 0.7, y: H * 0.42, width: 1.4 * s, height: 1.8 * s))
        c.setFillColor(color(0.1, 0.08, 0.08)); c.fillEllipse(in: CGRect(x: x - s * 0.75, y: H * 0.42 + 1.2 * s, width: 1.5 * s, height: 0.8 * s))
        return c.makeImage()
    }
}
#endif
