import CollageKit
import SwiftUI

struct HomeView: View {
    @Environment(ProjectStore.self) private var store
    @State private var path: [Route] = []
    @State private var source: ImportSource?
    @State private var composing = false
    @State private var bank = ImageBank(side: 480)
    @State private var deleting: Project?

    var body: some View {
        @Bindable var store = store
        NavigationStack(path: $path) {
            ScrollView {
                BrandHeader()
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: Theme.gap)], spacing: Theme.gap) {
                    Button { path = [.auto] } label: { Card("Auto collage", "Pick any photos. The app sorts them and makes the collages.", "wand.and.stars", main: true) }
                        .accessibilityIdentifier("auto-collage")
                    Button { path = [.gallery] } label: { Card("Whole gallery", "Make collages from all your photos, day by day.", "photo.stack", Color("BrandSky")) }
                        .accessibilityIdentifier("whole-gallery")
                    Menu { SourceButtons(source: $source) } label: { Card("New collage", "Pick the photos and choose a frame.", "rectangle.3.group", Color("BrandSun")) }
                        .accessibilityIdentifier("new-collage")
                    Button { composing = true } label: { Card("Larger collage", "Put several collages together in one.", "square.grid.2x2", .accentColor) }
                        .accessibilityIdentifier("larger-collage")
                }
                .buttonStyle(.plain)
                if store.unreadable > 0 {
                    Label(count(store.unreadable, "saved collage") + " could not be read. The files are kept.", systemImage: "exclamationmark.triangle").font(.footnote).padding(.top)
                }
                if store.projects.isEmpty {
                    ContentUnavailableView("No collages yet", systemImage: "photo.stack", description: Text("The collages you make are kept here."))
                } else {
                    Text("Your collages").font(.title2.bold()).frame(maxWidth: .infinity, alignment: .leading).padding(.top)
                        .accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: Theme.gap, alignment: .bottom)], spacing: Theme.gap) {
                        ForEach(store.projects) { p in tile(p) }
                    }
                }
            }
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .navigationTitle("Collage") // for the back button; the header shows the name
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { r in
                switch r {
                case .editor(let id): if let p = store.project(id) { EditorView(project: p) }
                case .gallery: GalleryView { path = [] }
                case .auto: AutoView { path = $0.map { [.editor($0)] } ?? [] }
                }
            }
            .photoImporter($source) { make($0) }
            .sheet(isPresented: $composing) { ComposeView { p in store.save(p); path = [.editor(p.id)] } }
            .confirmationDialog("Delete “\(deleting?.name ?? "")”?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
                Button("Delete", role: .destructive) { if let d = deleting { store.delete(d.id) } }
            } message: { Text("The photos in your library are not touched.") }
            .alert("Not saved", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) {} message: { Text(store.problem ?? "") }
        }
        #if DEBUG
        .task {
            // UI tests: photos drawn by the app go through the same import as real ones
            if ProcessInfo.processInfo.environment["UITEST_SAMPLES"] != nil, store.projects.isEmpty {
                make(await ImportJob().run(Samples.incoming(3)))
            }
        }
        #endif
    }

    private func tile(_ p: Project) -> some View {
        Button { path = [.editor(p.id)] } label: {
            VStack(alignment: .leading, spacing: 6) {
                CollagePreview(project: p, bank: bank)
                    .clipShape(.rect(cornerRadius: 8))
                    .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
                Text(p.name).font(.subheadline.weight(.medium)).lineLimit(1)
                Text(p.size.name).font(.caption).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(p.name), \(p.size.name), \(p.root.assets.count) photos")
        .accessibilityAddTraits(.isButton)
        .contextMenu {
            Button("Duplicate", systemImage: "plus.square.on.square") { store.duplicate(p.id) }
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = p }
        }
    }

    private func make(_ photos: [Asset]) {
        let size = CanvasSize.presets[0]
        // more photos than the largest frame holds wait in the tray
        guard let best = AutoLayout.choices(photos, aspect: size.aspect).first else { return }
        var p = Project(name: store.freshName(), size: size, root: best.collage)
        p.adopt(photos)
        store.save(p)
        path = [.editor(p.id)]
    }
}

private struct Card: View {
    let title: String, text: String, icon: String
    var color = Color.primary, main = false
    init(_ title: String, _ text: String, _ icon: String, _ color: Color = .primary, main: Bool = false) { self.title = title; self.text = text; self.icon = icon; self.color = color; self.main = main }
    var body: some View {
        HStack(alignment: .top, spacing: Theme.gap) {
            Image(systemName: icon).font(.title2).frame(width: 32).foregroundStyle(main ? Color(.systemBackground) : color)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).opacity(0.85).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .padding()
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
        .foregroundStyle(main ? AnyShapeStyle(Color(.systemBackground)) : AnyShapeStyle(.primary))
        .background(main ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(.secondarySystemBackground)), in: .rect(cornerRadius: Theme.corner))
        .contentShape(.rect)
    }
}

/// Starts a larger collage from saved ones, or empty.
struct ComposeView: View {
    @Environment(ProjectStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let onDone: (Project) -> Void
    @State private var frame = "larger-2x2"
    @State private var picked: [UUID] = []
    @State private var size = CanvasSize.presets[0]
    @State private var bank = ImageBank(side: 320)

    private var count: Int { Frames.find(frame).count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Layout").font(.headline)
                    ScrollView(.horizontal) {
                        HStack(spacing: Theme.gap) {
                            ForEach(Frames.all.filter { $0.family == .composite }) { f in
                                Button { frame = f.id; picked = Array(picked.prefix(f.count)) } label: { FrameTile(frame: f, aspect: size.aspect, on: f.id == frame) }
                            }
                        }
                    }
                    Text("Collages to put in it").font(.headline)
                    Text("Choose up to \(count). Cells you leave empty can be filled later.").font(.subheadline).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), alignment: .bottom)], spacing: Theme.gap) {
                        ForEach(store.projects.filter { !$0.root.hasCollages }) { p in
                            let n = picked.firstIndex(of: p.id)
                            Button {
                                if let n { picked.remove(at: n) } else if picked.count < count { picked.append(p.id) }
                            } label: {
                                CollagePreview(project: p, bank: bank).overlay(alignment: .topTrailing) {
                                    if let n { Text("\(n + 1)").font(.headline).foregroundStyle(.white).frame(width: 30, height: 30).background(.tint, in: .circle).padding(6) }
                                }
                            }
                            .accessibilityLabel(p.name)
                            .accessibilityAddTraits(n != nil ? .isSelected : [])
                        }
                    }
                }
                .buttonStyle(.plain)
                .padding()
            }
            .navigationTitle("Larger collage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Create") { create() }.accessibilityIdentifier("create-larger") }
            }
        }
    }
    private func create() {
        var p = Project(name: store.freshName("Larger collage"), size: size, root: Collage(frame: frame))
        for i in 0..<count {
            if i < picked.count, let q = store.project(picked[i]) { try? p.insert(q, [i]) } else { try? p.nest([i], frame: "hero-2") }
        }
        dismiss()
        onDone(p)
    }
}

struct FrameTile: View {
    let frame: Frame
    let aspect: Double
    let on: Bool
    var body: some View {
        VStack(spacing: 4) {
            FrameIcon(frame: frame, aspect: aspect)
                .frame(width: 60, height: 64)
                .padding(4)
                .overlay { RoundedRectangle(cornerRadius: 8).stroke(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 3) }
            Text(frame.name).font(.caption2).multilineTextAlignment(.center).lineLimit(2, reservesSpace: true).frame(width: 74)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(frame.name), \(frame.count) cells")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("frame-" + frame.id)
    }
}
