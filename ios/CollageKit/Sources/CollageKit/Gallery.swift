import Foundation

/// Photos taken around the same time, sorted into collages.
public struct GalleryEvent: Identifiable, Sendable {
    public let id: Int
    public let from, to: Date?
    /// Photos from different days that look alike.
    public let mixed: Bool
    public var sorting: Sorting
}

/// Sorts a whole photo library. Photos are first split into events by time, so the work grows with the number of photos
/// and not with its square, and a collage tells of one occasion. What fits nowhere in its event is tried once more
/// against the leftovers of the other events.
public enum Gallery {
    static let gap: TimeInterval = 8 * 3600
    static let most = 120

    public static func sort(_ photos: [Asset], _ opt: SortOptions = SortOptions(), _ tune: Tuning = Tuning(), stop: () -> Bool = { false }) -> [GalleryEvent] {
        let dated = photos.filter { $0.info.taken != nil }.sorted { $0.info.taken! < $1.info.taken! }
        var out: [GalleryEvent] = [], rest = photos.filter { $0.info.taken == nil }
        func add(_ s: Sorting, _ p: [Asset], mixed: Bool) {
            guard !s.photos.isEmpty else { return }
            out.append(GalleryEvent(id: out.count, from: p.first?.info.taken, to: p.last?.info.taken, mixed: mixed, sorting: s))
        }
        for e in events(dated) where !stop() {
            let s = Sorter.sort(e, opt, tune, always: false)
            let lost = Set(s.aside.filter { $0.reason == .noMatch }.map(\.photo))
            rest += e.filter { lost.contains($0.id) }
            add(Sorting(groups: s.groups, aside: s.aside.filter { $0.reason != .noMatch }), e, mixed: false)
        }
        for part in Sorter.chunks(rest, max: most) where !stop() { add(Sorter.sort(part, opt, tune, always: false), part, mixed: true) }
        return out
    }

    /// Breaks at long gaps, then keeps breaking events that are too large at their longest gap.
    static func events(_ p: [Asset]) -> [[Asset]] {
        guard !p.isEmpty else { return [] }
        func space(_ i: Int) -> TimeInterval { p[i].info.taken!.timeIntervalSince(p[i - 1].info.taken!) }
        var out: [Range<Int>] = [], todo: [Range<Int>] = [], start = 0
        for i in p.indices.dropFirst() where space(i) > gap { todo.append(start..<i); start = i }
        todo.append(start..<p.count)
        todo.reverse()
        while let r = todo.popLast() {
            guard r.count > most else { out.append(r); continue }
            // away from the ends, so that the parts keep a useful size
            let edge = r.count / 5, mid = r.lowerBound + r.count / 2
            let at = ((r.lowerBound + edge)..<(r.upperBound - edge)).max { (space($0), -abs($0 - mid)) < (space($1), -abs($1 - mid)) } ?? mid
            todo.append(at..<r.upperBound); todo.append(r.lowerBound..<at)
        }
        return out.map { Array(p[$0]) }
    }
}
