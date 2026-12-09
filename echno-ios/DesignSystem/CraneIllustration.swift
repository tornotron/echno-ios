import SwiftUI
import EchnoKit

/// A tower crane with a low sun, drawn in line like a site sheet — the picture
/// on empty states, as on Android (`illustration_crane.xml`).
///
/// Drawn rather than shipped: the vector is a dozen strokes, so it is set here
/// as paths on Android's 120 × 76 grid and scaled, which keeps it sharp at any
/// size and costs nothing in the bundle. Decorative, so hidden from VoiceOver:
/// the empty state's title says what the picture would.
struct CraneIllustration: View {

    var body: some View {
        // Resolved here, on the main actor, and captured: the drawing closure
        // below is `@Sendable` because SwiftUI may run it on its render thread,
        // and this target's main-actor default would otherwise make it
        // main-actor code that Swift 6 stops the app for running elsewhere.
        let lineColour = Color(Palette.illustrationLine)
        let sunColour = Color(Palette.accent)
        return Canvas { @Sendable context, size in
            let scale = min(size.width / 120, size.height / 76)
            context.scaleBy(x: scale, y: scale)
            let line = GraphicsContext.Shading.color(lineColour)
            let sun = GraphicsContext.Shading.color(sunColour)
            let stroke = StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)

            // The sun first, so the ground line runs across its foot.
            context.fill(Path(ellipseIn: CGRect(x: 90, y: 56, width: 16, height: 16)), with: sun)
            context.stroke(Self.frame, with: line, style: stroke)

            // The load on the hook: amber, outlined in the line colour.
            let load = Path(CGRect(x: 80, y: 38, width: 12, height: 8))
            context.fill(load, with: sun)
            context.stroke(load, with: line, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        }
        .frame(width: 120, height: 76)
        .accessibilityHidden(true)
    }

    /// Ground, mast and its legs, the jib's two chords and their lattice, and
    /// the hook's cable.
    private nonisolated static let frame = Path { path in
        func line(_ from: CGPoint, _ to: CGPoint) {
            path.move(to: from)
            path.addLine(to: to)
        }
        line(CGPoint(x: 4, y: 72), CGPoint(x: 116, y: 72))
        line(CGPoint(x: 30, y: 72), CGPoint(x: 30, y: 14))
        path.move(to: CGPoint(x: 24, y: 72))
        path.addLine(to: CGPoint(x: 30, y: 14))
        path.addLine(to: CGPoint(x: 36, y: 72))
        line(CGPoint(x: 30, y: 14), CGPoint(x: 100, y: 14))
        line(CGPoint(x: 30, y: 20), CGPoint(x: 92, y: 20))
        for x in stride(from: 36, through: 84, by: 12) {
            line(CGPoint(x: x, y: 14), CGPoint(x: x - 6, y: 20))
        }
        line(CGPoint(x: 86, y: 20), CGPoint(x: 86, y: 38))
    }
}

#Preview {
    CraneIllustration()
        .padding()
        .background(Echno.card)
}
