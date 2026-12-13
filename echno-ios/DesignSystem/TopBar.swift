import SwiftUI

/// The top of a tab's page: the echno mark and the page's title on the left,
/// the page's actions on the right. Android's `BrandBar`, with the title where
/// Android has the word "echno".
///
/// Drawn on the page itself, with no band behind it, and scrolled with the
/// content, as on Android.
///
/// Tab pages only. A page pushed from one keeps the system bar, because
/// hiding that bar also takes away the back button's swipe-back gesture.
struct TopBar<Actions: View>: View {
    let title: String
    @ViewBuilder var actions: Actions

    /// The size of the word it replaces, 24 points, at the default text size,
    /// in the serif the page titles used. Unlike the logo's word it grows with
    /// Dynamic Type: it is the page's heading, not artwork.
    @ScaledMetric(relativeTo: .title2) private var titleSize: CGFloat = 24

    var body: some View {
        HStack(spacing: Echno.Space.md) {
            // Android's 36-point tile.
            EchnoWordmark(layout: .mark(tile: 36))
            Text(title)
                .font(.system(size: titleSize, weight: .semibold, design: .serif))
                .foregroundStyle(Echno.foreground)
                // One line, always. A title that does not fit shrinks until it
                // does, rather than wrapping: Home's greeting carries the
                // person's name and shares the row with two buttons, so its
                // length is not known. A short title stays at full size, so
                // the full size is also the most any title reaches.
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            actions
        }
        // As tall as a touch target and no taller, so there is no gap between
        // the status bar and the mark beyond the status bar's own inset.
        .frame(minHeight: 44)
    }
}

extension TopBar where Actions == EmptyView {
    /// The mark and the title alone, for a page with nothing to offer on the
    /// right.
    init(title: String) {
        self.init(title: title) { EmptyView() }
    }
}

#Preview {
    VStack(spacing: Echno.Space.xl) {
        TopBar(title: "Menu") {
            Image(systemName: "gearshape")
                .font(.title3)
                .frame(width: 44, height: 44)
        }
        TopBar(title: "Notifications")
    }
    .padding(.horizontal, Echno.Space.xl)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Echno.background)
}
