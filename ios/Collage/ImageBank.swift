import CollageKit
import Observation
import SwiftUI

/// The photos of the previews, at one size, graded.
@MainActor @Observable final class ImageBank {
    struct Key: Hashable { let file: String; let grade: GradeKey? }

    private(set) var pics: [Key: Pic] = [:]
    /// The last picture of each file, shown while a new grade is made.
    private var last: [String: Pic] = [:]
    @ObservationIgnored private var raw: [String: Pic] = [:]
    @ObservationIgnored private let side: Int

    init(side: Int) { self.side = side }

    static func keys(_ p: Project) -> [[Int]: Key] {
        var out: [[Int]: Key] = [:]
        for s in p.photoSlots {
            if case .photo(let ph)? = p.content(s), let a = p.assets[ph.asset] { out[s] = Key(file: a.file, grade: GradeKey(p, s, a)) }
        }
        return out
    }
    /// The pictures of a project's slots, as far as they are ready.
    func images(_ p: Project) -> [[Int]: Pic] {
        Self.keys(p).compactMapValues { pics[$0] ?? last[$0.file] }
    }
    func load(_ p: Project) async {
        let keys = Set(Self.keys(p).values)
        for k in keys where pics[k] == nil {
            if Task.isCancelled { return }
            let side = side, had = raw[k.file]
            let made = await Task.detached(priority: .userInitiated) { () -> (Pic, Pic)? in
                guard let r = had ?? AssetStore.load(k.file, side: side).map({ Pic(cg: $0) }) else { return nil }
                return (r, k.grade.map { Pic(cg: Renderer.graded(r.cg, $0)) } ?? r)
            }.value
            guard let (r, g) = made else { continue }
            raw[k.file] = r; pics[k] = g; last[k.file] = g
        }
    }
    /// Forgets what this project no longer shows.
    func trim(_ p: Project) {
        let keys = Set(Self.keys(p).values), files = Set(p.assets.values.map(\.file))
        pics = pics.filter { keys.contains($0.key) }
        raw = raw.filter { files.contains($0.key) }
        last = last.filter { files.contains($0.key) }
    }
}

/// A project, drawn as it will be exported.
struct CollagePreview: View {
    let project: Project
    let bank: ImageBank
    var placeholders = true

    var body: some View {
        let images = bank.images(project)
        Canvas { ctx, size in
            ctx.withCGContext { cg in
                Renderer.draw(CollageScene(project, width: size.width, height: size.height), in: cg, placeholders: placeholders) { slot, _, _ in images[slot]?.cg }
            }
        }
        .aspectRatio(project.size.aspect, contentMode: .fit)
        .task(id: Set(ImageBank.keys(project).values)) {
            await bank.load(project)
        }
    }
}

/// One photo as a small square.
struct Thumb: View {
    let asset: Asset
    var side: CGFloat = 72
    @State private var pic: Pic?
    var body: some View {
        ZStack {
            Color(.secondarySystemFill)
            if let pic { Image(decorative: pic.cg, scale: 1).resizable().scaledToFill() }
        }
        .frame(width: side, height: side)
        .clipShape(.rect(cornerRadius: 8))
        .contentShape(.rect)
        .task(id: asset.file) {
            let file = asset.file, px = Int(side * 3)
            pic = await Task.detached { AssetStore.load(file, side: px).map { Pic(cg: $0) } }.value
        }
    }
}
