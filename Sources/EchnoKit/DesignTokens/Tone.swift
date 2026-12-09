import Foundation

/// What a tag, an icon tile or a menu row says about its item, by colour.
///
/// echno-android's `TagTone` and `MenuTone` in one set: a pale ``tint`` to sit
/// on and a stronger ``mark`` (a status dot, a tile's glyph) drawn on it. The
/// word beside the colour carries the meaning; the tone only backs it up, so
/// text on a tint is always ``Palette/ink``.
///
/// Here rather than in the app so `ToneTests` can hold every tone's pair to
/// WCAG: a tone added with a mark too faint for its tint fails the suite.
public enum Tone: CaseIterable, Sendable {
    /// A plain label: a skill, "Inactive". No status.
    case neutral
    /// The app's own navy, for a place that is not a status.
    case navy
    case info
    case success
    case warning
    case danger
    /// Not a status. Only sets some Menu tiles apart from the blue ones.
    case violet

    /// The pale ground.
    public var tint: Swatch {
        switch self {
        case .neutral: Palette.track
        case .navy: Palette.actionTint
        case .info: Palette.infoTint
        case .success: Palette.successTint
        case .warning: Palette.warningTint
        case .danger: Palette.dangerTint
        case .violet: Palette.violetTint
        }
    }

    /// The dot or glyph on ``tint``.
    public var mark: Swatch {
        switch self {
        case .neutral: Palette.inkMuted
        case .navy: Palette.onActionTint
        case .info: Palette.info
        case .success: Palette.success
        case .warning: Palette.warning
        case .danger: Palette.danger
        case .violet: Palette.violet
        }
    }
}
