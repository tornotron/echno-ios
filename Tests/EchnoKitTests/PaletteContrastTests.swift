import Foundation
import Testing
@testable import EchnoKit

/// WCAG 2.1 AA thresholds.
private let textMinimum = 4.5
private let graphicMinimum = 3.0

/// Both halves of a swatch against both halves of another, so a role is never
/// measured in one appearance and assumed in the other.
private func ratios(_ foreground: Swatch, on background: Swatch) -> (light: Double, dark: Double) {
    (
        Palette.contrastRatio(foreground.light, background.light),
        Palette.contrastRatio(foreground.dark, background.dark)
    )
}

private func format(_ ratio: Double) -> String { String(format: "%.2f", ratio) }

@Suite("Palette contrast")
struct PaletteContrastTests {

    @Test("The contrast formula matches known WCAG values")
    func formulaIsCorrect() {
        // Black on white is 21:1 and a colour on itself is 1:1. Without these
        // the rest of this suite could pass against a formula that is wrong.
        #expect(abs(Palette.contrastRatio(0x000000, 0xFFFFFF) - 21) < 0.01)
        #expect(abs(Palette.contrastRatio(0x777777, 0x777777) - 1) < 0.01)
        // Published reference: #767676 is the lightest grey that clears 4.5:1
        // on white, and is the canonical WCAG boundary example.
        #expect(Palette.contrastRatio(0x767676, 0xFFFFFF) >= 4.5)
        #expect(Palette.contrastRatio(0x777777, 0xFFFFFF) < 4.6)
    }

    @Test(
        "Every text colour is legible on the page and on a card",
        arguments: [
            ("ink", Palette.ink),
            ("inkMuted", Palette.inkMuted),
            ("action", Palette.action),
            ("brand", Palette.brand),
            ("accentText", Palette.accentText),
            ("success", Palette.success),
            ("danger", Palette.danger),
            ("info", Palette.info),
            ("warning", Palette.warning),
            ("violet", Palette.violet),
        ])
    func textOnSurfaces(name: String, colour: Swatch) {
        for (surface, ground) in [("ground", Palette.ground), ("card", Palette.card)] {
            let (light, dark) = ratios(colour, on: ground)
            #expect(light >= textMinimum, "\(name) is \(format(light)):1 on the light \(surface)")
            #expect(dark >= textMinimum, "\(name) is \(format(dark)):1 on the dark \(surface)")
        }
    }

    @Test(
        "Ink reads on every tint a tag or tile can sit on",
        arguments: [
            ("actionTint", Palette.actionTint),
            ("accentTint", Palette.accentTint),
            ("successTint", Palette.successTint),
            ("dangerTint", Palette.dangerTint),
            ("infoTint", Palette.infoTint),
            ("violetTint", Palette.violetTint),
            ("track", Palette.track),
        ])
    func inkOnTints(name: String, tint: Swatch) {
        // A status tag's word is always ink; the tint only backs it up.
        let (light, dark) = ratios(Palette.ink, on: tint)
        #expect(light >= textMinimum, "ink is \(format(light)):1 on light \(name)")
        #expect(dark >= textMinimum, "ink is \(format(dark)):1 on dark \(name)")
    }

    @Test(
        "A status icon is visible on its own tint",
        arguments: [
            ("success", Palette.success, Palette.successTint),
            ("danger", Palette.danger, Palette.dangerTint),
            ("info", Palette.info, Palette.infoTint),
            ("warning", Palette.warning, Palette.warningTint),
            ("violet", Palette.violet, Palette.violetTint),
            ("onActionTint", Palette.onActionTint, Palette.actionTint),
        ])
    func iconsOnTints(name: String, icon: Swatch, tint: Swatch) {
        // The Menu's icon tiles: a glyph is a graphical object, so 3:1.
        let (light, dark) = ratios(icon, on: tint)
        #expect(light >= graphicMinimum, "\(name) icon is \(format(light)):1 on its light tint")
        #expect(dark >= graphicMinimum, "\(name) icon is \(format(dark)):1 on its dark tint")
    }

    @Test("Labels on a primary button and initials on an avatar are legible")
    func labelsOnAction() {
        let button = ratios(Palette.onAction, on: Palette.action)
        #expect(button.light >= textMinimum && button.dark >= textMinimum)
        let avatar = ratios(Palette.onActionTint, on: Palette.actionTint)
        #expect(avatar.light >= textMinimum && avatar.dark >= textMinimum)
    }

    @Test("Vivid amber cannot stand alone in light appearance")
    func amberIsNotEnoughAlone() {
        // The reason warning borrows the accent's text shade, and the reason a
        // progress bar always carries its percentage in words. Android draws a
        // warning icon in this amber on its tint; measured, it is under 2:1.
        #expect(Palette.contrastRatio(Palette.accent.light, Palette.card.light) < graphicMinimum)
        #expect(Palette.contrastRatio(Palette.accent.light, Palette.accentTint.light) < graphicMinimum)
        #expect(Palette.contrastRatio(Palette.accent.light, Palette.track.light) < graphicMinimum)
    }
}

/// Text over the splash and welcome artwork.
///
/// The skyline is a picture, so its colours are not tokens — but the text that
/// sits on it is, and has to be measured against what is actually there.
@Suite("Text over the artwork")
struct ArtworkContrastTests {

    /// The hardest part of the sky the text crosses: sampled from
    /// `SplashBackground` at about two-thirds of the way down, where the dawn
    /// glow is warmest in light and the haze is lightest in dark. Re-measure
    /// if the artwork changes — this is a recorded fact about the picture, not
    /// a value anything renders.
    private let hardestSky = Swatch(light: 0xF2ECE2, dark: 0x2E2E35)

    @Test("The tagline reads over the sky")
    func taglinePasses() {
        let (light, dark) = ratios(Palette.tagline, on: hardestSky)
        #expect(light >= textMinimum, "tagline is \(format(light)):1 on the light sky")
        #expect(dark >= textMinimum, "tagline is \(format(dark)):1 on the dark sky")
    }

    @Test("Headline and body ink read over the sky")
    func inkPasses() {
        for (name, colour) in [("ink", Palette.ink), ("inkMuted", Palette.inkMuted)] {
            let (light, dark) = ratios(colour, on: hardestSky)
            #expect(light >= textMinimum, "\(name) is \(format(light)):1 on the light sky")
            #expect(dark >= textMinimum, "\(name) is \(format(dark)):1 on the dark sky")
        }
    }

    @Test("The launch colour is the top of the sky, so a cold start does not flash")
    func launchMatchesTheSky() {
        // The launch screen is a flat colour shown before the artwork loads.
        // Within 1.1:1 of the sky's first rows it reads as the same field.
        let (light, dark) = ratios(Palette.sky, on: Swatch(light: 0xF4FBFE, dark: 0x0F1F30))
        #expect(light < 1.1 && dark < 1.1)
    }
}

@Suite("Colour blending")
struct BlendTests {

    @Test("The blend is a blend")
    func blendIsCorrect() {
        // Tests derive grounds from this, so a wrong blend would let them pass
        // against the wrong colour. The endpoints and the midpoint are the
        // whole of the arithmetic.
        #expect(Palette.blend(0xFF0000, over: 0x0000FF, alpha: 0) == 0x0000FF)
        #expect(Palette.blend(0xFF0000, over: 0x0000FF, alpha: 1) == 0xFF0000)
        #expect(Palette.blend(0xFFFFFF, over: 0x000000, alpha: 0.5) == 0x808080)
        // Each channel is mixed on its own, not the packed integer.
        #expect(Palette.blend(0xFF0000, over: 0x00FF00, alpha: 0.5) == 0x808000)
    }
}

/// The tones a tag, an icon tile or a menu row can take.
///
/// The colour pairs are measured above; this holds the *mapping* — that each
/// tone picks a pair that works, and that no two tones pick the same one.
@Suite("Tones")
struct ToneTests {

    @Test("A tone's mark is visible on its own tint", arguments: Tone.allCases)
    func markOnTint(tone: Tone) {
        // A status dot or a tile's glyph: graphical objects, so 3:1.
        let (light, dark) = ratios(tone.mark, on: tone.tint)
        #expect(light >= graphicMinimum, "\(tone) mark is \(format(light)):1 on its light tint")
        #expect(dark >= graphicMinimum, "\(tone) mark is \(format(dark)):1 on its dark tint")
    }

    @Test("Ink reads on every tone's tint", arguments: Tone.allCases)
    func inkOnTint(tone: Tone) {
        // A tag's word is always ink, whatever its tone.
        let (light, dark) = ratios(Palette.ink, on: tone.tint)
        #expect(light >= textMinimum, "ink is \(format(light)):1 on light \(tone)")
        #expect(dark >= textMinimum, "ink is \(format(dark)):1 on dark \(tone)")
    }

    @Test("No two tones share a tint")
    func tintsAreDistinct() {
        // Two statuses on the same tint would read as the same status.
        let tints = Tone.allCases.map(\.tint)
        #expect(Set(tints.map(\.light)).count == tints.count)
        #expect(Set(tints.map(\.dark)).count == tints.count)
    }
}

@Suite("Empty-state drawing")
struct IllustrationContrastTests {

    @Test("The crane's line is visible on a card")
    func lineOnCard() {
        // The drawing is decorative and hidden from VoiceOver, but a line drawing
        // too faint to see is just an empty card. Held to the graphic minimum.
        let (light, dark) = ratios(Palette.illustrationLine, on: Palette.card)
        #expect(light >= graphicMinimum, "line is \(format(light)):1 on the light card")
        #expect(dark >= graphicMinimum, "line is \(format(dark)):1 on the dark card")
    }
}
