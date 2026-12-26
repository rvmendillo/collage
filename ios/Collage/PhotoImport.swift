import CollageKit
import PhotosUI
import SwiftUI

enum ImportSource: String, Identifiable { case photos, files; var id: String { rawValue } }

/// One item the user picked, not read yet.
struct Incoming: Sendable {
    let name: String
    let load: @Sendable () async throws -> Data
}

/// Reads what the user picked, a few at a time. What fails is kept apart, with its reason, to be tried again.
@MainActor @Observable final class ImportJob {
    struct Failure: Sendable { let item: Incoming; let reason: String }
    private(set) var done = 0
    private(set) var total = 0
    private(set) var failures: [Failure] = []
    var running: Bool { total > 0 }

    func run(_ items: [Incoming]) async -> [Asset] {
        done = 0; total = items.count; failures = []
        defer { total = 0 }
        var assets = [Asset?](repeating: nil, count: items.count), failed: [(Int, Failure)] = []
        await withTaskGroup(of: (Int, Result<Asset, any Error>).self) { group in
            var next = 0
            func start() {
                guard next < items.count else { return }
                let i = next, item = items[i]
                next += 1
                group.addTask {
                    do { return (i, .success(try await Self.read(item))) } catch { return (i, .failure(error)) }
                }
            }
            for _ in 0..<3 { start() }
            while let (i, r) = await group.next() {
                done += 1
                switch r {
                case .success(let a): assets[i] = a
                case .failure(let e): failed.append((i, Failure(item: items[i], reason: e.localizedDescription)))
                }
                start()
            }
        }
        failures = failed.sorted { $0.0 < $1.0 }.map(\.1)
        return assets.compactMap { $0 } // in the order picked
    }
    func forget() { failures = [] }

    @concurrent nonisolated private static func read(_ item: Incoming) async throws -> Asset {
        let data = try await item.load()
        return try AssetStore.ingest(data, name: item.name)
    }

    nonisolated static func item(_ p: PhotosPickerItem, _ n: Int) -> Incoming {
        Incoming(name: "Photo \(n)") {
            guard let d = try await p.loadTransferable(type: Data.self) else { throw ImportError.noData }
            return d
        }
    }
    nonisolated static func item(_ url: URL) -> Incoming { Incoming(name: url.lastPathComponent) { try read(url) } }

    /// Reads a file from the Files picker: opens access to it, and waits for iCloud to bring it.
    nonisolated static func read(_ url: URL) throws -> Data {
        let open = url.startAccessingSecurityScopedResource()
        defer { if open { url.stopAccessingSecurityScopedResource() } }
        var problem: NSError?, out: Result<Data, any Error> = .failure(ImportError.noData)
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &problem) { u in out = Result { try Data(contentsOf: u) } }
        if let problem { throw problem }
        return try out.get()
    }
}

/// Shows the Photos or the Files picker and hands over the photos that could be read.
struct PhotoImporter: ViewModifier {
    @Binding var source: ImportSource?
    var limit: Int?
    let onDone: @MainActor ([Asset]) -> Void

    @State private var items: [PhotosPickerItem] = []
    @State private var job = ImportJob()
    @State private var showFailures = false

    private func shows(_ s: ImportSource) -> Binding<Bool> {
        Binding(get: { source == s }, set: { on in if on { source = s } else if source == s { source = nil } })
    }
    private func start(_ incoming: [Incoming]) {
        guard !incoming.isEmpty else { return }
        Task {
            let a = await job.run(incoming)
            showFailures = !job.failures.isEmpty
            if !a.isEmpty { onDone(a) }
        }
    }

    // spelled out, because CollageKit has a type called Content
    func body(content: _ViewModifier_Content<PhotoImporter>) -> some View {
        content
            .photosPicker(isPresented: shows(.photos), selection: $items, maxSelectionCount: limit, selectionBehavior: .ordered, matching: .images, preferredItemEncoding: .current)
            .fileImporter(isPresented: shows(.files), allowedContentTypes: [.image], allowsMultipleSelection: limit != 1) { r in
                switch r {
                case .success(let urls): start(urls.map { ImportJob.item($0) })
                case .failure(let e): start([Incoming(name: "Files") { throw e }])
                }
            }
            .onChange(of: items) { _, now in
                guard !now.isEmpty else { return }
                items = [] // so that the same photo can be picked again
                start(now.enumerated().map { ImportJob.item($1, $0 + 1) })
            }
            .overlay {
                if job.running {
                    VStack(spacing: Theme.gap) {
                        ProgressView(value: Double(job.done), total: Double(max(1, job.total))).frame(width: 180)
                        Text("Reading photo \(min(job.done + 1, job.total)) of \(job.total)").font(.callout)
                    }
                    .padding(24)
                    .background(.regularMaterial, in: .rect(cornerRadius: Theme.corner))
                    .accessibilityElement(children: .combine)
                }
            }
            .alert("Some photos could not be added", isPresented: $showFailures) {
                Button("Retry") { start(job.failures.map(\.item)) }
                Button("Skip", role: .cancel) { job.forget() }
            } message: {
                Text(job.failures.prefix(4).map { "\($0.item.name): \($0.reason)" }.joined(separator: "\n") + (job.failures.count > 4 ? "\nand \(job.failures.count - 4) more" : ""))
            }
    }
}
extension View {
    func photoImporter(_ source: Binding<ImportSource?>, limit: Int? = nil, onDone: @escaping @MainActor ([Asset]) -> Void) -> some View {
        modifier(PhotoImporter(source: source, limit: limit, onDone: onDone))
    }
}

/// The two ways to add photos, for menus.
struct SourceButtons: View {
    @Binding var source: ImportSource?
    var body: some View {
        Button("From Photos", systemImage: "photo.on.rectangle") { source = .photos }.accessibilityIdentifier("from-photos")
        Button("From Files", systemImage: "folder") { source = .files }.accessibilityIdentifier("from-files")
    }
}
