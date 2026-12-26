import CollageKit
import SwiftUI

struct PhotoPanel: View {
    @Environment(ProjectStore.self) private var store
    let model: EditorModel
    @State private var source: ImportSource?
    @State private var replacing: [Int]?
    @State private var inserting = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            if model.swapping {
                Label("Tap the photo to swap with", systemImage: "arrow.left.arrow.right").font(.headline)
                Button("Cancel") { model.swapping = false }.buttonStyle(.bordered)
            } else if let s = model.selection {
                actions(s)
            } else {
                Text("Tap a photo to change it. Drag one photo onto another to swap them.").font(.subheadline).foregroundStyle(.secondary)
                Menu { SourceButtons(source: $source) } label: { Label("Add photos", systemImage: "plus").frame(minHeight: 32) }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("add-photos")
            }
            if !model.project.tray.isEmpty {
                Text("Not in the collage").font(.headline)
                Text(model.selection == nil ? "Tap a photo to put it in the first empty cell." : "Tap a photo to put it in the selected cell.").font(.caption).foregroundStyle(.secondary)
                ScrollView(.horizontal) {
                    HStack { ForEach(model.project.tray.compactMap { model.project.assets[$0] }) { a in
                        Button { place(a) } label: { Thumb(asset: a) }.buttonStyle(.plain).accessibilityLabel(a.name)
                            .contextMenu { Button("Remove from this collage", systemImage: "trash", role: .destructive) { model.change { $0.forget(a.id) } } }
                    } }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .photoImporter($source, limit: model.selection == nil ? nil : 1) { photos in
            let slot = replacing
            replacing = nil
            model.change { p in
                if let slot, let first = photos.first { p.learn(photos); try p.place(first.id, slot) } else { p.add(photos) }
            }
        }
        .onChange(of: source) { old, now in if old == nil, now != nil { replacing = model.selection } }
        .sheet(isPresented: $inserting) {
            NavigationStack {
                List(store.projects.filter { !$0.root.hasCollages && $0.id != model.project.id }) { p in
                    Button(p.name) { if let s = model.selection { model.change { try $0.insert(p, s) } }; inserting = false }
                }
                .overlay { if !store.projects.contains(where: { !$0.root.hasCollages && $0.id != model.project.id }) { ContentUnavailableView("No other collage", systemImage: "photo.stack") } }
                .navigationTitle("Saved collages")
                .toolbar { Button("Cancel") { inserting = false } }
            }
        }
    }

    private func place(_ a: Asset) {
        if let s = model.selection ?? model.project.photoSlots.first(where: { model.project.content($0) == .empty }) { model.change { try $0.place(a.id, s) } }
        else { model.message = "Every cell is taken. Select the cell to put this photo in." }
    }

    @ViewBuilder private func actions(_ s: [Int]) -> some View {
        let a = model.asset(s)
        Text(a?.name ?? "Empty cell").font(.headline).lineLimit(1)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 130))], spacing: 8) {
            Menu { SourceButtons(source: $source) } label: { ActionLabel(a == nil ? "Add photo" : "Replace", "photo.badge.plus") }.accessibilityIdentifier("replace")
            if a != nil {
                Button { model.swapping = true } label: { ActionLabel("Swap", "arrow.left.arrow.right") }.accessibilityIdentifier("swap")
                Button { model.change { $0.autoCrop(s) } } label: { ActionLabel("Auto crop", "crop") }
                if let p = model.placement(s) {
                    Button { model.change { $0.setPlacement(s, Placement(whole: !p.whole)) } } label: { ActionLabel(p.whole ? "Fill the cell" : "Show whole", "arrow.up.left.and.arrow.down.right") }
                }
                Button { model.change { try $0.clear(s) } } label: { ActionLabel("Take out", "tray.and.arrow.down") }.accessibilityIdentifier("take-out")
            }
            if s.count == 1 {
                Button { model.change { try $0.nest(s, frame: "hero-2") } } label: { ActionLabel("Make a collage here", "square.grid.2x2") }
                Button { inserting = true } label: { ActionLabel("Insert saved collage", "photo.stack") }
            }
        }
        .buttonStyle(.plain)
    }
}

private struct ActionLabel: View {
    let title: String, icon: String
    init(_ title: String, _ icon: String) { self.title = title; self.icon = icon }
    var body: some View {
        Label(title, systemImage: icon).font(.subheadline)
            .frame(maxWidth: .infinity, minHeight: Theme.tap)
            .padding(.horizontal, 8)
            .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 10))
            .contentShape(.rect)
    }
}

struct FramePanel: View {
    let model: EditorModel
    @State private var family: Family?
    @State private var turn = 0

    private var photos: Int { model.collage.slots.filter { $0 != .empty }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            ViewThatFits(in: .horizontal) { // two rows in a narrow panel or with large text
                HStack { buttons; Spacer(); kinds }
                VStack(alignment: .leading) { HStack { buttons }; kinds }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 74))], spacing: 10) {
                ForEach(frames) { f in
                    Button { let at = model.at; model.change { $0.setFrame(at, f.id) } } label: { FrameTile(frame: f, aspect: model.project.canvasAspect(model.at), on: f.id == model.collage.frame) }
                        .buttonStyle(.plain)
                }
            }
        }
    }
    @ViewBuilder private var buttons: some View {
        Button("Best fit", systemImage: "wand.and.stars") { let at = model.at, n = turn; model.change { $0.arrange(at, choice: n) }; turn += 1 }
            .buttonStyle(.borderedProminent)
            .disabled(photos == 0 || model.collage.hasCollages)
            .accessibilityHint("Chooses a frame and cells that keep people and places visible. Press again for another choice.")
            .accessibilityIdentifier("best-fit")
        Button("Random", systemImage: "dice") { let at = model.at; model.change { $0.randomize(at, seed: .random(in: 0 ... .max)) } }
            .buttonStyle(.bordered)
            .disabled(model.collage.slots.count < 2)
            .accessibilityHint("Makes a new frame that is not in the list. Press again for another one.")
            .accessibilityIdentifier("random-frame")
    }
    private var kinds: some View {
        Picker("Kind", selection: $family) {
            Text("All frames").tag(Family?.none)
            ForEach(Family.allCases, id: \.self) { Text($0.title).tag(Family?.some($0)) }
        }
    }
    /// Frames for this many photos first, then the nearest counts.
    private var frames: [Frame] {
        let n = max(1, photos), now = Frames.find(model.collage.frame)
        return (now.isRandom ? [now] : []) + Frames.all.filter { family == nil ? $0.family != .composite || model.collage.hasCollages : $0.family == family }.enumerated()
            .sorted { (abs($0.element.count - n), $0.offset) < (abs($1.element.count - n), $1.offset) }.map(\.element)
    }
}

struct BorderPanel: View {
    let model: EditorModel

    private func bind(_ k: WritableKeyPath<Style, Double>) -> Binding<Double> {
        Binding(get: { model.collage.style[keyPath: k] }, set: { v in let at = model.at; var s = model.collage.style; s[keyPath: k] = v; model.live { $0.setStyle(at, s) } })
    }
    private func color(_ k: WritableKeyPath<Style, RGBA>) -> Binding<Color> {
        Binding(get: { Color(model.collage.style[keyPath: k]) }, set: { v in let at = model.at; var s = model.collage.style; s[keyPath: k] = RGBA(v); model.live { $0.setStyle(at, s) } })
    }
    private func row(_ title: String, _ k: WritableKeyPath<Style, Double>, _ top: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.subheadline)
            Slider(value: bind(k), in: 0...top) { Text(title) } onEditingChanged: { if !$0 { model.settle() } }
                .accessibilityIdentifier("slider-" + title)
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            row("Between photos", \.border, 0.06)
            row("Around the edge", \.outer, 0.1)
            row("Round corners", \.radius, 0.1)
            ColorPicker("Border color", selection: color(\.color), supportsOpacity: false).frame(minHeight: Theme.tap)
            ColorPicker("Background", selection: color(\.background), supportsOpacity: false).frame(minHeight: Theme.tap)
            Button("Back to white inline borders") { let at = model.at; model.change { $0.setStyle(at, Style()) } }.buttonStyle(.bordered)
            if model.at.isEmpty, model.project.root.hasCollages {
                Button("Use for every collage inside") {
                    let s = model.project.root.style
                    model.change { p in for i in p.root.slots.indices { p.setStyle([i], s) } }
                }.buttonStyle(.bordered)
            }
        }
    }
}

struct LookPanel: View {
    let model: EditorModel
    var body: some View {
        LookEditor(look: model.project.look, reference: model.asset(model.selection), assets: model.project.assets,
                   change: { l in model.change { $0.look = l } }, live: { l in model.live { $0.look = l } }, settle: { model.settle() })
    }
}

/// The color scheme controls, also used by the automatic mode.
struct LookEditor: View {
    let look: Look
    var reference: Asset?
    let assets: [String: Asset]
    let change: (Look) -> Void
    let live: (Look) -> Void
    let settle: () -> Void

    private func with(_ f: (inout Look) -> Void) -> Look { var l = look; f(&l); return l }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            Text("Same color scheme").font(.headline)
            Picker("Same color scheme", selection: Binding(get: { look.scope }, set: { v in change(with { $0.scope = v }) })) {
                ForEach(Look.Scope.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("look-scope")
            Text(note).font(.caption).foregroundStyle(.secondary)
            if look.scope != .off {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96))], spacing: 8) {
                    chip("From photos", on: look.source == .photos) { change(with { $0.source = .photos }) }
                    if let r = reference { chip("Like selected", on: look.source == .reference(r.id)) { change(with { $0.source = .reference(r.id) }) } }
                    ForEach(Preset.allCases, id: \.self) { p in chip(p.title, on: look.source == .preset(p)) { change(with { $0.source = .preset(p) }) } }
                }
                if case .reference(let id) = look.source, let a = assets[id] { HStack { Thumb(asset: a, side: 44); Text("Colors follow \(a.name)").font(.subheadline) } }
                if case .shared = look.source { Text("Shares its colors with the collages made together with it.").font(.subheadline) }
                Text("Strength").font(.subheadline)
                Slider(value: Binding(get: { look.strength }, set: { v in live(with { $0.strength = v }) }), in: 0...1) { Text("Strength") } onEditingChanged: { if !$0 { settle() } }
            }
        }
    }
    private var note: String {
        switch look.scope {
        case .off: "Photos keep their own colors."
        case .each: "The photos of each collage are matched to each other."
        case .all: "All photos, in every collage, are matched to one look. Borders keep their color."
        }
    }
    private func chip(_ t: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(t).font(.subheadline).lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: Theme.tap)
                .foregroundStyle(on ? AnyShapeStyle(Color(.systemBackground)) : AnyShapeStyle(.primary))
                .background(on ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(.tertiarySystemFill)), in: .rect(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct SizePanel: View {
    let model: EditorModel
    @State private var width = 1080
    @State private var height = 1350
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SizeList(size: model.project.size) { s in model.change { $0.setSize(s) } }
            Text("Custom, in pixels").font(.headline).padding(.top, 8)
            HStack {
                TextField("Width", value: $width, format: .number.grouping(.never)).accessibilityLabel("Width")
                Text("×")
                TextField("Height", value: $height, format: .number.grouping(.never)).accessibilityLabel("Height")
                Button("Use") {
                    let s = CanvasSize.custom(width, height)
                    width = s.width; height = s.height
                    model.change { $0.setSize(s) }
                }.buttonStyle(.bordered)
            }
            .textFieldStyle(.roundedBorder)
            .keyboardType(.numberPad)
            Text("From \(CanvasSize.limits.lowerBound.formatted(.number.grouping(.never))) to \(CanvasSize.limits.upperBound.formatted(.number.grouping(.never))). Changing the size crops the photos again.").font(.caption).foregroundStyle(.secondary)
        }
        .onAppear { width = model.project.size.width; height = model.project.size.height }
    }
}

struct SizeList: View {
    let size: CanvasSize
    let pick: (CanvasSize) -> Void
    var body: some View {
        ForEach(CanvasSize.presets) { s in
            Button { pick(s) } label: {
                HStack {
                    RoundedRectangle(cornerRadius: 2).stroke(lineWidth: 1.5).aspectRatio(s.aspect, contentMode: .fit).frame(width: 28, height: 28)
                    Text(s.name)
                    Spacer()
                    Text(verbatim: "\(s.width) × \(s.height)").font(.caption).foregroundStyle(.secondary)
                    Image(systemName: "checkmark").opacity(s == size ? 1 : 0)
                }
                .frame(minHeight: Theme.tap)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(s == size ? .isSelected : [])
        }
    }
}
