import SwiftUI
import EchnoKit

/// The Echno theme: echno-android's "Clear Site" look, in SwiftUI.
///
/// Navy ink and actions on a cool, near-white ground; white cards set off by a
/// hairline; amber only for progress and the section in view. The values live
/// in ``EchnoKit/Palette``, where `PaletteContrastTests` measures them; this
/// file binds them to roles.
///
/// Each colour resolves per appearance, so views never branch on colour scheme.
enum Echno {

    // MARK: Action

    /// Navy. Primary actions, links, the selected tab — and the app tint.
    static let primary = Color(Palette.action)

    /// Labels and icons on ``primary``.
    static let onPrimary = Color(Palette.onAction)

    /// The pale navy behind an avatar, an icon tile or a quieter action.
    static let primaryTint = Color(Palette.actionTint)

    /// Text and icons on ``primaryTint``.
    static let onPrimaryTint = Color(Palette.onActionTint)

    /// The logo's navy, for the wordmark only.
    static let brand = Color(Palette.brand)

    // MARK: Accent

    /// Amber, for progress and the section in view. A **fill** — 2.21:1 on
    /// white, so never a button, never text, never a thin icon in light
    /// appearance. Use ``Text/accent`` when amber has to be read.
    static let accent = Color(Palette.accent)

    /// Red. Destructive actions and validation failures.
    static let destructive = Color(Palette.danger)

    // MARK: Status
    //
    // Almost every module in this product is status-shaped: attendance is
    // pending, approved or rejected; so are leave requests, indents, purchase
    // orders and site transfers. Without a named set each screen picks its own
    // green, and "approved" stops looking the same from one screen to the next.
    //
    // Each colour is legible as text and as an icon on its own tint —
    // `PaletteContrastTests` holds both. Paired with a word wherever it carries
    // meaning: colour alone fails for the ~8% of men with a colour vision
    // deficiency, and a construction workforce is not an exception to that.

    /// Approved, complete, in good standing.
    static let success = Color(Palette.success)

    /// Pending, expiring, needs attention but is not yet wrong. The darker
    /// amber: the vivid one cannot carry an icon or a word.
    static let warning = Color(Palette.warning)

    /// Neutral information — draft, submitted, awaiting someone else.
    static let info = Color(Palette.info)

    /// Not a status. Only sets some Menu icon tiles apart from the blue ones.
    static let violet = Color(Palette.violet)

    /// The pale grounds a status sits on — a tag, an icon tile. Text on them
    /// is always ``foreground``.
    enum Tint {
        static let accent = Color(Palette.accentTint)
        static let success = Color(Palette.successTint)
        static let warning = Color(Palette.warningTint)
        static let danger = Color(Palette.dangerTint)
        static let info = Color(Palette.infoTint)
        static let violet = Color(Palette.violetTint)
    }

    /// Amber that has to be read.
    enum Text {
        static let accent = Color(Palette.accentText)
    }

    // MARK: Surfaces

    /// The page: cool near-white, so a white card on it reads as a card.
    static let background = Color(Palette.ground)

    /// Cards and grouped rows.
    static let card = Color(Palette.card)

    /// The empty part of a bar, a search field, an unselected chip.
    static let track = Color(Palette.track)

    /// The hairline around a card and between rows.
    static let border = Color(Palette.rule)

    /// A text field's border — firmer than ``border``, because a field has to
    /// be found, not just separated.
    static let outline = Color(Palette.outline)

    // MARK: Splash and welcome

    /// The top of the skyline's sky — behind the artwork while it loads, and
    /// the launch screen's colour.
    static let sky = Color(Palette.sky)

    /// The tagline over the artwork.
    static let tagline = Color(Palette.tagline)

    // MARK: Ink

    static let foreground = Color(Palette.ink)
    static let mutedForeground = Color(Palette.inkMuted)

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
    }

    /// The opacity ladder, for text only. Tinted fills and borders are
    /// palette tokens (``Tint``, ``border``) rather than a colour at a
    /// percentage, so their contrast can be measured.
    enum Opacity {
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

    /// Corner radii, by what is being rounded — Android's shape scale.
    ///
    /// Pills (status tags, the avatar) are capsules and circles, not a radius.
    enum Radius {
        /// Icon tiles.
        static let tile: CGFloat = 10
        /// Text fields and buttons.
        static let control: CGFloat = 12
        /// Cards.
        static let card: CGFloat = 16
        /// Sheets and dialogs.
        static let sheet: CGFloat = 20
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

    /// A palette swatch, resolved per appearance.
    init(_ swatch: Swatch) {
        self.init(light: swatch.light, dark: swatch.dark)
    }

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

// MARK: - echno-web, retiring

/// echno-web's brand-panel tokens, still drawn by the sign-in screen's
/// ``BrandPanel``. They go when that panel is replaced by Android's welcome
/// screen; nothing new should use them.
extension Echno {
    static let panel = Color(rgb: Palette.near_black)
    static let authField = Color(light: Palette.authFieldLight, dark: Palette.near_black)
    static let brandGlow = Color(rgb: 0xEA580C)
    static let brandGradient = [
        Color(light: Palette.brandGradientStartLight, dark: Palette.brandGradientStartDark),
        Color(light: Palette.brandGradientEndLight, dark: Palette.brandGradientEndDark)
    ]

    enum OnPanel {
        static let primary = Color(rgb: Palette.onPanelPrimary)
        static let secondary = Color(rgb: Palette.onPanelSecondary)
        static let tertiary = Color(rgb: Palette.onPanelTertiary)
        static let faint = Color(rgb: Palette.onPanelFaint)
    }
}

extension Echno.Text {
    static let brand = Color(light: Palette.brandTextLight, dark: Palette.brandTextDark)
}

extension Echno.Opacity {
    static let faint = 0.10
    static let subtle = 0.15
    static let soft = 0.20
    static let medium = 0.25
    static let strong = 0.30
}

extension Echno.Radius {
    static let md: CGFloat = 8
}

extension Echno.Size {
    static let glowBlur: CGFloat = 40
}
