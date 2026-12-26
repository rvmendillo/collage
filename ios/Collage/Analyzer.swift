import CollageKit
import CoreGraphics
import Vision

/// Measures a photo on this device. Each Vision request runs on its own: one that is not available (some are not in the
/// simulator) leaves the others working.
enum Analyzer {
    static func analyze(_ full: CGImage) -> PhotoInfo {
        var info = PhotoInfo()
        guard let px = AssetStore.pixels(full, 512) else { return info }
        Measure.read(px.bytes, width: px.width, height: px.height, into: &info)

        let vision = VNImageRequestHandler(cgImage: full, orientation: .up)
        func run<R: VNRequest>(_ r: R) -> R? { (try? vision.perform([r])) == nil ? nil : r }

        info.faces = run(VNDetectFaceRectanglesRequest())?.results?.map { flip($0.boundingBox) } ?? []
        let people = VNDetectHumanRectanglesRequest()
        people.upperBodyOnly = false
        info.bodies = run(people)?.results?.filter { $0.confidence > 0.4 }.map { flip($0.boundingBox) } ?? []
        // a face without a body: guess the body, so that framing leaves room for it
        for f in info.faces where !info.bodies.contains(where: { $0.contains(f.mid) }) {
            info.bodies.append(Box(f.x - f.w, f.y - f.h * 0.5, f.w * 3, f.h * 5).intersection(.unit))
        }
        info.salient = run(VNGenerateAttentionBasedSaliencyImageRequest())?.results?.first?.salientObjects?.map { flip($0.boundingBox) } ?? []
        for l in run(VNClassifyImageRequest())?.results?.filter({ $0.confidence > 0.3 }).prefix(12) ?? [] {
            info.labels[l.identifier] = Double(l.confidence)
        }
        if let p = run(VNGenerateImageFeaturePrintRequest())?.results?.first, p.elementType == .float {
            let v = p.data.withUnsafeBytes { Array($0.bindMemory(to: Float.self).prefix(p.elementCount)) }
            let len = v.reduce(0) { $0 + $1 * $1 }.squareRoot()
            if len > 0 { info.print = v.map { $0 / len } }
        }
        return info
    }
    /// Vision's boxes have y up.
    private static func flip(_ r: CGRect) -> Box { Box(r.minX, 1 - r.maxY, r.width, r.height).intersection(.unit) }
}
