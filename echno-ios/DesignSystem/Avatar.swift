import SwiftUI
import EchnoKit

/// A person, as initials on a tinted disc.
///
/// echno-web's `shared/employee-avatar.tsx`, which the workforce and project
/// screens will need too. Falls back to a person glyph when there are no
/// initials to show — an empty disc reads as a rendering bug, whereas the glyph
/// reads as "no name on file", which is the truth.
struct EchnoAvatar: View {
    let initials: String
    /// The size at the default text size. It grows with Dynamic Type — the
    /// initials are text — up to ``Echno/Size/maximumGlyphScale`` times.
    var diameter: CGFloat = Echno.Size.avatar

    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    var body: some View {
        let diameter = diameter * min(textScale, Echno.Size.maximumGlyphScale)
        return ZStack {
            // Navy on its pale tint, as on Android. The pair is held to 4.5:1
            // in `PaletteContrastTests` — the initials are text, not a glyph.
            Circle().fill(Echno.primaryTint)
            if initials.isEmpty {
                Image(systemName: "person.fill")
                    .font(.system(size: diameter * 0.42))
                    .foregroundStyle(Echno.onPrimaryTint)
            } else {
                Text(initials)
                    .font(.system(size: diameter * 0.36, weight: .semibold))
                    .foregroundStyle(Echno.onPrimaryTint)
                    // Three-character initials happen with Indic scripts, where
                    // a consonant and its vowel sign are one Character.
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }
}

#Preview {
    HStack(spacing: Echno.Space.lg) {
        EchnoAvatar(initials: "RK")
        EchnoAvatar(initials: "രകു")
        EchnoAvatar(initials: "")
    }
    .padding()
}

// The avatar and the icon tile beside text, at the default size and the
// largest accessibility size, where both stop at Echno.Size.maximumGlyphScale
// while the text keeps growing.
#Preview("Dynamic Type") {
    VStack(alignment: .leading, spacing: Echno.Space.xl) {
        ForEach([DynamicTypeSize.large, .accessibility5], id: \.self) { size in
            HStack(spacing: Echno.Space.md) {
                EchnoAvatar(initials: "RK")
                IconTile(systemImage: "building.2")
                Text("Ravi Kumar")
            }
            .dynamicTypeSize(size)
        }
    }
    .padding()
}
