import SwiftUI
import EchnoKit

/// A pill with a word on it — Android's `Tag`. A status ("● On Hold") on a
/// pale tint of its colour with a dot in the full colour, or a plain grey label
/// for ``Tone/neutral``.
///
/// The word is always ink, so it reads on every tint (`ToneTests` holds that);
/// the colour only backs it up, which is what keeps a status legible to someone
/// who cannot tell amber from green.
struct Tag: View {
    let text: String
    var tone: Tone = .neutral

    var body: some View {
        HStack(spacing: 6) {
            if tone != .neutral {
                StatusDot(tone: tone)
            }
            Text(text)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Echno.foreground)
                .lineLimit(1)
        }
        .padding(.leading, tone == .neutral ? Echno.Space.md : 10)
        .padding(.trailing, Echno.Space.md)
        .frame(minHeight: 30)
        .background(Color(tone.tint), in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

/// The small filled circle that colours a status, on a ``Tag`` or before a
/// line of text. Decorative: the word beside it says the status.
struct StatusDot: View {
    let tone: Tone

    var body: some View {
        Circle()
            .fill(Color(tone.mark))
            .frame(width: 8, height: 8)
            .accessibilityHidden(true)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Echno.Space.sm) {
        HStack {
            Tag(text: "Open", tone: .info)
            Tag(text: "On Hold", tone: .warning)
            Tag(text: "Completed", tone: .success)
        }
        HStack {
            Tag(text: "Overdue", tone: .danger)
            Tag(text: "AutoCAD")
        }
    }
    .padding()
    .background(Echno.background)
}
