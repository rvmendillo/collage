import CollageKit
import SwiftUI

enum Theme {
    static let gap: CGFloat = 12
    static let corner: CGFloat = 14
    static let tap: CGFloat = 44
}

/// The mark and the name, at the top of the home screen.
struct BrandHeader: View {
    @ScaledMetric(relativeTo: .largeTitle) private var side = 56.0
    var body: some View {
        HStack(spacing: Theme.gap) {
            Image("BrandMark").resizable().frame(width: min(side, 96), height: min(side, 96))
            VStack(alignment: .leading, spacing: 0) {
                Text("Collage").font(.system(.largeTitle, design: .rounded, weight: .heavy))
                Text("Your photos, fitted together.").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("brand")
    }
}

/// "1 photo", "2 photos".
func count(_ n: Int, _ thing: String) -> String { "\(n) \(thing)\(n == 1 ? "" : "s")" }

extension Color {
    init(_ c: RGBA) { self.init(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: c.a) }
}
extension RGBA {
    @MainActor init(_ c: Color) {
        let r = c.resolve(in: EnvironmentValues())
        func hold(_ v: Float) -> Double { Double(min(1, max(0, v))) }
        self.init(hold(r.red), hold(r.green), hold(r.blue), hold(r.opacity))
    }
}
extension CGColor {
    static func of(_ c: RGBA) -> CGColor { CGColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: c.a) }
}
extension Box { var rect: CGRect { CGRect(x: x, y: y, width: w, height: h) } }
extension Pt {
    var point: CGPoint { CGPoint(x: x, y: y) }
    init(_ p: CGPoint) { self.init(p.x, p.y) }
}
extension Outline {
    func cgPath(closed: Bool = true) -> CGPath {
        let p = CGMutablePath()
        p.move(to: start.point)
        for s in segs {
            switch s {
            case .line(let q): p.addLine(to: q.point)
            case .curve(let a, let b, let c): p.addCurve(to: c.point, control1: a.point, control2: b.point)
            }
        }
        if closed { p.closeSubpath() }
        return p
    }
}

/// A CGImage that can cross to another task. CGImage never changes after it is made.
struct Pic: @unchecked Sendable { let cg: CGImage }

/// A small drawing of a frame.
struct FrameIcon: View {
    let frame: Frame
    let aspect: Double
    var body: some View {
        Canvas { ctx, size in
            let l = frame.layout(aspect: aspect)
            let box = Box(0, 0, size.width, size.height)
            for c in l.cells { ctx.fill(SwiftUI.Path(c.placed(in: box).cgPath()), with: .color(.accentColor.opacity(0.45))) }
            for s in l.separators.joined() {
                ctx.stroke(SwiftUI.Path(s.placed(in: box).cgPath(closed: false)), with: .color(Color(.systemBackground)), style: StrokeStyle(lineWidth: 2, lineCap: .square))
            }
        }
        .aspectRatio(aspect, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
