import SwiftUI
import EchnoKit

// The tabs, drawn by the app rather than the system, so the two Echno apps
// look the same: a white strip along the bottom, or a rail down the leading
// edge of a wide window on its side. ``MainNavigationStyle`` decides which.
//
// The selected tab has a navy icon, a bold label and, on the bar, a short amber
// mark along the top. Scan is a round navy button rather than a tab-shaped one.
// Each item is a button to VoiceOver, read with its title and whether it is
// selected; at large text sizes the labels stop growing, and a long press shows
// them in the Large Content Viewer, as the system's tab bar does.

/// The strip along the bottom: phones, and tablets held upright.
struct MainTabBar: View {
    @Binding var selection: MainTab

    /// The home indicator's inset, from the shell. 0 on a phone with a Home
    /// button, and in previews.
    var homeIndicator: CGFloat = 0

    /// How far the bar may sink into the home indicator's band.
    ///
    /// Kept entirely above it, as a system tab bar is, the bar left a deep
    /// white band under the labels: 34 points of it on a Face ID iPhone, more
    /// than half the bar's own height again. Sinking part-way closes most of
    /// that and still leaves the bottom of the band, where the home indicator
    /// and its swipe live, clear of the labels.
    private static let maximumSink: CGFloat = 16

    /// Never more than the band itself, so a phone with a Home button, which
    /// has no band, keeps the bar exactly where it was.
    private var sink: CGFloat { Self.sink(homeIndicator: homeIndicator) }

    private static func sink(homeIndicator: CGFloat) -> CGFloat {
        min(homeIndicator, maximumSink)
    }

    /// The strip's own height.
    private static let stripHeight: CGFloat = 50

    /// How far above the home indicator the bar reaches, Scan's circle
    /// included: the room a page needs at its end to finish clear of it.
    static func height(homeIndicator: CGFloat) -> CGFloat {
        stripHeight + clearance - sink(homeIndicator: homeIndicator)
    }

    /// How far Scan's circle stands above the strip.
    private static let scanOverhang: CGFloat = 22

    /// The room above the strip that Scan's circle and its shadow stand in.
    /// Counted in ``height(homeIndicator:)``, so a page's last row finishes
    /// above the circle, not behind it. Empty, so it takes no touches.
    private static let clearance: CGFloat = scanOverhang + 4

    var body: some View {
        HStack(spacing: 0) {
            ForEach(MainTab.allCases) { tab in
                TabButton(tab: tab, selection: $selection) {
                    if tab.isRaised {
                        raisedItem(tab)
                    } else {
                        barItem(tab)
                    }
                }
            }
        }
        // Compact, like the system's bar: the home indicator's inset below
        // it is already empty space, so the strip itself stays short.
        .frame(height: Self.stripHeight)
        // The strip and its hairline are drawn behind the items, not over
        // them, so Scan's circle can stand above the hairline uncut. The white
        // runs on under the home indicator.
        .background(alignment: .top) {
            VStack(spacing: 0) {
                Rectangle().fill(Echno.border).frame(height: Echno.Size.hairline)
                Echno.card
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .padding(.top, Self.clearance)
        // Drawn `sink` lower, into the home indicator's band.
        .padding(.bottom, -sink)
        .accessibilityElement(children: .contain)
    }

    private func barItem(_ tab: MainTab) -> some View {
        let isSelected = selection == tab
        return VStack(spacing: Echno.Space.hairline) {
            TabIcon(tab: tab, isSelected: isSelected)
            TabLabel(tab: tab, isSelected: isSelected)
        }
        .padding(.bottom, Echno.Space.hairline)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .overlay(alignment: .top) {
            UnevenRoundedRectangle(bottomLeadingRadius: 3, bottomTrailingRadius: 3)
                .fill(isSelected ? Echno.accent : .clear)
                .frame(width: 36, height: 3)
        }
    }

    /// The circle stands half above the strip; its label lines up with the
    /// others. Only the part inside the strip takes touches, which with the
    /// label is still a target well past the minimum.
    private func raisedItem(_ tab: MainTab) -> some View {
        TabLabel(tab: tab, isSelected: selection == tab)
            .padding(.bottom, Echno.Space.hairline)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .overlay(alignment: .top) {
                ScanCircle(tab: tab)
                    .offset(y: -Self.scanOverhang)
                    .allowsHitTesting(false)
            }
    }
}

/// Down the leading edge: a wide window on its side, where a bar would
/// stretch too far. Scan heads it, the others follow with a pale navy pill
/// behind the selected icon.
struct MainTabRail: View {
    @Binding var selection: MainTab

    var body: some View {
        VStack(spacing: Echno.Space.md) {
            ForEach(MainTab.allCases.filter(\.isRaised)) { tab in
                TabButton(tab: tab, selection: $selection) {
                    VStack(spacing: Echno.Space.xs) {
                        ScanCircle(tab: tab)
                        TabLabel(tab: tab, isSelected: selection == tab)
                    }
                }
                .padding(.top, Echno.Space.lg)
                .padding(.bottom, Echno.Space.sm)
            }
            ForEach(MainTab.allCases.filter { !$0.isRaised }) { tab in
                TabButton(tab: tab, selection: $selection) {
                    railItem(tab)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(width: 88)
        .background(Echno.card.ignoresSafeArea())
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Echno.border)
                .frame(width: Echno.Size.hairline)
                .ignoresSafeArea()
        }
        .accessibilityElement(children: .contain)
    }

    private func railItem(_ tab: MainTab) -> some View {
        let isSelected = selection == tab
        return VStack(spacing: Echno.Space.xs) {
            TabIcon(tab: tab, isSelected: isSelected, onPill: isSelected)
                .frame(width: 56, height: 32)
                .background(isSelected ? Echno.primaryTint : .clear, in: Capsule())
            TabLabel(tab: tab, isSelected: isSelected)
        }
        .frame(maxWidth: .infinity, minHeight: 56)
    }
}

// MARK: - Pieces

/// One tab, as a button: selects it, says whether it is selected, and offers
/// its label to the Large Content Viewer.
private struct TabButton<Label: View>: View {
    let tab: MainTab
    @Binding var selection: MainTab
    @ViewBuilder var label: Label

    var body: some View {
        Button {
            selection = tab
        } label: {
            label.contentShape(.rect)
        }
        .buttonStyle(.plain)
        .pointerHighlight(.rect(cornerRadius: Echno.Radius.control))
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(selection == tab ? [.isButton, .isSelected] : .isButton)
        .accessibilityShowsLargeContentViewer {
            SwiftUI.Label(tab.title, systemImage: tab.symbol)
        }
    }
}

private struct TabIcon: View {
    let tab: MainTab
    let isSelected: Bool
    /// On the rail's pale navy pill, where the icon takes the pill's ink.
    var onPill = false

    var body: some View {
        Image(systemName: tab.symbol)
            .font(.system(size: 20, weight: isSelected ? .semibold : .regular))
            .foregroundStyle(onPill ? Echno.onPrimaryTint : isSelected ? Echno.primary : Echno.mutedForeground)
            .frame(height: 22)
    }
}

/// One line, so a long label on a narrow phone is cut short rather than
/// wrapped; capped in size, because the bar's height is fixed — the Large
/// Content Viewer is how it reads at the largest sizes.
private struct TabLabel: View {
    let tab: MainTab
    let isSelected: Bool

    var body: some View {
        Text(tab.title)
            .font(.caption.weight(isSelected ? .bold : .medium))
            .foregroundStyle(isSelected ? Echno.foreground : Echno.mutedForeground)
            .lineLimit(1)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

/// Scan: a round navy button ringed in the bar's white, so it looks cut into
/// the strip it stands above.
private struct ScanCircle: View {
    let tab: MainTab

    var body: some View {
        Image(systemName: tab.symbol)
            .font(.system(size: 22, weight: .medium))
            .foregroundStyle(Echno.onPrimary)
            .frame(width: 52, height: 52)
            .background(Echno.primary, in: Circle())
            .overlay(Circle().strokeBorder(Echno.card, lineWidth: 5))
            .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
    }
}

#Preview("Bar") {
    @Previewable @State var selection = MainTab.projects
    VStack {
        Spacer()
        MainTabBar(selection: $selection)
    }
    .background(Echno.background)
}

#Preview("Rail") {
    @Previewable @State var selection = MainTab.home
    HStack(spacing: 0) {
        MainTabRail(selection: $selection)
        Spacer()
    }
    .background(Echno.background)
}
