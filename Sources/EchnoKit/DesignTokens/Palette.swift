import Foundation

/// One colour, resolved per appearance.
///
/// A pair rather than two loose constants so a test can hold *both* halves of
/// every role to the same rule in one table — a light value measured and its
/// dark twin forgotten is how a dark-mode legibility bug ships.
public struct Swatch: Sendable, Equatable {
    public let light: UInt32
    public let dark: UInt32

    public init(light: UInt32, dark: UInt32) {
        self.light = light
        self.dark = dark
    }
}

/// The raw colour values the app's theme is built from.
///
/// ## Where the values come from
///
/// echno-android's "Clear Site" theme (`core/designsystem/theme/Color.kt`): navy
/// ink and actions on a cool, near-white ground, white cards set off by a
/// hairline, amber kept for progress and the section in view. The two mobile
/// apps share one look, so when a value changes there, change it here — the
/// names follow Android's roles, not its constant names.
///
/// ## Why these live in `EchnoKit` rather than beside the `Color`s
///
/// A colour used for text has to meet WCAG's 4.5:1 contrast against its
/// backdrop, and one used for a bar or an icon has to meet 3:1. Those are
/// arithmetic facts about the values, so they can be *tested* — but only where
/// `swift test` can reach them, and the app target has no test bundle.
///
/// So the numbers live here and `Theme.swift` binds them to SwiftUI colours.
/// `Theme.swift` remains the one file to read to understand the theme; this is
/// the data underneath it, kept honest by ``contrastRatio(_:_:)``.
public enum Palette {

    // MARK: Surfaces

    /// The page. Cool near-white, so a white card on it reads as a card.
    public static let ground = Swatch(light: 0xF5F7FB, dark: 0x0B1424)

    /// Cards and grouped rows.
    public static let card = Swatch(light: 0xFFFFFF, dark: 0x121E31)

    /// The empty part of a bar, a search field, an unselected chip.
    public static let track = Swatch(light: 0xEDF1F7, dark: 0x1A2940)

    /// The hairline around a card and between rows.
    public static let rule = Swatch(light: 0xE3E8F0, dark: 0x233349)

    /// A text field's border — firmer than ``rule``, because a field has to be
    /// found, not just separated.
    public static let outline = Swatch(light: 0xC6CFDC, dark: 0x3A4C66)

    // MARK: Ink

    public static let ink = Swatch(light: 0x0F1D33, dark: 0xEEF2F8)
    public static let inkMuted = Swatch(light: 0x56647B, dark: 0xA6B2C5)

    // MARK: Action

    /// Navy. Buttons, links, the selected tab, the app tint.
    public static let action = Swatch(light: 0x13294B, dark: 0xB7CBF0)

    /// Text and icons on ``action``.
    public static let onAction = Swatch(light: 0xFFFFFF, dark: 0x0B1424)

    /// The pale navy behind an avatar, an icon tile, a quieter action.
    public static let actionTint = Swatch(light: 0xE6EEFA, dark: 0x203659)

    /// Text and icons on ``actionTint``.
    public static let onActionTint = Swatch(light: 0x13294B, dark: 0xD5E2F8)

    /// The logo's navy, for the wordmark. Light ink in dark appearance, as on
    /// Android, where the navy would vanish.
    public static let brand = Swatch(light: 0x183867, dark: 0xEEF2F8)

    // MARK: Accent

    /// Amber. Progress and the section in view — **never a button, and never
    /// text or a thin icon in light appearance**: it is 2.21:1 on white. Use
    /// ``accentText`` when amber has to be read.
    public static let accent = Swatch(light: 0xE3A23F, dark: 0xF0AE4C)
    public static let accentText = Swatch(light: 0x8A5300, dark: 0xF0AE4C)
    public static let accentTint = Swatch(light: 0xFDF1DD, dark: 0x3B2B12)

    // MARK: Status
    //
    // Each a strong colour (a dot, an icon, a line of text) with a pale tint to
    // sit on. Status *text* on a tint is always ``ink``: the word carries the
    // meaning and the colour backs it up.

    public static let success = Swatch(light: 0x15803D, dark: 0x72D19B)
    public static let successTint = Swatch(light: 0xE5F5EA, dark: 0x15301F)
    public static let danger = Swatch(light: 0xC62B1F, dark: 0xFFB4AB)
    public static let dangerTint = Swatch(light: 0xFDEBE9, dark: 0x3D1B18)
    public static let info = Swatch(light: 0x2160D8, dark: 0xA3BFFA)
    public static let infoTint = Swatch(light: 0xE7EFFD, dark: 0x1B2C4E)

    /// Warning is amber, so it borrows the accent's text shade for anything
    /// drawn on its own: the vivid amber cannot carry an icon on its tint.
    public static let warning = accentText
    public static let warningTint = accentTint

    /// Not a status. Only sets some Menu icon tiles apart from the blue ones.
    public static let violet = Swatch(light: 0x4F46BA, dark: 0xB9B4F7)
    public static let violetTint = Swatch(light: 0xECEBFB, dark: 0x27244D)

    // MARK: Splash and welcome

    /// The top of the skyline artwork's sky. The launch screen is this flat
    /// colour, so the first frame of a cold start is already the sky the
    /// splash then paints over it.
    public static let sky = Swatch(light: 0xF4FBFE, dark: 0x0F1F30)

    /// The tagline over the artwork: the logo's navy on the light sky, and a
    /// light grey on the dark one, where the navy would vanish. Android's
    /// `SplashTaglineLight` / `SplashTaglineDark`.
    public static let tagline = Swatch(light: 0x183867, dark: 0xC5CBD3)

    // MARK: Illustration

    /// The line of the crane drawn on empty states. The logo's navy in light
    /// appearance and a pale blue in dark, as on Android
    /// (`illustration_line`). Its sun is ``accent``.
    public static let illustrationLine = Swatch(light: 0x183867, dark: 0x9DB6E0)

    // MARK: Contrast

    /// Composites `colour` over `background` at `alpha`, as a view does when it
    /// fills a shape with a translucent colour.
    ///
    /// Exists so a test can derive the ground a label actually sits on rather
    /// than pinning a hand-computed value that keeps passing after its inputs
    /// move.
    public static func blend(_ colour: UInt32, over background: UInt32, alpha: Double) -> UInt32 {
        var result: UInt32 = 0
        for shift in stride(from: 16, through: 0, by: -8) {
            let f = Double((colour >> UInt32(shift)) & 0xFF)
            let b = Double((background >> UInt32(shift)) & 0xFF)
            let mixed = UInt32((f * alpha + b * (1 - alpha)).rounded())
            result |= mixed << UInt32(shift)
        }
        return result
    }

    /// WCAG 2.1 relative luminance.
    public static func relativeLuminance(_ colour: UInt32) -> Double {
        let channels = [16, 8, 0].map { Double((colour >> UInt32($0)) & 0xFF) / 255 }
        let linear = channels.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }

    /// WCAG 2.1 contrast ratio, from 1 to 21, in either order.
    public static func contrastRatio(_ a: UInt32, _ b: UInt32) -> Double {
        let (first, second) = (relativeLuminance(a), relativeLuminance(b))
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }
}
