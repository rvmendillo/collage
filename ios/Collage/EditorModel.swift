import CollageKit
import Observation
import SwiftUI

@MainActor @Observable final class EditorModel {
    private(set) var project: Project
    private(set) var undos: [Project] = []
    private(set) var redos: [Project] = []
    var selection: [Int]?
    /// Choosing the photo to swap the selected one with.
    var swapping = false
    /// Frame, border and layout changes go to the collage of the selected cell, not to the outer one.
    var inner = false
    var message: String?
    @ObservationIgnored private var before: Project?
    @ObservationIgnored private var rest: Task<Void, Never>?
    @ObservationIgnored private let save: (Project) -> Void

    init(_ p: Project, save: @escaping (Project) -> Void) { project = p; self.save = save }

    /// The collage that the panels change.
    var at: [Int] {
        guard project.root.hasCollages, inner, let s = selection, project.collage([s[0]]) != nil else { return [] }
        return [s[0]]
    }
    var collage: Collage { project.collage(at) ?? project.root }

    /// One change that can be undone.
    func change(_ f: (inout Project) throws -> Void) {
        settle()
        var p = project
        do { try f(&p) } catch EditError.tooDeep { message = "A collage inside a collage cannot hold another one."; return } catch { return }
        guard p != project else { return }
        push(project)
        project = p
        tidy()
        save(p)
    }
    /// A change that goes on, like a drag or a slider: one undo for all of it.
    func live(_ f: (inout Project) -> Void) {
        if before == nil { before = project }
        f(&project)
        rest?.cancel()
        rest = Task { // a color picker never says that it is done
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { settle() }
        }
    }
    func settle() {
        rest?.cancel()
        guard let b = before else { return }
        before = nil
        guard b != project else { return }
        push(b)
        save(project)
    }
    private func push(_ p: Project) {
        undos.append(p)
        if undos.count > 60 { undos.removeFirst() }
        redos = []
    }
    func undo() {
        settle()
        guard let p = undos.popLast() else { return }
        redos.append(project); project = p; tidy(); save(p)
    }
    func redo() {
        guard let p = redos.popLast() else { return }
        undos.append(project); project = p; tidy(); save(p)
    }
    private func tidy() { if let s = selection, project.content(s) == nil || project.collage(s) != nil { selection = nil; swapping = false } }

    func tap(_ slot: [Int]?) {
        if swapping, let a = selection, let b = slot {
            swapping = false
            change { try $0.swap(a, b) }
            selection = b
        } else {
            swapping = false
            selection = slot == selection ? nil : slot
        }
    }
    func asset(_ slot: [Int]?) -> Asset? {
        guard let slot, case .photo(let p)? = project.content(slot) else { return nil }
        return project.assets[p.asset]
    }
    func placement(_ slot: [Int]?) -> Placement? {
        guard let slot, case .photo(let p)? = project.content(slot) else { return nil }
        return p.placement
    }
}
