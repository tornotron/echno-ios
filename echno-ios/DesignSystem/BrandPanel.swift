import SwiftUI

/// The dark brand artwork that fronts the auth screens.
///
/// This is echno-web's left-hand register panel: a near-black field, a faint
/// amber blueprint grid, two soft amber glows, the headline, and the product
/// highlights. It carries the same brand cues, laid out for the space it gets.
///
/// It adapts rather than shrinking. On iPad, and on iPhone in landscape, it
/// takes a column beside the form and shows everything. On a compact iPhone it
/// becomes a short header — headline and wordmark only — because four feature
/// rows above a ten-field form is a scroll, not a welcome.
struct BrandPanel: View {

    enum Layout {
        /// Full column: wordmark, badge, headline, highlights, trust line.
        case full
        /// Compact header: wordmark and headline only.
        case header
    }

    var layout: Layout = .full

    var body: some View {
        content
    }

    // MARK: Artwork

    /// Two blurred amber radials, matching the web panel's corner glows.
    fileprivate static func glows() -> some View {
        GeometryReader { proxy in
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Echno.brand.opacity(Echno.Opacity.strong), .clear],
                            center: .center,
                            startRadius: 0,
                            endRadius: proxy.size.width * 0.55
                        )
                    )
                    .frame(width: proxy.size.width * 1.1)
                    .position(x: 0, y: 0)

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Echno.brandGlow.opacity(Echno.Opacity.soft), .clear],
                            center: .center,
                            startRadius: 0,
                            endRadius: proxy.size.width * 0.45
                        )
                    )
                    .frame(width: proxy.size.width * 0.9)
                    .position(x: proxy.size.width, y: proxy.size.height)
            }
            .blur(radius: Echno.Size.glowBlur)
        }
        .allowsHitTesting(false)
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        switch layout {
        case .full:
            // Fills its column, pushing the wordmark to the top and the trust
            // line to the bottom the way the web panel does.
            VStack(alignment: .leading, spacing: 0) {
                wordmark
                Spacer(minLength: Echno.Space.section)
                VStack(alignment: .leading, spacing: Echno.Space.xl) {
                    tagline
                    headline
                    highlights
                }
                Spacer(minLength: Echno.Space.section)
                trustLine
            }
            .padding(Echno.Space.screen)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

        case .header:
            // Hugs its content. Given a flexible height it would stretch and
            // strand the headline in the middle of an empty field.
            VStack(alignment: .leading, spacing: Echno.Space.xl) {
                wordmark
                headline
            }
            .padding(.horizontal, Echno.Space.xxl)
            .padding(.top, Echno.Space.xl)
            .padding(.bottom, Echno.Space.section)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Shared with the splash — see ``EchnoWordmark``.
    private var wordmark: some View { EchnoWordmark(layout: .inline(tile: 44)) }

    private var tagline: some View {
        HStack(spacing: Echno.Space.sm) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 11, weight: .semibold))
            Text("Construction-First Platform")
                .font(.footnote.weight(.medium))
        }
        // The text token, not the vivid fill: on the light field the fill is
        // 2.64:1, which is fine behind the capsule and unreadable as the label
        // inside it.
        .foregroundStyle(Echno.Text.brand)
        .padding(.horizontal, Echno.Space.md)
        .padding(.vertical, Echno.Space.sm)
        .background(Echno.brand.opacity(Echno.Opacity.faint), in: Capsule())
        .overlay(Capsule().stroke(Echno.brand.opacity(Echno.Opacity.medium), lineWidth: Echno.Size.hairline))
    }

    private var headline: some View {
        VStack(alignment: .leading, spacing: Echno.Space.md) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Build Smarter,")
                    .foregroundStyle(Echno.foreground)
                Text("Manage Better.")
                    .foregroundStyle(
                        LinearGradient(
                            colors: Echno.brandGradient,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
            // Semantic styles rather than fixed point sizes: at accessibility
            // text sizes a fixed headline stays put while the body around it
            // grows, which inverts the hierarchy it exists to establish.
            .font((layout == .full ? Font.largeTitle : Font.title).weight(.black))
            .tracking(-0.8)
            .lineLimit(2)
            .minimumScaleFactor(0.6)

            if layout == .full {
                Text(
                    "One platform for attendance, workforce, projects, "
                    + "inventory, and billing — built for the construction industry."
                )
                .font(.callout)
                .foregroundStyle(Echno.OnPanel.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var highlights: some View {
        VStack(alignment: .leading, spacing: Echno.Space.lg) {
            ForEach(Highlight.all) { item in
                HStack(alignment: .top, spacing: Echno.Space.md) {
                    Image(systemName: item.symbol)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Echno.brand)
                        .frame(width: 32, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: Echno.Radius.md)
                                .fill(Echno.brand.opacity(Echno.Opacity.faint))
                                .stroke(Echno.brand.opacity(Echno.Opacity.soft), lineWidth: Echno.Size.hairline)
                        )
                    VStack(alignment: .leading, spacing: Echno.Space.hairline) {
                        Text(item.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Echno.OnPanel.primary)
                        Text(item.detail)
                            .font(.caption)
                            .foregroundStyle(Echno.OnPanel.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var trustLine: some View {
        HStack(spacing: Echno.Space.md) {
            Image(systemName: "checkmark.shield")
                .font(.caption)
            Text("Enterprise-grade security · GDPR compliant · 99.9% uptime SLA")
                .font(.caption2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Echno.OnPanel.faint)
    }
}

/// The four product highlights from echno-web's register panel, with lucide
/// icons swapped for their closest SF Symbol.
private struct Highlight: Identifiable {
    let id = UUID()
    let symbol: String
    let title: String
    let detail: String

    static let all = [
        Highlight(
            symbol: "clock",                      // lucide: Clock
            title: "Attendance Tracking",
            detail: "GPS-verified check-ins across every site"
        ),
        Highlight(
            symbol: "person.2",                   // lucide: Users
            title: "Team Management",
            detail: "Roles, hierarchies, and shift scheduling"
        ),
        Highlight(
            symbol: "building.2",                 // lucide: Building2
            title: "Multi-Site Support",
            detail: "Manage all projects from one dashboard"
        ),
        Highlight(
            symbol: "chart.bar",                  // lucide: BarChart3
            title: "Live Analytics",
            detail: "Real-time reports and custom dashboards"
        )
    ]
}

/// The dark brand field: panel colour, blueprint grid and amber glows.
///
/// Separate from ``BrandPanel`` so it can ignore the safe area and bleed under
/// the status bar while the panel's text stays inside it. Bleeding the *content*
/// too is what put the wordmark on top of the clock.
struct BrandBackground: View {

    @Environment(\.colorScheme) private var scheme

    private var isDark: Bool { scheme == .dark }

    var body: some View {
        ZStack {
            Echno.authField

            BlueprintGrid()
                .stroke(
                    Echno.brand.opacity(Echno.Opacity.medium),
                    lineWidth: Echno.Size.hairline
                )
                // The grid is drawn in amber either way, but a line that reads
                // as a whisper on near-black is a smear on near-white. It is
                // texture, not content, so it loses most of its weight rather
                // than changing colour.
                .opacity(isDark ? Echno.Opacity.subtle : Echno.Opacity.subtle * 0.45)

            // Likewise the glows: two amber radials that give a dark field
            // depth turn it dingy on a light one.
            BrandPanel.glows()
                .opacity(isDark ? 1 : 0.35)
        }
        .ignoresSafeArea()
    }
}

/// The dark half of a wide auth layout.
///
/// Two pieces, because they live at different depths. This is the paint: it
/// sits behind the scrolling content in the root stack, which is the only place
/// it can reach the screen edges. The content inside the scroll view is
/// inset by the safe area, so a background attached there stops short of the
/// home indicator and leaves a pale strip along the bottom — which is exactly
/// what it did first.
///
/// It stays dark in every appearance. echno-web draws the same line: its panel
/// is `bg-zinc-950` with no `dark:` variant, while the form beside it is
/// `bg-stone-50 dark:bg-zinc-950`. The panel is artwork rather than chrome —
/// the blueprint grid and the amber glows are a dark-field composition, and a
/// light version of them is a different design, not the same one lightened.
struct BrandArtworkField: View {

    /// Matches the leading column of ``SignInView``'s wide layout.
    var fraction: CGFloat = 0.5

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Echno.panel
                BlueprintGrid()
                    .stroke(
                        Echno.brand.opacity(Echno.Opacity.medium),
                        lineWidth: Echno.Size.hairline
                    )
                    .opacity(Echno.Opacity.subtle)
                BrandPanel.glows()
            }
            .frame(width: proxy.size.width * fraction)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .ignoresSafeArea()
    }
}

/// The content of that column.
///
/// Forcing the scheme rather than swapping tokens is what keeps the always-dark
/// surface cheap: every adaptive colour inside resolves to its dark variant,
/// the mark included, so nothing inside has to know it is on a fixed surface.
struct BrandArtworkColumn: View {
    var body: some View {
        BrandPanel(layout: .full)
            .environment(\.colorScheme, .dark)
    }
}

/// The blueprint grid behind the panel — 60 pt cells, matching the web panel's
/// `background-size: 60px 60px`.
///
/// `nonisolated` because the target builds with
/// `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, which would otherwise make
/// `path(in:)` main-actor isolated — and `Shape` declares it nonisolated, since
/// SwiftUI evaluates geometry off the main actor. Pure geometry over a `CGRect`
/// touches no main-actor state, so there is nothing here to isolate.
nonisolated private struct BlueprintGrid: Shape {
    var spacing: CGFloat = 60

    func path(in rect: CGRect) -> Path {
        var path = Path()
        var x = rect.minX
        while x <= rect.maxX {
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))
            x += spacing
        }
        var y = rect.minY
        while y <= rect.maxY {
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
            y += spacing
        }
        return path
    }
}

#Preview("Full") {
    ZStack { BrandBackground(); BrandPanel(layout: .full) }
        .frame(width: 420, height: 780)
}

#Preview("Header") {
    ZStack { BrandBackground(); BrandPanel(layout: .header) }
        .frame(height: 240)
}
