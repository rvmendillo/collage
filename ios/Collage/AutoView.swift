import CollageKit
import Observation
import SwiftUI

@MainActor @Observable final class AutoModel {
    enum Step { case start, review, results }
    var step = Step.start
    private(set) var photos: [Asset] = []
    private(set) var byID: [String: Asset] = [:]
    var sorting = Sorting(groups: [], aside: [])
    var options = SortOptions()
    var size = CanvasSize.presets[0]
    var look = Look(scope: .all)
    private(set) var made: [[Project]] = []
    var chosen: [Int] = []
    private(set) var busy = false
    @ObservationIgnored private var run = 0
    /// The sorting as the app made it, to know whether the user changed it.
    @ObservationIgnored private var untouched = Sorting(groups: [], aside: [])

    func add(_ a: [Asset]) {
        photos += a
        for x in a { byID[x.id] = x }
        step = .review
        guard sorting != untouched else { sort(); return }
        let o = options // keep the user's groups, and sort only the new photos
        work({ Sorter.sort(a, o) }) { self.sorting.append($0) }
    }
    func sort() {
        let p = photos, o = options
        work({ Sorter.sort(p, o) }) { self.sorting = $0; self.untouched = $0 }
    }
    func make() {
        let s = sorting, p = photos, z = size, l = look
        step = .results
        work({ Builder.projects(s, photos: p, size: z, look: l) }) { r in
            self.made = r.filter { !$0.isEmpty }
            self.chosen = Array(repeating: 0, count: self.made.count)
        }
    }
    /// Runs away from the main thread. Only the newest run counts.
    private func work<T: Sendable>(_ f: @escaping @Sendable () -> T, _ done: @escaping (T) -> Void) {
        run += 1
        let mine = run
        busy = true
        Task {
            let r = await Task.detached(priority: .userInitiated) { f() }.value
            guard mine == run else { return }
            busy = false
            done(r)
        }
    }
    /// Adds a choice with a random frame, and shows it.
    func randomize(_ i: Int) {
        let p = made[i][chosen[i]]
        work({ var q = p; q.randomizeAll(seed: .random(in: 0 ... .max)); return q }) { q in
            self.made[i].append(q)
            self.chosen[i] = self.made[i].count - 1
        }
    }
    var picks: [Project] { zip(made, chosen).map { $0[$1] } }
}

struct AutoView: View {
    @Environment(ProjectStore.self) private var store
    /// Called when done, with the collage to open, if any.
    let onDone: (UUID?) -> Void
    @State private var model = AutoModel()
    @State private var source: ImportSource?

    var body: some View {
        Group {
            switch model.step {
            case .start: start
            case .review: ReviewView(model: model, source: $source)
            case .results: ResultsView(model: model) { finish(open: $0) }
            }
        }
        .navigationTitle("Auto collage")
        .navigationBarTitleDisplayMode(.inline)
        .photoImporter($source) { model.add($0) }
        #if DEBUG
        .task {
            if let n = ProcessInfo.processInfo.environment["UITEST_AUTO"].flatMap(Int.init), model.photos.isEmpty { model.add(await ImportJob().run(Samples.incoming(n))) }
        }
        #endif
    }

    private var start: some View {
        ContentUnavailableView {
            Label("Pick any photos", systemImage: "wand.and.stars")
        } description: {
            Text("The app groups the ones that belong together, sets aside the ones that do not, and frames people so that the place still shows. Nothing leaves this device.")
        } actions: {
            Button { source = .photos } label: { Label("From Photos", systemImage: "photo.on.rectangle").frame(minWidth: 180, minHeight: 32) }.buttonStyle(.borderedProminent)
            Button { source = .files } label: { Label("From Files", systemImage: "folder").frame(minWidth: 180, minHeight: 32) }.buttonStyle(.bordered)
        }
    }
    private func finish(open i: Int?) {
        var first: UUID?
        for (n, p) in model.picks.enumerated() {
            var p = p
            p.name = store.freshName(p.root.hasCollages ? "Larger collage" : "Collage")
            store.save(p)
            if n == i { first = p.id }
        }
        onDone(first)
    }
}

/// The groups, the photos set aside, and why. Everything can be changed.
struct ReviewView: View {
    let model: AutoModel
    @Binding var source: ImportSource?
    @State private var settings = false
    @State private var moving: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                Text(summary).font(.subheadline).foregroundStyle(.secondary)
                ForEach(Array(model.sorting.plans.enumerated()), id: \.element.first?.id) { n, plan in
                    VStack(alignment: .leading, spacing: Theme.gap) {
                        Label(plan.count > 1 ? "Larger collage of \(plan.count)" : "Separate collage", systemImage: plan.count > 1 ? "square.grid.2x2" : "rectangle.3.group").font(.headline)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(plan) { g in group(g) }
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: Theme.corner))
                }
                if !model.sorting.aside.isEmpty { aside }
            }
            .padding()
        }
        .overlay { if model.busy { ProgressView("Sorting").padding(24).background(.regularMaterial, in: .rect(cornerRadius: Theme.corner)) } }
        .safeAreaInset(edge: .bottom) {
            Button { model.make() } label: { Text("Make \(count(model.sorting.plans.count, "collage"))").frame(maxWidth: .infinity, minHeight: 36) }
                .buttonStyle(.borderedProminent)
                .disabled(model.sorting.groups.isEmpty || model.busy)
                .accessibilityIdentifier("make")
                .padding()
                .background(.bar)
        }
        .toolbar {
            Menu("Add photos", systemImage: "plus") { SourceButtons(source: $source) }
            Button("Sorting", systemImage: "slider.horizontal.3") { settings = true }.accessibilityIdentifier("sorting")
        }
        .sheet(isPresented: $settings) { SortSettings(options: model.options) { model.options = $0; model.sort() } }
        .confirmationDialog(model.byID[moving ?? ""]?.name ?? "Photo", isPresented: Binding(get: { moving != nil }, set: { if !$0 { moving = nil } }), titleVisibility: .visible) {
            if let id = moving {
                ForEach(model.sorting.groups.filter { !$0.photos.contains(id) }) { g in Button("Move to \(title(g))") { model.sorting.move(id, to: g.id) } }
                Button("New group") { model.sorting.move(id, to: nil) }
                if !model.sorting.aside.contains(where: { $0.photo == id }) { Button("Set aside") { model.sorting.setAside(id) } }
            }
        }
    }
    private var summary: String {
        let s = model.sorting
        return "\(s.photos.count) photos: \(s.photos.count - s.aside.count) in collages, \(s.aside.count) set aside. Drag a photo to another group, or tap it to move it."
    }
    private func title(_ g: SortGroup) -> String { "Group \((model.sorting.groups.firstIndex { $0.id == g.id } ?? 0) + 1)" }

    private func group(_ g: SortGroup) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(title(g)), \(count(g.photos.count, "photo"))").font(.subheadline.weight(.medium))
                Spacer()
                Menu {
                    let others = model.sorting.groups.filter { $0.id != g.id }
                    if g.larger != nil { Button("Make it a separate collage", systemImage: "rectangle.portrait.and.arrow.right") { model.sorting.separate(g.id) } }
                    if g.photos.count > 1 { Button("Split in two", systemImage: "square.split.2x1") { model.sorting.split(g.id) } }
                    if !others.isEmpty {
                        Menu("Merge into") { ForEach(others) { o in Button(title(o)) { model.sorting.merge(g.id, into: o.id) } } }
                        Menu("Same larger collage as") { ForEach(others.filter { $0.larger == nil || $0.larger != g.larger }) { o in Button(title(o)) { model.sorting.join(g.id, with: o.id) } } }
                    }
                } label: { Image(systemName: "ellipsis.circle").font(.title3).frame(width: Theme.tap, height: Theme.tap) }
                    .accessibilityLabel("Change \(title(g))")
            }
            ScrollView(.horizontal) { HStack { ForEach(g.photos, id: \.self) { photo($0) } } }
        }
        .contentShape(.rect)
        .dropDestination(for: String.self) { ids, _ in
            for i in ids { model.sorting.move(i, to: g.id) }
            return true
        }
    }
    /// Tap for the choices, or hold and drag to another group.
    @ViewBuilder private func photo(_ id: String) -> some View {
        if let a = model.byID[id] {
            Thumb(asset: a)
                .onTapGesture { moving = id }
                .draggable(id)
                .accessibilityElement()
                .accessibilityLabel(a.name)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { moving = id }
        }
    }
    private var aside: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            Label("Set aside", systemImage: "tray").font(.headline).accessibilityAddTraits(.isHeader)
            Text("These are not used. Tap one to bring it back.").font(.caption).foregroundStyle(.secondary)
            ForEach(model.sorting.aside) { s in
                HStack {
                    photo(s.photo)
                    VStack(alignment: .leading) {
                        Text(model.byID[s.photo]?.name ?? "").font(.subheadline)
                        Text(s.reason.title).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let k = s.kept, let a = model.byID[k] { Text("Kept").font(.caption); Thumb(asset: a, side: 44) }
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay { RoundedRectangle(cornerRadius: Theme.corner).stroke(.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [6])) }
        .contentShape(.rect)
        .dropDestination(for: String.self) { ids, _ in
            for i in ids { model.sorting.setAside(i) }
            return true
        }
    }
}

struct SortSettings: View {
    @Environment(\.dismiss) private var dismiss
    let old: SortOptions
    let use: (SortOptions) -> Void
    @State private var options: SortOptions
    init(options: SortOptions, use: @escaping (SortOptions) -> Void) { old = options; self.use = use; _options = State(initialValue: options) }

    var body: some View {
        NavigationStack {
            Form {
                Section("How alike photos in a collage are") {
                    Slider(value: $options.strictness, in: 0...1) { Text("How alike") } minimumValueLabel: { Text("Mixed") } maximumValueLabel: { Text("Alike") }
                    Stepper("Up to \(options.perCollage) photos in a collage", value: $options.perCollage, in: 2...Frames.maxCount)
                }
                Section("Set aside") {
                    ForEach(Reason.allCases, id: \.self) { r in
                        Toggle(r.filter, isOn: Binding(get: { options.filters.contains(r) }, set: { if $0 { options.filters.insert(r) } else { options.filters.remove(r) } }))
                    }
                }
                Section { } footer: { Text("Sorting again replaces the changes you made to the groups.") }
            }
            .navigationTitle("Sorting")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Sort again") { use(options); dismiss() }.disabled(options == old) }
            }
        }
    }
}

struct ResultsView: View {
    @Bindable var model: AutoModel
    let onDone: (Int?) -> Void
    @State private var bank = ImageBank(side: 900)
    @State private var strength: Double?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                DisclosureGroup("Size: \(model.size.name)") { SizeList(size: model.size) { model.size = $0; model.make() } }
                DisclosureGroup("Color scheme: \(model.look.scope.title)") {
                    LookEditor(look: shown, assets: model.byID, change: { model.look = $0; model.make() }, live: { strength = $0.strength },
                               settle: { if let s = strength { strength = nil; model.look.strength = s; model.make() } })
                        .padding(.top, 8)
                }
                ForEach(model.made.indices, id: \.self) { i in result(i) }
            }
            .padding()
        }
        .overlay { if model.busy { ProgressView("Making collages").padding(24).background(.regularMaterial, in: .rect(cornerRadius: Theme.corner)) } }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("Groups", systemImage: "rectangle.3.group") { model.step = .review } }
            ToolbarItem(placement: .confirmationAction) { Button("Save all") { onDone(nil) }.disabled(model.busy || model.made.isEmpty).accessibilityIdentifier("save-all") }
        }
    }
    private var shown: Look { var l = model.look; if let strength { l.strength = strength }; return l }

    private func result(_ i: Int) -> some View {
        let choices = model.made[i], n = model.chosen[i]
        return VStack(spacing: 8) {
            CollagePreview(project: choices[n], bank: bank)
                .frame(maxHeight: 520)
                .shadow(color: .black.opacity(0.2), radius: 6)
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 30).onEnded { v in
                    if abs(v.translation.width) > abs(v.translation.height) { step(i, v.translation.width < 0 ? 1 : -1) }
                })
                .accessibilityElement()
                .accessibilityLabel("Collage \(i + 1), choice \(n + 1) of \(choices.count)")
                .accessibilityIdentifier("result-\(i)")
            HStack {
                Button("Previous choice", systemImage: "chevron.left") { step(i, -1) }.disabled(choices.count < 2)
                Text("\(n + 1) of \(choices.count)").font(.subheadline).monospacedDigit().accessibilityLabel("Choice \(n + 1) of \(choices.count)")
                Button("Next choice", systemImage: "chevron.right") { step(i, 1) }.disabled(choices.count < 2).accessibilityIdentifier("next-\(i)")
                Button("Random frame", systemImage: "dice") { model.randomize(i) }.disabled(model.busy || choices[n].root.slots.count < 2).accessibilityIdentifier("random-\(i)")
                Spacer()
                Button("Save all and edit") { onDone(i) }.buttonStyle(.bordered).labelStyle(.titleOnly)
            }
            .labelStyle(.iconOnly)
            .frame(minHeight: Theme.tap)
            if !choices[n].tray.isEmpty { Text(count(choices[n].tray.count, "photo") + " did not fit. Find them under the collage in the editor.").font(.caption).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity)
    }
    private func step(_ i: Int, _ d: Int) { let c = model.made[i].count; model.chosen[i] = (model.chosen[i] + d + c) % c }
}
