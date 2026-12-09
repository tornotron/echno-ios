import SwiftUI

/// How far along something is, from 0 to 100: a thick, rounded amber bar on the
/// grey track — Android's `ProgressBar`.
///
/// In light appearance amber is 1.95:1 on the track, short of the 3:1 a
/// graphic needs (`PaletteContrastTests` records it), so the bar never stands
/// alone: put the percentage beside it in words. VoiceOver reads it as one
/// element with the percentage as its value.
struct EchnoProgressBar: View {
    let percent: Int
    /// What is progressing — "Project progress". Read before the value.
    var label: String = "Progress"

    private var fraction: Double { Double(min(max(percent, 0), 100)) / 100 }

    var body: some View {
        Capsule()
            .fill(Echno.track)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(Echno.accent)
                        .frame(width: proxy.size.width * fraction)
                }
            }
            .frame(height: 8)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(Text(fraction, format: .percent))
    }
}

#Preview {
    VStack(spacing: Echno.Space.lg) {
        EchnoProgressBar(percent: 0)
        EchnoProgressBar(percent: 42)
        EchnoProgressBar(percent: 100)
        EchnoProgressBar(percent: 140)
    }
    .padding()
    .background(Echno.card)
}
