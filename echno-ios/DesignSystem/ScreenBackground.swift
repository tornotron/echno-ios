import SwiftUI

extension View {

    /// Paints a screen with Echno's background instead of the system's.
    ///
    /// Without this a `List` renders on `systemGroupedBackground` — `#F2F2F7`
    /// in light and pure black in dark — so the signed-in app looks like a
    /// default iOS app rather than like Echno. The ground is Clear Site's cool
    /// near-white (navy-black in dark), and the white cards and rows on it
    /// separate against that, not against the system's grey.
    ///
    /// Hiding the scroll background is what lets the colour through: a `List`
    /// paints its own, and a `background` behind it is simply not visible.
    func echnoScreen() -> some View {
        scrollContentBackground(.hidden)
            .background(Echno.background)
    }
}

extension View {

    /// A row on an ``echnoScreen()``.
    ///
    /// `Echno.card` rather than the system's row colour, for the same reason —
    /// and separators take the theme's border so a row's edge is the same line
    /// everywhere, not a system hairline here and a drawn rule there.
    func echnoRow() -> some View {
        listRowBackground(Echno.card)
            .listRowSeparatorTint(Echno.border)
    }
}
