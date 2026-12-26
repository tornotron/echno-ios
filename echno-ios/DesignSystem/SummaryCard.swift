import SwiftUI
import EchnoKit

/// A white card summarising one thing — you, or your organization — with its
/// art on the left and, when it opens something, a chevron on the right with
/// `actionLabel` before it. Android's Menu `SummaryCard`.
///
/// The label needs room, so a card narrower than about 340 points (and any
/// card at an accessibility text size) shows only the chevron, keeping the room
/// for the name. VoiceOver hears the label either way, as the button's hint.
/// The whole card is the touch target.
///
/// A card whose own text already says what tapping does, as the organization
/// card's "Switch Workspace" line does, can drop the chevron with
/// `showsChevron: false`. It is still a button.
struct SummaryCard<Leading: View, Content: View>: View {
    var actionLabel: String?
    var action: (() -> Void)?
    var showsChevron = true
    @ViewBuilder var leading: Leading
    @ViewBuilder var content: Content

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 0

    /// Android's `MinWidthForCardLabel`.
    private static var minimumWidthForLabel: CGFloat { 340 }

    private var showsLabel: Bool {
        actionLabel != nil && width >= Self.minimumWidthForLabel && !typeSize.isAccessibilitySize
    }

    var body: some View {
        Group {
            if let action {
                Button(action: action) { card }
                    .buttonStyle(.plain)
                    .pointerHighlight(.rect(cornerRadius: Echno.Radius.card))
                    .accessibilityHint(actionLabel ?? "")
            } else {
                card
            }
        }
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            width = $0
        }
    }

    private var card: some View {
        HStack(spacing: 14) {
            leading
            VStack(alignment: .leading, spacing: Echno.Space.hairline) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
            if action != nil, showsChevron {
                HStack(spacing: Echno.Space.xs) {
                    if showsLabel, let actionLabel {
                        Text(actionLabel)
                            .font(.subheadline)
                            .foregroundStyle(Echno.foreground)
                            .multilineTextAlignment(.trailing)
                            // Two short lines rather than squeezing the name:
                            // "Switch / Organization".
                            .frame(maxWidth: 104, alignment: .trailing)
                            .accessibilityHidden(true)
                    }
                    Chevron()
                }
            }
        }
        .padding(Echno.Space.lg)
        .frame(minHeight: 80)
        .contentShape(.rect)
        .echnoCard()
    }
}

#Preview {
    VStack(spacing: Echno.Space.md) {
        SummaryCard(actionLabel: "View Profile", action: {}) {
            EchnoAvatar(initials: "AM", diameter: 56)
        } content: {
            Text("Asha Menon").font(.headline)
            Text("Site Engineer").font(.subheadline)
        }
        SummaryCard(actionLabel: "Switch Organization", action: {}) {
            IconTile(systemImage: "building.2", tone: .navy, size: 56)
        } content: {
            Text("Tornotron Constructions").font(.subheadline.weight(.semibold))
            Text("12 projects").font(.footnote).foregroundStyle(Echno.mutedForeground)
        }
    }
    .padding()
    .background(Echno.background)
}
