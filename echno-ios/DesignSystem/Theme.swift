import SwiftUI
import EchnoKit

/// The Echno colour palette.
///
/// These are echno-web's design tokens, converted from OKLCH to sRGB so the two
/// products read as one. The source of truth is `app/globals.css` in echno-web —
/// when a token changes there, change it here.
///
/// Each colour resolves per appearance, so views never branch on colour scheme.
enum Echno {

    // MARK: Brand

    /// Amber. The Echno accent — marks, tinted fills, the logo lockup.
    ///
    /// A **fill**, not a text colour: on white it is 2.76:1, which is fine
    /// behind an icon and unreadable as a caption. Use ``Text/brand`` for text.
    static let brand = Color(light: Palette.brandLight, dark: Palette.brandDark)

    /// Indigo. Primary actions and the app tint.
    static let primary = Color(light: 0x686FFF, dark: 0x8693FF)

    /// Red. Destructive actions and validation failures.
    static let destructive = Color(light: Palette.destructiveLight, dark: Palette.destructiveDark)

    // MARK: Status
    //
    // Almost every module in this product is status-shaped: attendance is
    // pending, approved or rejected; so are leave requests, indents, purchase
    // orders and site transfers. Without a named set each screen picks its own
    // green, and "approved" stops looking the same from one screen to the next —
    // which is exactly how a design system comes apart.
    //
    // Paired with an icon or a label wherever they carry meaning. Colour alone
    // fails for the ~8% of men with a colour vision deficiency, and a
    // construction workforce is not an exception to that.

    /// Approved, complete, in good standing. A fill — see ``Text/success``.
    static let success = Color(light: Palette.successLight, dark: Palette.successDark)

    /// Pending, expiring, needs attention but is not yet wrong. A fill.
    static let warning = Color(light: Palette.warningLight, dark: Palette.warningDark)

    /// Neutral information — draft, submitted, awaiting someone else. A fill.
    static let info = Color(light: Palette.infoLight, dark: Palette.infoDark)

    /// Status colours for **text**.
    ///
    /// Darker than the fills in light appearance. The fills sit between 2.7:1
    /// and 4.1:1 on white — enough for a bar or an icon, which WCAG holds to
    /// 3:1 as graphical objects, but short of the 4.5:1 it asks of text. A
    /// status label rendered in the fill colour is a legibility defect, not a
    /// styling choice, so the two are separate tokens rather than one
    /// compromise that serves neither.
    ///
    /// `PaletteContrastTests` holds every value here to 4.5:1.
    enum Text {
        static let brand = Color(light: Palette.brandTextLight, dark: Palette.brandTextDark)

        /// For text on a brand-*tinted* surface, where the ground is lifted
        /// towards the ink and ``brand`` above is no longer enough — it is
        /// measured against white, and 4.33:1 on the avatar's circle.
        static let brandOnTint = Color(
            light: Palette.brandOnTintLight,
            dark: Palette.brandOnTintDark
        )
        static let success = Color(light: Palette.successTextLight, dark: Palette.successTextDark)
        static let warning = Color(light: Palette.warningTextLight, dark: Palette.warningTextDark)
        static let info = Color(light: Palette.infoTextLight, dark: Palette.infoTextDark)
    }

    // MARK: Surfaces

    static let background = Color(light: 0xFFFFFF, dark: 0x09090B)
    static let card = Color(light: 0xFFFFFF, dark: 0x18181B)
    static let border = Color(light: 0xE4E4E7, dark: 0x27272A)

    /// The dark panel behind the brand artwork. Fixed in both appearances —
    /// it is artwork, not a surface, and it reads as Echno in either theme.
    static let panel = Color(rgb: Palette.near_black)

    /// Text on ``panel``.
    ///
    /// Fixed, not adaptive, and that is the point: the panel is always dark, so
    /// the adaptive `foreground` and `mutedForeground` would turn near-black on
    /// it in light appearance and disappear. These were inline hex literals in
    /// `BrandPanel` for exactly that reason — naming them records the reason
    /// with them.
    enum OnPanel {
        /// Headings and highlight titles.
        static let primary = Color(rgb: Palette.onPanelPrimary)
        /// Supporting copy under a heading.
        static let secondary = Color(rgb: Palette.onPanelSecondary)
        /// Detail lines beneath a highlight.
        static let tertiary = Color(rgb: Palette.onPanelTertiary)
        /// The quietest thing on the panel — legal and trust lines. Lifted from
        /// its original value, which was 2.58:1 on the panel: quiet is a design
        /// choice, illegible is not.
        static let faint = Color(rgb: Palette.onPanelFaint)
    }

    /// The amber sweep on the brand headline, warm end first.
    /// The headline's gradient, adaptive.
    ///
    /// The light stops are darker than the dark ones, which looks backwards
    /// written down and is not: they have to carry text on a near-white field,
    /// where the vivid pair measures 2.06:1. `PaletteContrastTests` holds both
    /// stops past 4.5:1.
    static let brandGradient = [
        Color(light: Palette.brandGradientStartLight, dark: Palette.brandGradientStartDark),
        Color(light: Palette.brandGradientEndLight, dark: Palette.brandGradientEndDark)
    ]

    /// The field the auth screens sit on. Follows the appearance; the brand
    /// artwork column does not — see ``BrandPanel``.
    static let authField = Color(light: Palette.authFieldLight, dark: Palette.near_black)

    /// The deeper amber behind the panel's lower glow.
    static let brandGlow = Color(rgb: 0xEA580C)

    // MARK: Text

    static let foreground = Color(light: 0x09090B, dark: 0xFAFAFA)
    static let mutedForeground = Color(light: 0x71717B, dark: 0x9F9FA9)

    // MARK: Geometry

    /// The spacing scale.
    ///
    /// Before this existed the view layer used 21 distinct spacing values across
    /// 65 sites — 7, 14, 18, 22, 28 among them. Nobody chose 7 over 8; they were
    /// whatever looked right while typing. With 26 module screens still to come,
    /// that spread only widens and screens drift out of rhythm in ways nobody
    /// can point at.
    ///
    /// A 4-point grid, because that is what iOS lays out on. Reach for the
    /// nearest step rather than adding one — a scale with an exception for every
    /// case is just the literals again with longer names.
    enum Space {
        /// 2 — between a label and the value it describes.
        static let hairline: CGFloat = 2
        /// 4 — inside a tightly grouped pair.
        static let xs: CGFloat = 4
        /// 8 — between elements of one control.
        static let sm: CGFloat = 8
        /// 12 — between related controls.
        static let md: CGFloat = 12
        /// 16 — between controls in a form.
        static let lg: CGFloat = 16
        /// 20 — between a group and its neighbour.
        static let xl: CGFloat = 20
        /// 24 — screen margins when compact; between sections.
        static let xxl: CGFloat = 24
        /// 32 — around a major block.
        static let section: CGFloat = 32
        /// 40 — screen margins at regular width.
        static let screen: CGFloat = 40
    }

    /// Fixed dimensions that are not spacing.
    enum Size {
        /// Borders and rules. One point, not one pixel — SwiftUI works in
        /// points and the display scale handles the rest.
        static let hairline: CGFloat = 1
        /// Text fields and list rows: the HIG minimum touch target.
        static let field: CGFloat = 44
        /// Primary buttons — taller than the minimum, because the main action
        /// on a screen should be the easiest thing on it to hit.
        static let control: CGFloat = 50
        /// The avatar disc. Matches ``field`` so a row with one keeps its rhythm.
        static let avatar: CGFloat = 44
        /// The brand panel's glow blur.
        static let glowBlur: CGFloat = 40
    }

    /// The opacity ladder.
    ///
    /// There were ten distinct values before this, six of them used once —
    /// 0.16, 0.20, 0.22, 0.25, 0.28, 0.30. Tinted fills and borders that differ
    /// by two percent do not read as different, they read as unconsidered.
    enum Opacity {
        /// A tinted fill behind an icon or a badge.
        static let faint = 0.10
        /// A hairline border on a tinted fill.
        static let subtle = 0.15
        /// A border that should be seen without being read.
        static let soft = 0.20
        /// Artwork that must register.
        static let medium = 0.25
        /// The panel's glows.
        static let strong = 0.30
        /// De-emphasised text that still has to be legible.
        static let secondary = 0.70
        /// Text one step below full strength.
        static let primary = 0.85
    }

    /// Animation timings.
    ///
    /// Inconsistent timing is felt even when it is not noticed: two controls
    /// that should feel like siblings stop doing so.
    enum Motion {
        /// A state toggle — a message appearing, a meter filling.
        static let quick = 0.15
        /// The default for anything that changes in place.
        static let standard = 0.20
        /// Movement the eye has to follow, like scrolling to an error.
        static let deliberate = 0.25
        /// A brand entrance — the splash lockup settling as the app starts.
        /// Slower than anything interactive, because nothing is waiting on it
        /// and a logo that snaps into place reads as a glitch.
        static let entrance = 0.45
    }

    /// echno-web's `--radius: 0.625rem`.
    enum Radius {
        static let sm: CGFloat = 6
        static let md: CGFloat = 8
        static let lg: CGFloat = 10
        static let xl: CGFloat = 14
    }
}

/// Echno's type: a serif for page titles and taglines, the system sans for
/// everything else — Android's split, without bundling its fonts.
///
/// Android ships Atkinson Hyperlegible and a renamed Merriweather Italic. Here
/// the serif is the system's New York (`design: .serif`), already on every
/// device and tuned for Dynamic Type, and the body stays SF Pro, which is as
/// legible at arm's length and costs nothing to ship.
///
/// Deliberately built on semantic styles, never point sizes. A scale expressed
/// in points would reintroduce a bug this codebase already had: headings at
/// fixed sizes while body text scaled, so at accessibility sizes the subtitle
/// rendered larger than the heading it sat under.
extension Font {
    /// The heading at the top of a screen — Android's serif page title.
    static let echnoScreenTitle = Font.system(.title, design: .serif, weight: .semibold)

    /// A screen heading where a full title would crowd the content.
    static let echnoScreenTitleCompact = Font.system(.title2, design: .serif, weight: .semibold)

    /// The welcome headline over the artwork.
    static let echnoDisplay = Font.system(.largeTitle, design: .serif, weight: .semibold)

    /// The brand tagline. Taglines and welcome lines only — Android's
    /// `TaglineTextStyle`, a light serif italic.
    static let echnoTagline = Font.system(.title3, design: .serif, weight: .light).italic()

    /// A group heading inside a form.
    static let echnoSectionTitle = Font.subheadline.weight(.semibold)
}

// MARK: - Hex helpers

extension Color {

    /// A colour that resolves differently in light and dark appearance.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    init(rgb: UInt32) {
        self.init(uiColor: UIColor(rgb: rgb))
    }
}

extension UIColor {
    fileprivate convenience init(rgb: UInt32) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension Bundle {
    /// `1.0 (1)` — the marketing version and build, for the sign-in footer and
    /// anything support needs quoted back.
    var displayVersion: String {
        let version = infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "—"
        return "\(version) (\(build))"
    }
}
