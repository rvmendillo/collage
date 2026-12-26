import Foundation

public enum Reason: String, Codable, CaseIterable, Sendable {
    case duplicate, blurry, exposure, screenshot, small, noMatch
    public var title: String {
        switch self {
        case .duplicate: "Almost the same as another photo"
        case .blurry: "Blurry"
        case .exposure: "Too dark or too bright"
        case .screenshot: "Screenshot"
        case .small: "Too small"
        case .noMatch: "Matches no other photo"
        }
    }
    /// The filter's name in the settings.
    public var filter: String {
        switch self {
        case .duplicate: "Near-duplicates"
        case .blurry: "Blurry photos"
        case .exposure: "Too dark or too bright"
        case .screenshot: "Screenshots"
        case .small: "Small images"
        case .noMatch: "Photos that match nothing"
        }
    }
}

/// Every threshold of the sorting.
public struct Tuning: Sendable {
    public var sameHash = 5 // of 64 bits
    public var samePrint = 0.3
    public var farPrint = 1.25 // feature prints this far apart have nothing in common
    public var blur = 30.0
    public var dark = 9.0, light = 95.0
    public var shortSide = 480
    /// Distances at which photos stop matching, for strictness 0 and 1.
    public var loose = 0.72, strict = 0.26
    public var related = 1.35 // times the matching distance
    public var trip: TimeInterval = 36 * 3600
    public init() {}
}

public struct SortOptions: Sendable, Hashable {
    /// 0 lets different photos share a collage, 1 wants them alike.
    public var strictness = 0.5
    public var filters = Set(Reason.allCases)
    public var perCollage = 9
    public init() {}
}

public struct SortGroup: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var photos: [String]
    /// Groups with the same number go in one larger collage. nil: a separate collage.
    public var larger: Int?
    public init(id: UUID = UUID(), photos: [String], larger: Int? = nil) { self.id = id; self.photos = photos; self.larger = larger }
}

public struct SetAside: Codable, Hashable, Identifiable, Sendable {
    public var photo: String
    public var reason: Reason
    /// The photo that was kept instead, for a duplicate.
    public var kept: String?
    public var id: String { photo }
    public init(photo: String, reason: Reason, kept: String? = nil) { self.photo = photo; self.reason = reason; self.kept = kept }
}

/// The sorted selection. Every photo is in exactly one group or set aside, whatever the user does with it.
public struct Sorting: Codable, Hashable, Sendable {
    public private(set) var groups: [SortGroup]
    public private(set) var aside: [SetAside]
    public init(groups: [SortGroup], aside: [SetAside]) { self.groups = groups; self.aside = aside }

    public var photos: [String] { groups.flatMap(\.photos) + aside.map(\.photo) }

    private mutating func take(_ photo: String) {
        for i in groups.indices { groups[i].photos.removeAll { $0 == photo } }
        aside.removeAll { $0.photo == photo }
    }
    private mutating func tidy() {
        groups.removeAll { $0.photos.isEmpty }
        for (n, k) in Dictionary(grouping: groups.filter { $0.larger != nil }, by: { $0.larger! }) where k.count < 2 {
            for i in groups.indices where groups[i].larger == n { groups[i].larger = nil }
        }
    }
    /// Moves or restores a photo to a group, or to a new group of its own.
    public mutating func move(_ photo: String, to group: UUID?) {
        guard photos.contains(photo), group == nil || groups.contains(where: { $0.id == group }) else { return }
        take(photo)
        if let i = groups.firstIndex(where: { $0.id == group }) { groups[i].photos.append(photo) } else { groups.append(SortGroup(photos: [photo])) }
        tidy()
    }
    public mutating func setAside(_ photo: String) {
        guard photos.contains(photo) else { return }
        take(photo)
        aside.append(SetAside(photo: photo, reason: .noMatch))
        tidy()
    }
    public mutating func merge(_ a: UUID, into b: UUID) {
        guard a != b, let i = groups.firstIndex(where: { $0.id == a }), let j = groups.firstIndex(where: { $0.id == b }) else { return }
        groups[j].photos += groups[i].photos
        groups.remove(at: i)
        tidy()
    }
    /// Halves a group, in its order.
    public mutating func split(_ g: UUID) {
        guard let i = groups.firstIndex(where: { $0.id == g }), groups[i].photos.count > 1 else { return }
        let half = (groups[i].photos.count + 1) / 2
        let rest = SortGroup(photos: Array(groups[i].photos.dropFirst(half)), larger: groups[i].larger)
        groups[i].photos = Array(groups[i].photos.prefix(half))
        groups.insert(rest, at: i + 1)
    }
    public mutating func separate(_ g: UUID) {
        guard let i = groups.firstIndex(where: { $0.id == g }) else { return }
        groups[i].larger = nil
        tidy()
    }
    /// Puts a group in the same larger collage as another.
    public mutating func join(_ g: UUID, with other: UUID) {
        guard g != other, let i = groups.firstIndex(where: { $0.id == g }), let j = groups.firstIndex(where: { $0.id == other }) else { return }
        let n = groups[j].larger ?? (groups.compactMap(\.larger).max() ?? -1) + 1
        groups[i].larger = n; groups[j].larger = n
        tidy()
    }
    /// Adds another sorted selection, leaving the groups as they are.
    public mutating func append(_ o: Sorting) {
        let base = (groups.compactMap(\.larger).max() ?? -1) + 1, have = Set(photos)
        groups += o.groups.map { g in
            SortGroup(id: g.id, photos: g.photos.filter { !have.contains($0) }, larger: g.larger.map { $0 + base })
        }
        aside += o.aside.filter { !have.contains($0.photo) }
        tidy()
    }
    /// The collages to make: each entry is one collage, or the groups of one larger collage.
    public var plans: [[SortGroup]] {
        var out: [[SortGroup]] = [], at: [Int: Int] = [:]
        for g in groups {
            if let n = g.larger {
                if let i = at[n] { out[i].append(g) } else { at[n] = out.count; out.append([g]) }
            } else { out.append([g]) }
        }
        return out
    }
}

public enum Sorter {
    /// `always`: when nothing matches, the closest pair still makes a collage.
    public static func sort(_ photos: [Asset], _ opt: SortOptions = SortOptions(), _ tune: Tuning = Tuning(), always: Bool = true) -> Sorting {
        var aside: [SetAside] = [], keep: [Asset] = []
        for p in photos {
            if let r = fault(p, opt, tune) { aside.append(SetAside(photo: p.id, reason: r)) } else { keep.append(p) }
        }
        if opt.filters.contains(.duplicate) {
            var best: [Asset] = []
            for p in keep {
                if let i = best.firstIndex(where: { same($0.info, p.info, tune) }) {
                    let (win, lose) = quality(p.info) > quality(best[i].info) ? (p, best[i]) : (best[i], p)
                    for k in aside.indices where aside[k].kept == lose.id { aside[k].kept = win.id }
                    aside.append(SetAside(photo: lose.id, reason: .duplicate, kept: win.id))
                    best[i] = win
                } else { best.append(p) }
            }
            keep = best
        }
        guard keep.count > 1 else {
            if always || keep.isEmpty { return Sorting(groups: keep.isEmpty ? [] : [SortGroup(photos: keep.map(\.id))], aside: aside) }
            return Sorting(groups: [], aside: aside + keep.map { SetAside(photo: $0.id, reason: .noMatch) })
        }

        let n = keep.count
        var d = [[Double]](repeating: [Double](repeating: 0, count: n), count: n)
        for i in 0..<n { for j in 0..<i { d[i][j] = distance(keep[i].info, keep[j].info, tune); d[j][i] = d[i][j] } }
        func link(_ a: [Int], _ b: [Int]) -> Double {
            var s = 0.0
            for i in a { for j in b { s += d[i][j] } }
            return s / Double(a.count * b.count)
        }
        let limit = tune.loose + (tune.strict - tune.loose) * min(1, max(0, opt.strictness))
        var sets = (0..<n).map { [$0] }
        while sets.count > 1 {
            var best = (Double.infinity, 0, 0)
            for i in sets.indices { for j in 0..<i { let v = link(sets[i], sets[j]); if v < best.0 { best = (v, j, i) } } }
            // nothing matches at this strictness: still join the closest pair, so there is always a collage
            guard best.0 <= limit || always && !sets.contains(where: { $0.count > 1 }) else { break }
            sets[best.1] += sets.remove(at: best.2)
        }
        // a photo on its own joins the nearest group if it is close enough, or is set aside
        var groups = sets.filter { $0.count > 1 }
        for s in sets where s.count == 1 {
            let near = groups.indices.min { link(groups[$0], s) < link(groups[$1], s) } ?? -1
            if near >= 0, !opt.filters.contains(.noMatch) || link(groups[near], s) <= limit * 1.1 { groups[near] += s } else {
                aside.append(SetAside(photo: keep[s[0]].id, reason: .noMatch))
            }
        }
        func order(_ a: Int, _ b: Int) -> Bool {
            switch (keep[a].info.taken, keep[b].info.taken) {
            case let (x?, y?) where x != y: x < y
            default: a < b
            }
        }
        groups = groups.map { $0.sorted(by: order) }.sorted { order($0[0], $1[0]) }

        // groups that belong together: near in time or in look
        var parent = Array(groups.indices)
        func top(_ i: Int) -> Int { parent[i] == i ? i : top(parent[i]) }
        for i in groups.indices {
            for j in 0..<i where top(i) != top(j) {
                if link(groups[i], groups[j]) <= limit * tune.related || closeInTime(groups[i], groups[j], keep, tune) { parent[top(i)] = top(j) }
            }
        }
        var out: [SortGroup] = [], number = 0
        for root in groups.indices where top(root) == root {
            let parts = groups.indices.filter { top($0) == root }.flatMap { chunks(groups[$0], max: max(2, min(Frames.maxCount, opt.perCollage))) }
            // up to four collages in one larger collage
            for batch in parts.count > 1 ? chunks(parts, max: 4) : [parts] {
                out += batch.map { SortGroup(photos: $0.map { keep[$0].id }, larger: batch.count > 1 ? number : nil) }
                if batch.count > 1 { number += 1 }
            }
        }
        return Sorting(groups: out, aside: aside)
    }

    /// Even parts of at most `max`, none much smaller than the others.
    static func chunks<T>(_ a: [T], max: Int) -> [[T]] {
        guard a.count > max else { return [a] }
        let k = (a.count + max - 1) / max
        return (0..<k).map { Array(a[$0 * a.count / k..<($0 + 1) * a.count / k]) }
    }

    static func fault(_ p: Asset, _ o: SortOptions, _ t: Tuning) -> Reason? {
        let i = p.info
        if o.filters.contains(.screenshot), i.screenshot { return .screenshot }
        if o.filters.contains(.small), min(p.width, p.height) < t.shortSide { return .small }
        if o.filters.contains(.exposure), i.tone.l < t.dark || i.tone.l > t.light { return .exposure }
        if o.filters.contains(.blurry), i.sharpness < t.blur { return .blurry }
        return nil
    }
    static func quality(_ i: PhotoInfo) -> Double { min(i.sharpness, 2000) / 2000 + Double(min(3, i.faces.count)) }

    static func same(_ a: PhotoInfo, _ b: PhotoInfo, _ t: Tuning) -> Bool {
        guard !a.thumb.isEmpty, (a.hash ^ b.hash).nonzeroBitCount <= t.sameHash, thumbDistance(a, b) < 0.12 else { return false }
        if let p = printDistance(a, b) { return p <= t.samePrint }
        return true
    }
    static func printDistance(_ a: PhotoInfo, _ b: PhotoInfo) -> Double? {
        guard !a.print.isEmpty, a.print.count == b.print.count else { return nil }
        var s = 0.0
        for (x, y) in zip(a.print, b.print) { let d = Double(x - y); s += d * d }
        return s.squareRoot()
    }
    static func thumbDistance(_ a: PhotoInfo, _ b: PhotoInfo) -> Double {
        guard !a.thumb.isEmpty, a.thumb.count == b.thumb.count else { return 0.5 }
        var s = 0.0
        for (x, y) in zip(a.thumb, b.thumb) { let d = Double(x - y); s += d * d }
        return min(1, (s / Double(a.thumb.count / 3)).squareRoot() / 60)
    }

    /// 0 for the same scene, 1 for nothing in common.
    static func distance(_ a: PhotoInfo, _ b: PhotoInfo, _ t: Tuning) -> Double {
        var sum = 0.0, weight = 0.0
        func add(_ v: Double, _ w: Double) { sum += min(1, max(0, v)) * w; weight += w }
        if let p = printDistance(a, b) { add(p / t.farPrint, 4) } else { add(thumbDistance(a, b), 3) }
        if !a.labels.isEmpty, !b.labels.isEmpty {
            var both = 0.0, any = 0.0
            for k in Set(a.labels.keys).union(b.labels.keys) { let x = a.labels[k] ?? 0, y = b.labels[k] ?? 0; both += min(x, y); any += max(x, y) }
            add(any > 0 ? 1 - both / any : 1, 2)
        }
        add(a.tone.distance(b.tone), 2)
        if let x = a.taken, let y = b.taken { add(abs(x.timeIntervalSince(y)) / (6 * 3600), 1.5) }
        add(a.hasPeople == b.hasPeople ? 0 : 1, 0.5)
        return sum / weight
    }
    private static func closeInTime(_ a: [Int], _ b: [Int], _ p: [Asset], _ t: Tuning) -> Bool {
        let x = a.compactMap { p[$0].info.taken }, y = b.compactMap { p[$0].info.taken }
        guard let x0 = x.min(), let x1 = x.max(), let y0 = y.min(), let y1 = y.max() else { return false }
        return max(x0, y0).timeIntervalSince(min(x1, y1)) <= t.trip
    }
}

/// Turns a sorted selection into projects.
public enum Builder {
    static let larger: [Int: [String]] = [2: ["larger-stack", "larger-side"], 3: ["larger-hero", "larger-rows", "larger-lean"], 4: ["larger-2x2"]]

    /// For each collage to make, some choices, best first. With the scope "all", every collage shares one tone, also
    /// between separate collages.
    public static func projects(_ s: Sorting, photos: [Asset], size: CanvasSize, style: Style = Style(), look: Look = Look(), choices: Int = 5) -> [[Project]] {
        let by = Dictionary(photos.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var look = look
        if look.scope == .all, look.source == .photos { look.source = .shared(.average(s.groups.flatMap(\.photos).compactMap { by[$0]?.info.tone })) }
        if look.scope == .all, case .reference(let id) = look.source, let a = by[id] { look.source = .shared(a.info.tone) }
        return s.plans.enumerated().map { n, plan in
            let parts = plan.map { $0.photos.compactMap { by[$0] } }
            let all = parts.flatMap { $0 }
            var own = look
            if case .reference(let id) = own.source, !all.contains(where: { $0.id == id }), let a = by[id] { own.source = .shared(a.info.tone) }
            func project(_ c: Collage) -> Project {
                var p = Project(name: "Collage \(n + 1)", size: size, root: c, look: own, assets: all)
                let used = Set(c.assets) // a hand-made group can be larger than any frame
                p.addToTray(all.map(\.id).filter { !used.contains($0) })
                return p
            }
            if parts.count == 1 { return AutoLayout.choices(parts[0], aspect: size.aspect, style: style, limit: choices).map { project($0.collage) } }
            // a larger collage: photos of groups past the fourth wait in the tray
            let use = Array(parts.prefix(4)), frames = Self.larger[use.count]!
            var known: [String: [AutoLayout.Choice]] = [:] // the same group in the same cell is laid out once
            return (0..<choices).compactMap { k -> Project? in
                let f = Frames.find(frames[k % frames.count])
                let cells = f.layout(aspect: size.aspect).cells
                var fresh = false
                let inner = use.enumerated().map { i, g -> Content in
                    let key = "\(f.id) \(i)"
                    let c = known[key] ?? AutoLayout.choices(g, aspect: cells[i].box.aspect * size.aspect, style: style, limit: choices)
                    known[key] = c
                    // different frames side by side, and different ones in each choice
                    let turn = (k / frames.count + i) % c.count
                    if k < frames.count || (k / frames.count) < c.count { fresh = true }
                    return .collage(c[turn].collage)
                }
                return fresh ? project(Collage(frame: f.id, contents: inner, style: style)) : nil
            }
        }
    }
}

extension Project {
    mutating func addToTray(_ ids: [String]) { for i in ids { toTray(.photo(PlacedPhoto(i))) } }
}
