import CollageKit
import Photos
import SwiftUI
import UniformTypeIdentifiers

/// An exported image, for the Files exporter.
struct ImageFile: FileDocument {
    static let readableContentTypes: [UTType] = [.jpeg, .png]
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

enum PhotoSaver {
    enum Problem: LocalizedError {
        case denied
        var errorDescription: String? { "The app may not add photos. Allow it in Settings, Privacy & Security, Photos, or save to Files." }
    }
    /// Not on the main actor: Photos calls the change block on its own queue.
    @concurrent static func save(_ url: URL) async throws {
        let s = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard s == .authorized || s == .limited else { throw Problem.denied }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: url, options: nil)
        }
    }
}

struct ExportView: View {
    @Environment(\.dismiss) private var dismiss
    let project: Project
    @State private var scale = 1
    @State private var png = false
    @State private var file: (data: Data, url: URL)?
    @State private var problem: String?
    @State private var saved: String?
    @State private var failed: String?
    @State private var saving = false
    @State private var toFiles = false

    private var large: Bool { max(project.size.width, project.size.height) * 2 <= CanvasSize.limits.upperBound }
    private var empty: Int { project.photoSlots.filter { project.content($0) == .empty }.count }
    private struct Job: Equatable { let scale: Int; let png: Bool }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let file, let img = UIImage(data: file.data) {
                        Image(uiImage: img).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 280)
                            .accessibilityLabel("The finished collage").accessibilityIdentifier("export-preview")
                    } else if problem == nil {
                        ProgressView("Making the image").frame(maxWidth: .infinity, minHeight: 200)
                    }
                    if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
                    if empty > 0 { Label(count(empty, "empty cell") + " will show the background.", systemImage: "info.circle") }
                }
                Section {
                    Picker("Size", selection: $scale) {
                        Text(verbatim: "\(project.size.width) × \(project.size.height)").tag(1)
                        if large { Text(verbatim: "\(project.size.width * 2) × \(project.size.height * 2)").tag(2) }
                    }
                    Picker("Format", selection: $png) { Text("JPEG").tag(false); Text("PNG").tag(true) }
                }
                Section {
                    Button("Save to Photos", systemImage: "photo.badge.arrow.down") { savePhoto() }.accessibilityIdentifier("save-photos")
                    Button("Save to Files", systemImage: "folder") { toFiles = true }.accessibilityIdentifier("save-files")
                    if let file { ShareLink(item: file.url) { Label("Share", systemImage: "square.and.arrow.up") } }
                }
                .disabled(file == nil || saving)
            }
            // always in view: the end of the list can be below the edge of the window
            .safeAreaInset(edge: .bottom) {
                if let failed {
                    note(failed, "exclamationmark.triangle").foregroundStyle(.red)
                } else if let saved {
                    note(saved, "checkmark.circle").accessibilityIdentifier("saved")
                }
            }
            .navigationTitle("Export")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .fileExporter(isPresented: $toFiles, document: file.map { ImageFile(data: $0.data) }, contentType: png ? .png : .jpeg, defaultFilename: project.name) { r in
                switch r {
                case .success: saved = "Saved to Files."; failed = nil
                case .failure(let e): failed = e.localizedDescription
                }
            }
        }
        .task(id: Job(scale: scale, png: png)) { await make() }
    }

    private func note(_ text: String, _ icon: String) -> some View {
        Label(text, systemImage: icon).font(.subheadline.weight(.medium)).padding().frame(maxWidth: .infinity).background(.bar)
    }

    private func make() async {
        file = nil; problem = nil; saved = nil; failed = nil
        let p = project, scale = scale, png = png
        do {
            let r = try await Task.detached(priority: .userInitiated) { () -> (Data, URL) in
                let d = try Renderer.export(p, scale: scale, png: png)
                let name = p.name.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(separator: "-")
                let u = URL.temporaryDirectory.appending(path: (name.isEmpty ? "Collage" : name) + (png ? ".png" : ".jpg"))
                try d.write(to: u, options: .atomic)
                return (d, u)
            }.value
            if !Task.isCancelled { file = (r.0, r.1) }
        } catch { if !Task.isCancelled { problem = error.localizedDescription } }
    }
    private func savePhoto() {
        guard let url = file?.url else { return }
        saving = true; saved = nil; failed = nil
        Task {
            do { try await PhotoSaver.save(url); saved = "Saved to Photos." } catch { failed = error.localizedDescription }
            saving = false
        }
    }
}
