import SwiftUI
import EchnoKit

// The pieces a detail screen is built from — Android's `Sections.kt`: a bold
// header over a white card on the grey ground, with label-over-value rows
// inside it separated by a hairline.

extension View {

    /// A white card set off from the ground by a hairline: the surface every
    /// card, state and notice in the app sits on.
    func echnoCard(cornerRadius: CGFloat = Echno.Radius.card) -> some View {
        background(Echno.card, in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(Echno.border, lineWidth: Echno.Size.hairline)
            )
    }
}

/// A section's title above its card — "Contact", "Team". Read as a heading.
struct SectionHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.headline)
            .foregroundStyle(Echno.foreground)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A card of ``DetailRow``s.
struct DetailCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, Echno.Space.lg)
            .frame(maxWidth: .infinity)
            .echnoCard()
    }
}

/// A label above its value, with an optional action on the right — "Call",
/// "Email". `showsRule` draws the hairline under the row; leave it off on a
/// card's last row.
struct DetailRow<Action: View>: View {
    let label: String
    let value: String
    var showsRule = false
    @ViewBuilder var action: Action

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Echno.Space.md) {
                LabeledValue(label: label, value: value)
                action
            }
            .frame(minHeight: 68)
            .padding(.vertical, Echno.Space.sm)
            if showsRule {
                Rectangle().fill(Echno.border).frame(height: Echno.Size.hairline)
            }
        }
    }
}

extension DetailRow where Action == EmptyView {
    init(label: String, value: String, showsRule: Bool = false) {
        self.init(label: label, value: value, showsRule: showsRule) { EmptyView() }
    }
}

/// A small muted label over its value: the building block of detail rows.
/// One element to VoiceOver, so the label is read with its value.
struct LabeledValue: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: Echno.Space.hairline) {
            Text(label)
                .font(.footnote)
                .foregroundStyle(Echno.mutedForeground)
            Text(value)
                .font(.body)
                .foregroundStyle(Echno.foreground)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The pill at the end of a detail row. `accessibilityLabel` is what
/// VoiceOver says — "Call +91 98470 12345", not just "Call".
struct RowActionButton: View {
    let title: String
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Echno.onPrimaryTint)
                .padding(.horizontal, Echno.Space.lg)
                .frame(minHeight: Echno.Size.field)
                .background(Echno.primaryTint, in: Capsule())
        }
        .buttonStyle(.plain)
        .pointerHighlight(.capsule)
        .accessibilityLabel(accessibilityLabel)
    }
}

extension View {
    /// Lights a control up while an iPad's pointer is over it, as the system's
    /// own controls do. Nothing changes under a finger.
    func pointerHighlight(_ shape: some Shape) -> some View {
        contentShape(.hoverEffect, shape).hoverEffect(.highlight)
    }
}

/// A rounded square with an SF Symbol on a tone's tint — Android's icon tile,
/// at the start of a menu row or a summary card.
///
/// It sits beside text, so it grows with Dynamic Type as the text does — up to
/// ``Echno/Size/maximumGlyphScale`` times; a fixed tile beside text at an
/// accessibility size looks like a layout fault.
struct IconTile: View {
    let systemImage: String
    var tone: Tone = .navy
    /// The size at the default text size.
    var size: CGFloat = 40

    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    var body: some View {
        let size = size * min(textScale, Echno.Size.maximumGlyphScale)
        return Image(systemName: systemImage)
            .font(.system(size: size * 0.45, weight: .medium))
            .foregroundStyle(Color(tone.mark))
            .frame(width: size, height: size)
            .background(Color(tone.tint), in: RoundedRectangle(cornerRadius: Echno.Radius.tile))
            .accessibilityHidden(true)
    }
}

/// The muted chevron at the end of a row that opens something. `forward`
/// rather than `right`, so it points the other way in a right-to-left language.
struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.forward")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Echno.mutedForeground)
            .accessibilityHidden(true)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Echno.Space.md) {
        SectionHeader(title: "Contact")
        DetailCard {
            DetailRow(label: "Phone", value: "+91 98470 12345", showsRule: true) {
                RowActionButton(title: "Call", accessibilityLabel: "Call +91 98470 12345") {}
            }
            DetailRow(label: "Blood Group", value: "B+")
        }
        HStack {
            ForEach(Tone.allCases, id: \.self) { tone in
                IconTile(systemImage: "shippingbox", tone: tone)
            }
        }
    }
    .padding()
    .frame(maxHeight: .infinity)
    .background(Echno.background)
}
