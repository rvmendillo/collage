import CollageKit
import SwiftUI

struct EditorView: View {
    @Environment(ProjectStore.self) private var store
    let project: Project
    @State private var model: EditorModel?

    var body: some View {
        Group { if let model { Editor(model: model) } else { ProgressView(project.assets.values.contains(where: \.isLinked) ? "Getting the photos" : "") } }
            .task {
                guard model == nil else { return }
                var p = project
                var left = 0
                if p.assets.values.contains(where: \.isLinked) {
                    // photos of the gallery are copied into the app when a collage is first opened
                    let old = p
                    (p, left) = await Task.detached(priority: .userInitiated) { Library.adopt(old) }.value
                    guard store.project(old.id) != nil else { return } // deleted meanwhile
                    if p != old { store.save(p) }
                }
                let m = EditorModel(p) { store.save($0) }
                if left > 0 { m.message = count(left, "photo") + " could not be copied from your library now. You still see what is in your library." }
                model = m
            }
    }
}

private enum Panel: String, CaseIterable, Identifiable {
    case photo, frame, border, look, size
    var id: String { rawValue }
    var title: String {
        switch self {
        case .photo: "Photos"
        case .frame: "Frame"
        case .border: "Border"
        case .look: "Color"
        case .size: "Size"
        }
    }
    var icon: String {
        switch self {
        case .photo: "photo"
        case .frame: "rectangle.3.group"
        case .border: "square.dashed"
        case .look: "camera.filters"
        case .size: "aspectratio"
        }
    }
}

private struct Editor: View {
    @Bindable var model: EditorModel
    @State private var bank = ImageBank(side: 1400)
    @State private var panel = Panel.photo
    @State private var exporting = false
    @State private var renaming = false
    @State private var name = ""

    var body: some View {
        GeometryReader { g in
            let wide = g.size.width > g.size.height
            let layout = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                CanvasView(model: model, bank: bank)
                    .shadow(color: .black.opacity(0.2), radius: 6)
                    .padding(Theme.gap)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                VStack(spacing: 0) {
                    if model.project.root.hasCollages { target }
                    ScrollView { content.padding(.horizontal).padding(.vertical, 8) }
                    tabs
                }
                .frame(width: wide ? min(400, g.size.width * 0.46) : nil, height: wide ? nil : min(330, g.size.height * 0.45))
                .background(Color(.secondarySystemBackground))
            }
        }
        .navigationTitle(model.project.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Undo", systemImage: "arrow.uturn.backward") { model.undo() }.disabled(model.undos.isEmpty).accessibilityIdentifier("undo")
                Button("Redo", systemImage: "arrow.uturn.forward") { model.redo() }.disabled(model.redos.isEmpty).accessibilityIdentifier("redo")
                Menu("More", systemImage: "ellipsis") {
                    Button("Rename", systemImage: "pencil") { name = model.project.name; renaming = true }
                }
                Button("Export", systemImage: "square.and.arrow.up") { model.settle(); exporting = true }.accessibilityIdentifier("export")
            }
        }
        .sheet(isPresented: $exporting) { ExportView(project: model.project) }
        .alert("Rename", isPresented: $renaming) {
            TextField("Name", text: $name)
            Button("Save") { let n = name.trimmingCharacters(in: .whitespaces); if !n.isEmpty { model.change { $0.name = n } } }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Note", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {} message: { Text(model.message ?? "") }
        .onDisappear { model.settle() }
    }

    private var target: some View {
        Picker("Change", selection: $model.inner) {
            Text("Whole collage").tag(false)
            Text("Selected collage").tag(true)
        }
        .pickerStyle(.segmented)
        .padding([.horizontal, .top])
        .accessibilityIdentifier("target")
    }
    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(Panel.allCases) { p in
                Button { panel = p } label: {
                    VStack(spacing: 3) { Image(systemName: p.icon).font(.title3); Text(p.title).font(.caption) }
                        .frame(maxWidth: .infinity, minHeight: Theme.tap + 6)
                        .foregroundStyle(panel == p ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(panel == p ? .isSelected : [])
                .accessibilityIdentifier("panel-" + p.rawValue)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .background(.bar)
    }
    @ViewBuilder private var content: some View {
        switch panel {
        case .photo: PhotoPanel(model: model)
        case .frame: FramePanel(model: model)
        case .border: BorderPanel(model: model)
        case .look: LookPanel(model: model)
        case .size: SizePanel(model: model)
        }
    }
}
