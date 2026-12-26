import Foundation

public struct RGBA: Codable, Hashable, Sendable {
    public var r, g, b, a: Double
    public init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) { self.r = r; self.g = g; self.b = b; self.a = a }
    public static let white = RGBA(1, 1, 1)
}

public struct CanvasSize: Codable, Hashable, Identifiable, Sendable {
    public var name: String
    public var width, height: Int
    public init(_ name: String, _ width: Int, _ height: Int) { self.name = name; self.width = width; self.height = height }
    public var id: String { "\(name)-\(width)x\(height)" }
    public var aspect: Double { Double(width) / Double(height) }

    public static let presets: [CanvasSize] = [
        CanvasSize("Instagram portrait", 1080, 1350),
        CanvasSize("Instagram square", 1080, 1080),
        CanvasSize("Instagram 3:4", 1080, 1440),
        CanvasSize("Story, Reel, TikTok", 1080, 1920),
        CanvasSize("Facebook link", 1200, 630),
        CanvasSize("X post", 1600, 900),
        CanvasSize("Pinterest pin", 1000, 1500),
        CanvasSize("YouTube thumbnail", 1280, 720),
        CanvasSize("LinkedIn post", 1200, 627),
    ]
    public static let limits = 320...4096
    /// A custom size, held within what can be exported.
    public static func custom(_ w: Int, _ h: Int) -> CanvasSize {
        func fit(_ v: Int) -> Int { min(limits.upperBound, max(limits.lowerBound, v)) }
        return CanvasSize("Custom", fit(w), fit(h))
    }
}

/// How a photo sits in its cell: the photo point shown at the middle of the cell, and the zoom over just covering it.
public struct Placement: Codable, Hashable, Sendable {
    public var zoom: Double
    public var focus: Pt
    /// Shows the whole image instead of covering the cell (for logos).
    public var whole: Bool
    public init(zoom: Double = 1, focus: Pt = Pt(0.5, 0.5), whole: Bool = false) { self.zoom = zoom; self.focus = focus; self.whole = whole }

    public static let maxZoom = 5.0

    /// The size of the photo in cell units, for a photo and a cell with these aspect ratios.
    func size(photo: Double, cell: Double) -> (w: Double, h: Double) {
        let ratio = photo / cell // photo width over cell width when heights match
        let base = whole ? min(1, 1 / ratio) : max(1, 1 / ratio)
        return (ratio * base * zoom, base * zoom)
    }
    /// The nearest placement that still covers the cell (or, for a whole image, stays in it).
    public func clamped(photo: Double, cell: Double) -> Placement {
        var p = self
        p.zoom = min(Self.maxZoom, max(whole ? 0.2 : 1, zoom.isFinite ? zoom : 1))
        let s = p.size(photo: photo, cell: cell)
        func hold(_ f: Double, _ size: Double) -> Double {
            let half = 0.5 / size
            guard half < 0.5, f.isFinite else { return 0.5 }
            return min(1 - half, max(half, f))
        }
        p.focus = Pt(hold(focus.x, s.w), hold(focus.y, s.h))
        return p
    }
    /// Where the photo lands, for a cell box.
    public func frame(photo: Double, in cell: Box) -> Box {
        let p = clamped(photo: photo, cell: cell.aspect), s = p.size(photo: photo, cell: cell.aspect)
        let w = s.w * cell.w, h = s.h * cell.h
        return Box(cell.mid.x - p.focus.x * w, cell.mid.y - p.focus.y * h, w, h)
    }
}

public struct PlacedPhoto: Codable, Hashable, Sendable {
    public var asset: String
    public var placement: Placement
    public init(_ asset: String, _ placement: Placement = Placement()) { self.asset = asset; self.placement = placement }
}

public enum Content: Codable, Hashable, Sendable {
    case empty
    case photo(PlacedPhoto)
    case collage(Collage)
}

public struct Style: Codable, Hashable, Sendable {
    /// Widths are parts of the canvas's shorter side.
    public var border = 0.012
    public var outer = 0.0
    public var radius = 0.0
    public var color = RGBA.white
    public var background = RGBA.white
    public init() {}
}

public struct Collage: Codable, Hashable, Sendable {
    public private(set) var frame: String
    public private(set) var slots: [Content]
    public var style: Style

    public init(frame: String, contents: [Content] = [], style: Style = Style()) {
        let f = Frames.find(frame)
        self.frame = f.id
        self.style = style
        slots = Array(contents.prefix(f.count)) + Array(repeating: .empty, count: max(0, f.count - contents.count))
    }

    public var hasCollages: Bool { slots.contains { if case .collage = $0 { true } else { false } } }

    /// Photos in order, nested ones included.
    public var assets: [String] {
        slots.flatMap { s -> [String] in
            switch s {
            case .empty: []
            case .photo(let p): [p.asset]
            case .collage(let c): c.assets
            }
        }
    }

    /// Changes the frame. Contents keep their order, empty cells close up, and what no longer fits is returned.
    mutating func setFrame(_ id: String) -> [Content] {
        let f = Frames.find(id)
        var c = slots
        if c.count > f.count {
            c = c.filter { $0 != .empty }
        }
        // the crops were made for other cells: start again from the middle of what was shown
        let over = Array(c.dropFirst(f.count))
        frame = f.id
        slots = Array(c.prefix(f.count)) + Array(repeating: .empty, count: max(0, f.count - c.count))
        return over
    }
    mutating func set(_ i: Int, _ c: Content) { if slots.indices.contains(i) { slots[i] = c } }
}

/// What is known about an imported photo.
public struct Asset: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var file: String
    public var name: String
    public var width, height: Int
    public var info: PhotoInfo
    public init(id: String, file: String, name: String, width: Int, height: Int, info: PhotoInfo) {
        self.id = id; self.file = file; self.name = name; self.width = width; self.height = height; self.info = info
    }
    public var aspect: Double { height > 0 ? Double(width) / Double(height) : 1 }
    /// An image with see-through parts (kept as PNG) is a logo: it is shown whole, not cropped.
    public var isLogo: Bool { file.hasSuffix(".png") }
    /// Files with this start are photos in the photo library, not copies in the app.
    public static let linkedMark = "ph:"
    public var isLinked: Bool { file.hasPrefix(Self.linkedMark) }
    /// Without what only the sorting needs, to keep projects small.
    var light: Asset { var a = self; a.info.print = []; a.info.thumb = []; return a }
}

public enum EditError: Error, Equatable { case tooDeep, noSuchSlot }

public struct Project: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var modified: Date
    public var size: CanvasSize
    public var root: Collage
    public var look: Look
    public private(set) var assets: [String: Asset]
    /// Photos of this project that are in no cell.
    public private(set) var tray: [String]

    public init(id: UUID = UUID(), name: String, size: CanvasSize = CanvasSize.presets[0], root: Collage, look: Look = Look(), assets: [Asset] = [], tray: [String] = [], modified: Date = Date()) {
        self.id = id; self.name = name; self.size = size; self.root = root; self.look = look; self.modified = modified
        self.assets = Dictionary(assets.map { ($0.id, $0.light) }, uniquingKeysWith: { a, _ in a })
        self.tray = tray
    }

    // MARK: Slots. A slot is found by its position in the outer collage, then in the nested one.

    public func content(_ slot: [Int]) -> Content? {
        guard let i = slot.first, root.slots.indices.contains(i) else { return nil }
        if slot.count == 1 { return root.slots[i] }
        guard slot.count == 2, case .collage(let c) = root.slots[i], c.slots.indices.contains(slot[1]) else { return nil }
        return c.slots[slot[1]]
    }
    /// The collage at a slot ([] is the outer one).
    public func collage(_ slot: [Int]) -> Collage? {
        if slot.isEmpty { return root }
        guard slot.count == 1, case .collage(let c)? = content(slot) else { return nil }
        return c
    }
    public var photoSlots: [[Int]] {
        root.slots.indices.flatMap { i -> [[Int]] in
            if case .collage(let c) = root.slots[i] { return c.slots.indices.map { [i, $0] } }
            return [[i]]
        }
    }
    public mutating func setContent(_ slot: [Int], _ c: Content) throws {
        guard content(slot) != nil else { throw EditError.noSuchSlot }
        if case .collage(let inner) = c, slot.count > 1 || inner.hasCollages { throw EditError.tooDeep }
        if slot.count == 1 { root.set(slot[0], c); return }
        guard var outer = collage([slot[0]]) else { throw EditError.noSuchSlot }
        outer.set(slot[1], c)
        root.set(slot[0], .collage(outer))
    }
    public mutating func setStyle(_ at: [Int], _ s: Style) {
        guard var c = collage(at) else { return }
        c.style = s
        put(at, c)
    }
    private mutating func put(_ at: [Int], _ c: Collage) {
        if at.isEmpty { root = c } else { root.set(at[0], .collage(c)) }
    }

    // MARK: Edits. Whatever leaves the canvas goes to the tray.

    public mutating func setFrame(_ at: [Int], _ frame: String) {
        guard var c = collage(at) else { return }
        let over = c.setFrame(frame)
        put(at, c)
        for x in over { toTray(x) }
        reframe(at)
    }
    /// Crops every photo of a collage again, for its cells of now.
    public mutating func reframe(_ at: [Int]) {
        guard let c = collage(at) else { return }
        let aspect = canvasAspect(at)
        let cells = Frames.find(c.frame).layout(aspect: aspect).cells
        for i in c.slots.indices {
            if case .photo(let p) = c.slots[i], let a = assets[p.asset], !p.placement.whole {
                let shape = CellShape(cells[i], canvasAspect: aspect)
                try? setContent(at + [i], .photo(PlacedPhoto(p.asset, AutoFrame.best(a.info, aspect: a.aspect, in: shape).placement)))
            } else if at.isEmpty, case .collage = c.slots[i] { reframe([i]) }
        }
    }
    /// Width over height of a collage's own canvas.
    public func canvasAspect(_ at: [Int]) -> Double {
        guard let i = at.first else { return size.aspect }
        return Frames.find(root.frame).layout(aspect: size.aspect).cells[i].box.aspect * size.aspect
    }

    mutating func toTray(_ c: Content) {
        switch c {
        case .empty: break
        case .photo(let p): if !tray.contains(p.asset) { tray.append(p.asset) }
        case .collage(let k): for a in k.assets where !tray.contains(a) { tray.append(a) }
        }
    }
    public mutating func clear(_ slot: [Int]) throws {
        guard let c = content(slot) else { throw EditError.noSuchSlot }
        try setContent(slot, .empty)
        toTray(c)
    }
    /// Puts a photo in a slot, cropped for it. The photo that was there goes to the tray.
    public mutating func place(_ asset: String, _ slot: [Int]) throws {
        guard let old = content(slot) else { throw EditError.noSuchSlot }
        guard let a = assets[asset] else { return }
        try setContent(slot, .photo(PlacedPhoto(asset, crop(a, slot))))
        toTray(old)
        tray.removeAll { root.assets.contains($0) }
    }
    private func crop(_ a: Asset, _ slot: [Int]) -> Placement {
        if a.isLogo { return Placement(whole: true) }
        let at = Array(slot.dropLast()), aspect = canvasAspect(at)
        guard let c = collage(at) else { return Placement() }
        let shape = CellShape(Frames.find(c.frame).layout(aspect: aspect).cells[slot.last!], canvasAspect: aspect)
        return AutoFrame.best(a.info, aspect: a.aspect, in: shape).placement
    }
    public mutating func swap(_ a: [Int], _ b: [Int]) throws {
        guard a != b else { return }
        guard let x = content(a), let y = content(b) else { throw EditError.noSuchSlot }
        guard a.first != b.first || (a.count == 2 && b.count == 2) else { throw EditError.tooDeep } // a collage with its own cell
        if case .collage = x, b.count > 1 { throw EditError.tooDeep }
        if case .collage = y, a.count > 1 { throw EditError.tooDeep }
        try setContent(a, y); try setContent(b, x)
        for s in [a, b] {
            if case .photo(let p)? = content(s), let k = assets[p.asset], !p.placement.whole {
                try setContent(s, .photo(PlacedPhoto(p.asset, crop(k, s))))
            } else if case .collage? = content(s) { reframe(s) }
        }
    }
    /// Adds photos: into the empty cells in order, then into the tray.
    public mutating func add(_ new: [Asset]) {
        for a in new { assets[a.id] = a.light }
        var free = photoSlots.filter { content($0) == .empty }
        for a in new {
            if free.isEmpty { toTray(.photo(PlacedPhoto(a.id))) } else { try? place(a.id, free.removeFirst()) }
        }
    }
    /// Takes in the photos a new collage was made with. Those it does not show wait in the tray.
    public mutating func adopt(_ new: [Asset]) {
        learn(new)
        let used = Set(root.assets)
        for a in new where !used.contains(a.id) { toTray(.photo(PlacedPhoto(a.id))) }
    }
    /// Lets go of a photo that waits in the tray.
    public mutating func forget(_ asset: String) {
        guard tray.contains(asset), !root.assets.contains(asset) else { return }
        tray.removeAll { $0 == asset }
        assets[asset] = nil
        if look.source == .reference(asset) { look.source = .photos }
    }
    /// Makes photos known to the project, without placing them.
    public mutating func learn(_ new: [Asset]) { for a in new where assets[a.id] == nil { assets[a.id] = a.light } }

    /// Turns a slot into a collage. A photo in it becomes its first photo.
    public mutating func nest(_ slot: [Int], frame: String) throws {
        guard slot.count == 1 else { throw EditError.tooDeep }
        guard let c = content(slot) else { throw EditError.noSuchSlot }
        if case .collage = c { return }
        try setContent(slot, .collage(Collage(frame: frame, contents: c == .empty ? [] : [c], style: root.style)))
        reframe(slot)
    }
    /// Puts another project's collage in a slot.
    public mutating func insert(_ p: Project, _ slot: [Int]) throws {
        guard slot.count == 1, !p.root.hasCollages else { throw EditError.tooDeep }
        guard let old = content(slot) else { throw EditError.noSuchSlot }
        learn(Array(p.assets.values))
        try setContent(slot, .collage(p.root))
        toTray(old)
        tray.removeAll { root.assets.contains($0) }
        reframe(slot)
    }
    /// Changes how a photo sits in its slot, within what the cell allows.
    public mutating func setPlacement(_ slot: [Int], _ new: Placement) {
        guard case .photo(let p)? = content(slot), let a = assets[p.asset], let last = slot.last else { return }
        let at = Array(slot.dropLast()), aspect = canvasAspect(at)
        guard let c = collage(at) else { return }
        let cell = Frames.find(c.frame).layout(aspect: aspect).cells[last].box.aspect * aspect
        try? setContent(slot, .photo(PlacedPhoto(p.asset, new.clamped(photo: a.aspect, cell: cell))))
    }
    /// The automatic crop for a slot's photo.
    public mutating func autoCrop(_ slot: [Int]) {
        guard case .photo(let p)? = content(slot), let a = assets[p.asset] else { return }
        try? setContent(slot, .photo(PlacedPhoto(p.asset, crop(a, slot))))
    }
    /// The best frame and cells for the photos of a collage that has no collages in it.
    public mutating func arrange(_ at: [Int], choice: Int = 0) {
        guard let c = collage(at), !c.hasCollages else { return }
        let photos = c.assets.compactMap { assets[$0] }
        let all = AutoLayout.choices(photos, aspect: canvasAspect(at), style: c.style)
        guard !all.isEmpty else { return }
        put(at, all[choice % all.count].collage)
    }
    public mutating func setSize(_ s: CanvasSize) { size = s; reframe([]) }
    /// Points a photo at another file with the same picture.
    public mutating func relink(_ asset: String, file: String, width: Int, height: Int) {
        guard var a = assets[asset] else { return }
        a.file = file; a.width = width; a.height = height
        assets[asset] = a
    }
    /// Every file this project needs.
    public var files: Set<String> { Set(assets.values.map(\.file)) }
}
