import CollageKit
import Observation
import SwiftUI

@MainActor @Observable final class ProjectStore {
    private(set) var projects: [Project] = []
    /// Projects that could not be read. Their files are kept.
    private(set) var unreadable = 0
    var problem: String?
    @ObservationIgnored private let folder: URL

    init(folder: URL = .applicationSupportDirectory.appending(path: "Projects", directoryHint: .isDirectory), clean: Bool = true) {
        self.folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for u in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where u.pathExtension == "json" {
            if let d = try? Data(contentsOf: u), let p = try? JSONDecoder().decode(Project.self, from: d) { projects.append(p) } else { unreadable += 1 }
        }
        sort()
        if clean, unreadable == 0 { AssetStore.clean(keeping: projects.reduce(into: Set<String>()) { $0.formUnion($1.files) }) }
    }
    private func sort() { projects.sort { $0.modified > $1.modified } }
    private func url(_ id: UUID) -> URL { folder.appending(path: id.uuidString + ".json") }

    func project(_ id: UUID) -> Project? { projects.first { $0.id == id } }

    func save(_ p: Project) {
        var p = p
        p.modified = Date()
        do {
            try JSONEncoder().encode(p).write(to: url(p.id), options: [.atomic, .completeFileProtection])
        } catch {
            problem = "“\(p.name)” could not be saved: \(error.localizedDescription)"
        }
        projects.removeAll { $0.id == p.id }
        projects.append(p)
        sort()
    }
    /// The photo files stay until the next launch, so that an undo or a copy still finds them.
    func delete(_ id: UUID) {
        try? FileManager.default.removeItem(at: url(id))
        projects.removeAll { $0.id == id }
    }
    func duplicate(_ id: UUID) {
        guard var p = project(id) else { return }
        p.id = UUID(); p.name += " copy"
        save(p)
    }
    func freshName(_ base: String = "Collage") -> String {
        let names = Set(projects.map(\.name))
        var n = 1
        while names.contains("\(base) \(n)") { n += 1 }
        return "\(base) \(n)"
    }
}
