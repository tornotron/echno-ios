import SwiftUI

/// The Echno lockup: the "e" mark and the lowercase wordmark, as on Android.
///
/// Drawn rather than shipped. Android bundles the splash lockup as two 140 KB
/// images, light and dark; here it is the mark already in the asset catalogue
/// and the word set as text, so the two layouts below cost nothing to ship and
/// stay sharp at any size.
///
/// Sizes are fixed rather than semantic, which is the opposite of the rule the
/// rest of the type follows. A logo is artwork: it keeps its proportions, and a
/// mark that grew with Dynamic Type while the word beside it did not would come
/// apart. Nothing here is prose, so nothing here is read at a text size.
struct EchnoWordmark: View {

    enum Layout {
        /// The mark on a white tile, the word beside it — the top of the
        /// welcome screen. Android's `BrandMark`.
        case inline(tile: CGFloat)
        /// The mark above the word, large and alone — the splash.
        case stacked
        /// The mark on its white tile, without the word: the top bar of a
        /// tab's page, where the page's title stands in the word's place.
        case mark(tile: CGFloat)
    }

    var layout: Layout = .inline(tile: 44)

    var body: some View {
        Group {
            switch layout {
            case .inline(let tile): inline(tile: tile)
            case .stacked: stacked
            case .mark(let tile): markTile(tile)
            }
        }
        // One element, not two: a screen reader should say the product name
        // once, not announce a decorative mark and then spell out a word.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Echno")
        .accessibilityAddTraits(.isImage)
    }

    private func inline(tile: CGFloat) -> some View {
        HStack(spacing: Echno.Space.md) {
            markTile(tile)
            Text("echno")
                .font(.system(size: tile > 48 ? 28 : 24, weight: .bold))
                .foregroundStyle(Echno.foreground)
        }
    }

    private func markTile(_ tile: CGFloat) -> some View {
        // The white tile is Android's, and it is why the mark is pinned to its
        // light rendering: the navy "e" belongs on white in both appearances,
        // and the asset's dark variant (a white "e") would vanish on it.
        Image("EchnoMark")
            .resizable()
            .scaledToFit()
            .padding(tile / 10)
            .frame(width: tile, height: tile)
            .background(.white, in: RoundedRectangle(cornerRadius: Echno.Radius.control))
            .environment(\.colorScheme, .light)
    }

    private var stacked: some View {
        VStack(spacing: Echno.Space.xs) {
            // A template, tinted with the tagline colour: the logo's navy on
            // the light sky and a soft grey on the dark one, as Android's two
            // splash logos are — one asset instead of two.
            Image("EchnoMark")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 112, height: 112)
            Text("echno")
                .font(.system(size: 52, weight: .bold))
        }
        .foregroundStyle(Echno.tagline)
    }
}

#Preview {
    ZStack {
        SkylineBackground()
        VStack(spacing: Echno.Space.section) {
            EchnoWordmark(layout: .inline(tile: 44))
            EchnoWordmark(layout: .stacked)
        }
    }
}
