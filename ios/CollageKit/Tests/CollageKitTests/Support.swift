import Foundation
@testable import CollageKit

func asset(_ id: String, _ w: Int = 3000, _ h: Int = 4000, _ change: (inout PhotoInfo) -> Void = { _ in }) -> Asset {
    var i = PhotoInfo()
    change(&i)
    return Asset(id: id, file: id + ".jpg", name: id, width: w, height: h, info: i)
}
/// A photo of a scene: photos of one scene have close feature prints, tones and times.
func shot(_ id: String, scene: Int, _ n: Int = 0, hour: Double = 0, people: Bool = true) -> Asset {
    asset(id) { i in
        var p = [Float](repeating: 0, count: 16)
        p[scene] = 0.9; p[(scene + 1 + n % 3) % 16] = 0.35
        i.print = p
        i.labels = ["scene\(scene)": 0.9, "outdoor": 0.3]
        i.tone = ToneStats(l: 40 + Double(scene) * 3, a: Double(scene % 3) * 8 - 8, b: Double(scene % 4) * 8 - 12, spread: 20, chroma: 20)
        i.hash = 0x9E37_79B9_7F4A_7C15 &* UInt64(scene * 31 + n + 1)
        i.thumb = (0..<192).map { Float(($0 * (scene + 2) + n * 40) % 90) }
        i.taken = Date(timeIntervalSince1970: 1_700_000_000 + hour * 3600)
        if people { i.faces = [Box(0.45, 0.3, 0.1, 0.1)]; i.bodies = [Box(0.35, 0.28, 0.3, 0.6)] }
    }
}
struct Dice: RandomNumberGenerator {
    var s: UInt64
    mutating func next() -> UInt64 { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s }
}
