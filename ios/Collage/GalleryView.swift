import CollageKit
import Observation
import SwiftUI

@MainActor @Observable final class GalleryModel {
    enum Step { case start, scanning, results }
    enum Range: String, CaseIterable { case all = "All photos", year = "Last 12 months", month = "Last 30 days"
        var since: Date? {
            switch self {
            case .all: nil
            case .year: Calendar.current.date(byAdding: .year, value: -1, to: Date())
            case .month: Calendar.current.date(byAdding: .day, value: -30, to: Date())
            }
        }
    }
    var step = Step.start
    var range = Range.all
    var size = CanvasSize.presets[0]
    var look = Look(scope: .each)
    var options = SortOptions()
    private(set) var denied = false
    private(set) var limited = false
    private(set) var done = 0
    private(set) var total = 0
    private(set) var unread = 0
    private(set) var sorting = false
    private(set) var events: [GalleryEvent] = []
    private(set) var made: [Int: [[Project]]] = [:]
    var chosen: [String: Int] = [:]
    /// The collages the user does not want to keep.
    var skipped: Set<String> = []
    @ObservationIgnored private var byID: [String: Asset] = [:]
    @ObservationIgnored private var scanned: [Asset] = []
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var making: Set<Int> = []
    /// Goes up when the collages must be made again.
    private(set) var version = 0

    static func key(_ event: Int, _ plan: Int) -> String { "\(event)-\(plan)" }
    var plans: [(event: Int, plan: Int)] { events.flatMap { e in e.sorting.plans.indices.map { (e.id, $0) } } }
    var kept: Int { plans.filter { !skipped.contains(Self.key($0.event, $0.plan)) }.count }
    var aside: Int { events.reduce(0) { $0 + $1.sorting.aside.count } }
    /// Why photos were set aside, and how many for each reason.
    var reasons: [(reason: Reason, count: Int)] {
        let all = Dictionary(grouping: events.flatMap(\.sorting.aside), by: \.reason)
        return Reason.allCases.compactMap { r in all[r].map { (r, $0.count) } }
    }

    func start() {
        task?.cancel()
        task = Task {
            let s = await Library.authorize()
            denied = s != .authorized && s != .limited
            limited = s == .limited
            guard !denied, !Task.isCancelled else { return }
            step = .scanning
            await scan()
            guard step == .scanning else { return }
            await sort()
        }
    }
    /// Ends the scan and goes on with the photos looked at so far.
    func enough() { stopped = true }
    @ObservationIgnored private var stopped = false
    func cancel() { task?.cancel(); stopped = true; UIApplication.shared.isIdleTimerDisabled = false }

    private func scan() async {
        done = 0; unread = 0; total = 0; scanned = []; stopped = false
        let since = range.since
        let items = await Task.detached { Library.list(since: since) }.value
        total = items.count
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false }
        await withTaskGroup(of: Asset?.self) { group in
            var next = 0, running = 0
            while true {
                while running < 3, next < items.count, !stopped, !Task.isCancelled {
                    let i = items[next]
                    next += 1; running += 1
                    group.addTask(priority: .utility) { Library.measure(i) }
                }
                guard let r = await group.next() else { break }
                running -= 1; done += 1
                if let r { scanned.append(r) } else { unread += 1 }
            }
        }
        byID = Dictionary(scanned.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }
    func sort() async {
        sorting = true
        let p = scanned, o = options
        let e = await Task.detached(priority: .userInitiated) { Gallery.sort(p, o) }.value
        events = e.filter { !$0.mixed }.reversed() + e.filter(\.mixed) // newest first
        chosen = [:]; skipped = []
        clear()
        sorting = false
        step = .results
    }
    /// Forgets the collages made so far: they are made again for the new size or colors.
    func clear() {
        version += 1
        made = [:]; making = []
        // one look for the whole gallery
        if look.scope == .all, look.source == .photos {
            tone = .average(events.flatMap(\.sorting.groups).flatMap(\.photos).compactMap { byID[$0]?.info.tone })
        } else { tone = nil }
    }
    @ObservationIgnored private var tone: ToneStats?

    func make(_ id: Int) async {
        guard made[id] == nil, !making.contains(id), let e = events.first(where: { $0.id == id }) else { return }
        making.insert(id)
        let mine = version, z = size
        var l = look
        if let tone { l.source = .shared(tone) }
        let s = e.sorting, look = l, photos = s.photos.compactMap { byID[$0] }
        let r = await Task.detached(priority: .userInitiated) { Builder.projects(s, photos: photos, size: z, look: look, choices: 4) }.value
        guard mine == version else { return }
        making.remove(id)
        made[id] = r
    }
    func project(_ event: Int, _ plan: Int) -> Project? {
        guard let c = made[event]?[plan], !c.isEmpty else { return nil }
        return c[(chosen[Self.key(event, plan)] ?? 0) % c.count]
    }
    /// Adds a choice with a random frame, and shows it.
    func randomize(_ event: Int, _ plan: Int) async {
        guard let p = project(event, plan) else { return }
        let mine = version
        let q = await Task.detached(priority: .userInitiated) { var q = p; q.randomizeAll(seed: .random(in: 0 ... .max)); return q }.value
        guard mine == version, saving == 0, made[event] != nil else { return }
        made[event]![plan].append(q)
        chosen[Self.key(event, plan)] = made[event]![plan].count - 1
    }
    private(set) var saving = 0
    func save(to store: ProjectStore) async {
        saving = 1
        defer { saving = 0 }
        for e in events.reversed() { // the newest ends on top
            let want = e.sorting.plans.indices.filter { !skipped.contains(Self.key(e.id, $0)) }
            guard !want.isEmpty else { continue }
            while made[e.id] == nil {
                await make(e.id)
                if made[e.id] == nil { try? await Task.sleep(for: .milliseconds(50)) } // being made for the screen
            }
            for (n, i) in want.enumerated() {
                guard var p = project(e.id, i) else { continue }
                p.name = title(e) + (want.count > 1 ? " \(n + 1)" : "")
                store.save(p)
                saving += 1
            }
            await Task.yield()
        }
    }
    func title(_ e: GalleryEvent) -> String {
        guard !e.mixed, let a = e.from, let b = e.to else { return "Similar photos" }
        let day = Date.FormatStyle(date: .abbreviated, time: .omitted), x = a.formatted(day), y = b.formatted(day)
        return x == y ? x : "\(x) to \(y)"
    }
}

/// Collages of the whole photo library.
struct GalleryView: View {
    @Environment(ProjectStore.self) private var store
    let onDone: () -> Void
    @State private var model = GalleryModel()
    @State private var settings = false
    @State private var bank = ImageBank(side: 700)

    var body: some View {
        Group {
            switch model.step {
            case .start: start
            case .scanning: scanning
            case .results: results
            }
        }
        .navigationTitle("Whole gallery")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(model.saving > 0)
        .sheet(isPresented: $settings) { SortSettings(options: model.options) { o in model.options = o; if model.step == .results { Task { await model.sort() } } } }
        .onDisappear { model.cancel() }
    }

    private var start: some View {
        Form {
            Section {
                Label("The app looks through your photos, groups each day or trip, sets aside what does not match, and makes the collages.", systemImage: "wand.and.stars")
                Label("Everything happens on this device. Your library is only read, never changed.", systemImage: "lock")
            }
            Section {
                Picker("Photos", selection: $model.range) { ForEach(GalleryModel.Range.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                Button("Sorting", systemImage: "slider.horizontal.3") { settings = true }
            } footer: { Text("The first scan of a large gallery can take a while. You can stop at any time and use what was found. The next scan is quicker.") }
            if model.denied {
                Section {
                    Label("The app may not see your photos.", systemImage: "exclamationmark.triangle").accessibilityIdentifier("scan-denied")
                    Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!)
                }
            }
            Section { Button { model.start() } label: { Text("Start").frame(maxWidth: .infinity, minHeight: 32) }.accessibilityIdentifier("scan-start") }
        }
    }
    private var scanning: some View {
        VStack(spacing: 20) {
            ProgressView(value: Double(model.done), total: Double(max(1, model.total))).frame(maxWidth: 320)
            Text(model.sorting ? "Sorting" : "Looked at \(model.done) of \(model.total) photos").monospacedDigit()
            if !model.sorting {
                Text("Keep the app open. Photos that are only in iCloud take longer.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Use what was found so far") { model.enough() }.buttonStyle(.bordered).disabled(model.done < 2)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private var results: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                Text(summary).font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("gallery-summary")
                if model.aside > 0 {
                    DisclosureGroup("Set aside: \(model.aside)") {
                        ForEach(model.reasons, id: \.reason) { r in LabeledContent(r.reason.title, value: "\(r.count)").padding(.vertical, 2) }
                        Text("Tap Sorting to use photos like these.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if model.limited { Label("You allowed only some photos. Change this in Settings to use the whole gallery.", systemImage: "info.circle").font(.footnote) }
                DisclosureGroup("Size: \(model.size.name)") { SizeList(size: model.size) { model.size = $0; model.clear() } }
                DisclosureGroup("Color scheme: \(model.look.scope.title)") {
                    LookEditor(look: model.look, assets: [:], change: { model.look = $0; model.clear() }, live: { model.look.strength = $0.strength }, settle: { model.clear() }).padding(.top, 8)
                }
                if model.plans.isEmpty { ContentUnavailableView("No matching photos", systemImage: "photo.stack", description: Text("Try Sorting with a lower “How alike”.")) }
                ForEach(model.events.filter { !$0.sorting.groups.isEmpty }) { e in event(e) }
            }
            .padding()
        }
        .overlay {
            if model.sorting || model.saving > 0 {
                ProgressView(model.sorting ? "Sorting" : "Saving collage \(model.saving)").padding(24).background(.regularMaterial, in: .rect(cornerRadius: Theme.corner))
            }
        }
        .disabled(model.saving > 0)
        .safeAreaInset(edge: .bottom) {
            Button { Task { await model.save(to: store); onDone() } } label: { Text("Save \(count(model.kept, "collage"))").frame(maxWidth: .infinity, minHeight: 36) }
                .buttonStyle(.borderedProminent)
                .disabled(model.kept == 0 || model.saving > 0 || model.sorting)
                .accessibilityIdentifier("gallery-save")
                .padding()
                .background(.bar)
        }
        .toolbar { Button("Sorting", systemImage: "slider.horizontal.3") { settings = true } }
    }
    private var summary: String {
        "\(count(model.done, "photo")) looked at, \(count(model.plans.count, "collage")), \(count(model.aside, "photo")) set aside." + (model.unread > 0 ? " \(model.unread) could not be read." : "")
    }
    private func event(_ e: GalleryEvent) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(model.title(e)).font(.headline).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: Theme.gap, alignment: .top)], spacing: Theme.gap) {
                ForEach(e.sorting.plans.indices, id: \.self) { i in tile(e.id, i) }
            }
        }
        // made when it comes on screen, and again when the size or the colors change
        .task(id: model.version) { await model.make(e.id) }
    }
    @ViewBuilder private func tile(_ e: Int, _ i: Int) -> some View {
        let key = GalleryModel.key(e, i), on = !model.skipped.contains(key)
        VStack(spacing: 4) {
            if let p = model.project(e, i) {
                CollagePreview(project: p, bank: bank).opacity(on ? 1 : 0.35)
                    .accessibilityElement()
                    .accessibilityLabel("Collage of \(p.root.assets.count) photos")
            } else {
                Rectangle().fill(Color(.secondarySystemFill)).aspectRatio(model.size.aspect, contentMode: .fit).overlay { ProgressView() }
            }
            HStack(spacing: 0) {
                Button { if on { model.skipped.insert(key) } else { model.skipped.remove(key) } } label: {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).frame(width: Theme.tap, height: Theme.tap).contentShape(.rect)
                }
                .accessibilityLabel(on ? "Kept" : "Not kept")
                Spacer(minLength: 0)
                Button { model.chosen[key, default: 0] += 1 } label: {
                    Image(systemName: "arrow.triangle.2.circlepath").frame(width: Theme.tap, height: Theme.tap).contentShape(.rect)
                }
                .accessibilityLabel("Another frame")
                Button { Task { await model.randomize(e, i) } } label: {
                    Image(systemName: "dice").frame(width: Theme.tap, height: Theme.tap).contentShape(.rect)
                }
                .disabled((model.project(e, i)?.root.slots.count ?? 0) < 2)
                .accessibilityLabel("Random frame")
                .accessibilityIdentifier("random-\(key)")
            }
            .buttonStyle(.borderless)
        }
    }
}
