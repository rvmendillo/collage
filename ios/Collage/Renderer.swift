import CollageKit
import CoreGraphics
import CoreImage
import Foundation

/// Draws a scene. The preview and the export both use this.
enum Renderer {
    /// `cg` has its origin at the top left, one unit per scene point.
    static func draw(_ scene: CollageScene, in cg: CGContext, placeholders: Bool, image: (_ slot: [Int], _ asset: String, _ frame: Box) -> CGImage?) {
        // photos bleed under each other by a pixel, so that no line of background shows between cells without a border
        let bleed = 1.5 / max(0.01, abs(cg.ctm.a) + abs(cg.ctm.b))
        cg.interpolationQuality = .high
        for op in scene.ops {
            switch op {
            case .fill(let paths, let color):
                for p in paths { cg.addPath(p.cgPath()) }
                cg.setFillColor(.of(color))
                cg.fillPath()
            case .photo(let cell, let asset, let frame):
                cg.saveGState()
                cg.addPath(clip(cell, bleed)); cg.clip()
                if let img = image(cell.slot, asset, frame) {
                    cg.translateBy(x: frame.x, y: frame.maxY)
                    cg.scaleBy(x: 1, y: -1)
                    cg.draw(img, in: CGRect(x: 0, y: 0, width: frame.w, height: frame.h))
                } else if placeholders { wash(cell, cg) }
                cg.restoreGState()
            case .empty(let cell):
                guard placeholders else { continue }
                cg.saveGState()
                cg.addPath(clip(cell, bleed)); cg.clip()
                wash(cell, cg)
                cg.restoreGState()
            case .push(let cell):
                cg.saveGState()
                cg.addPath(clip(cell, bleed)); cg.clip()
            case .pop:
                cg.restoreGState()
            case .borders(let lines, let width, let color, let cells):
                cg.saveGState()
                for c in cells { cg.addPath(c.cgPath()) }
                cg.clip()
                for l in lines { cg.addPath(l.cgPath(closed: false)) }
                cg.setStrokeColor(.of(color)); cg.setLineWidth(width); cg.setLineCap(.square); cg.setLineJoin(.round)
                cg.strokePath()
                cg.restoreGState()
            }
        }
    }
    private static func wash(_ cell: SceneCell, _ cg: CGContext) {
        cg.setFillColor(CGColor(gray: 0.88, alpha: 1))
        cg.fill(cell.box.rect.insetBy(dx: -4, dy: -4))
    }

    /// The outline a cell's photo is cut to: the cell, or the cell between its borders with round corners.
    static func clip(_ cell: SceneCell, _ bleed: Double) -> CGPath {
        let path = cell.path.cgPath()
        func band(_ p: CGPath, _ w: Double) -> CGPath { p.copy(strokingWithWidth: w, lineCap: .square, lineJoin: .miter, miterLimit: 10) }
        guard cell.radius > 0 else { return path.union(band(path, bleed)) }
        let sides = CGMutablePath()
        for s in cell.separators { sides.addPath(s.cgPath(closed: false)) }
        var r = min(cell.radius, min(cell.box.w, cell.box.h) * 0.45)
        while r > 0.5 {
            var core = path.subtracting(band(path, 2 * r))
            if cell.border > 0, !sides.isEmpty { core = core.subtracting(band(sides, 2 * r + cell.border)) }
            if !core.isEmpty { return core.union(core.copy(strokingWithWidth: 2 * r, lineCap: .round, lineJoin: .round, miterLimit: 10)) }
            r /= 2 // too round for this cell
        }
        return path
    }

    // MARK: Color

    nonisolated(unsafe) private static let context = CIContext(options: [.cacheIntermediates: false])

    static func graded(_ img: CGImage, _ g: GradeKey) -> CGImage {
        guard g.strength > 0 else { return img }
        let table = Grade.table(from: g.from, to: g.to, strength: g.strength, people: g.people)
        let data = table.withUnsafeBufferPointer { Data(buffer: $0) }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let input = CIImage(cgImage: img)
        let out = input.applyingFilter("CIColorCubeWithColorSpace", parameters: ["inputCubeDimension": Grade.size, "inputCubeData": data, "inputColorSpace": space])
        return context.createCGImage(out, from: input.extent, format: .RGBA8, colorSpace: space) ?? img
    }

    // MARK: Export

    /// The finished collage at `scale` times its size.
    static func export(_ p: Project, scale: Int, png: Bool) throws -> Data {
        let w = p.size.width * scale, h = p.size.height * scale
        guard let cg = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                 bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw ExportError.tooLarge }
        cg.translateBy(x: 0, y: Double(h)); cg.scaleBy(x: 1, y: -1)
        var missing = 0
        draw(CollageScene(p, width: Double(w), height: Double(h)), in: cg, placeholders: false) { slot, id, frame in
            guard let a = p.assets[id], let img = AssetStore.load(a.file, side: Int(max(frame.w, frame.h).rounded(.up))) else { missing += 1; return nil }
            return GradeKey(p, slot, a).map { graded(img, $0) } ?? img
        }
        guard missing == 0 else { throw ExportError.missing(missing) }
        guard let img = cg.makeImage() else { throw ExportError.tooLarge }
        return try AssetStore.encode(img, png: png, quality: 0.95)
    }
}

enum ExportError: LocalizedError {
    case tooLarge, missing(Int)
    var errorDescription: String? {
        switch self {
        case .tooLarge: "There is not enough memory for this size. Try 1x."
        case .missing(let n): "\(n) photo(s) of this collage could not be read, so nothing was exported."
        }
    }
}

/// How one photo is graded, for the cache and the filter.
struct GradeKey: Hashable, Sendable {
    let from, to: ToneStats
    let strength: Double
    let people: Bool
    init?(_ p: Project, _ slot: [Int], _ a: Asset) {
        guard let t = p.target(for: slot) else { return nil }
        from = a.info.tone; to = t; people = a.info.hasPeople
        strength = (p.look.strength * 20).rounded() / 20
    }
}
