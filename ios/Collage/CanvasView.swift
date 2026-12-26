import CollageKit
import SwiftUI

/// The collage, with touch: tap selects, dragging the selected photo moves it in its cell, dragging another one swaps it,
/// pinching zooms.
struct CanvasView: View {
    let model: EditorModel
    let bank: ImageBank

    private enum Drag { case pan([Int], Placement, Box), carry([Int]) }
    @State private var drag: Drag?
    @State private var finger: CGPoint?
    @State private var pinch: ([Int], Placement)?

    var body: some View {
        CollagePreview(project: model.project, bank: bank)
            .overlay {
                GeometryReader { g in
                    let scene = CollageScene(model.project, width: g.size.width, height: g.size.height)
                    ZStack {
                        Color.clear.contentShape(.rect)
                            .gesture(SpatialTapGesture().onEnded { model.tap(scene.hit(Pt($0.location))?.slot) })
                            .gesture(move(scene).simultaneously(with: zoom(scene)))
                        marks(scene)
                        elements(scene)
                    }
                }
            }
    }

    @ViewBuilder private func marks(_ scene: CollageScene) -> some View {
        ForEach(scene.cells.filter { model.project.content($0.slot) == .empty }, id: \.slot) { c in
            Image(systemName: "plus.circle.fill").font(.title).foregroundStyle(.white, .tint).position(c.box.mid.point)
        }
        if let s = model.selection, let c = scene.cells.first(where: { $0.slot == s }) {
            SwiftUI.Path(c.path.cgPath()).stroke(.tint, lineWidth: 3)
        }
        if case .carry(let from)? = drag, let finger {
            if let c = scene.hit(Pt(finger)), c.slot != from {
                SwiftUI.Path(c.path.cgPath()).fill(.tint.opacity(0.35))
                SwiftUI.Path(c.path.cgPath()).stroke(.tint, lineWidth: 4)
            }
            if let a = model.asset(from) { Thumb(asset: a, side: 84).shadow(radius: 8).position(finger) }
        }
    }

    /// The cells for VoiceOver.
    private func elements(_ scene: CollageScene) -> some View {
        ForEach(scene.cells, id: \.slot) { c in
            Color.clear
                .frame(width: max(1, c.box.w), height: max(1, c.box.h))
                .position(c.box.mid.point)
                .allowsHitTesting(false)
                .accessibilityElement()
                .accessibilityLabel(label(c.slot))
                .accessibilityHint(model.swapping ? "Swaps with the selected photo" : "Selects this cell")
                .accessibilityAddTraits(model.selection == c.slot ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier("cell-" + c.slot.map(String.init).joined(separator: "-"))
                .accessibilityAction { model.tap(c.slot) }
                .accessibilityZoomAction { a in
                    guard let p = model.placement(c.slot) else { return }
                    model.change { $0.setPlacement(c.slot, Placement(zoom: p.zoom * (a.direction == .zoomIn ? 1.2 : 1 / 1.2), focus: p.focus, whole: p.whole)) }
                }
        }
    }
    private func label(_ slot: [Int]) -> String {
        let place = slot.count == 2 ? "Collage \(slot[0] + 1), cell \(slot[1] + 1)" : "Cell \(slot[0] + 1)"
        guard let a = model.asset(slot) else { return place + ", empty" }
        return "\(place), \(a.name)\(a.info.hasPeople ? ", with people" : "")"
    }

    private func move(_ scene: CollageScene) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { v in
                if drag == nil, pinch == nil, let c = scene.hit(Pt(v.startLocation)), let p = model.placement(c.slot), let a = model.asset(c.slot) {
                    drag = c.slot == model.selection ? .pan(c.slot, p, p.frame(photo: a.aspect, in: c.box)) : .carry(c.slot)
                }
                switch drag {
                case .pan(let slot, let p, let f):
                    let zoom = model.placement(slot)?.zoom ?? p.zoom
                    let to = Pt(p.focus.x - v.translation.width / f.w, p.focus.y - v.translation.height / f.h)
                    model.live { $0.setPlacement(slot, Placement(zoom: zoom, focus: to, whole: p.whole)) }
                case .carry: finger = v.location
                case nil: break
                }
            }
            .onEnded { v in
                if case .carry(let from)? = drag, let to = scene.hit(Pt(v.location))?.slot, to != from {
                    model.change { try $0.swap(from, to) }
                    model.selection = to
                }
                drag = nil; finger = nil
                model.settle()
            }
    }
    private func zoom(_ scene: CollageScene) -> some Gesture {
        MagnifyGesture()
            .onChanged { v in
                if pinch == nil {
                    if case .carry? = drag { drag = nil; finger = nil }
                    guard let c = scene.hit(Pt(v.startLocation)), let p = model.placement(c.slot) else { return }
                    pinch = (c.slot, p)
                    model.selection = c.slot
                }
                guard let (slot, p) = pinch else { return }
                model.live { $0.setPlacement(slot, Placement(zoom: p.zoom * v.magnification, focus: model.placement(slot)?.focus ?? p.focus, whole: p.whole)) }
            }
            .onEnded { _ in pinch = nil; model.settle() }
    }
}
