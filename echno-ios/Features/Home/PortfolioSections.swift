import SwiftUI
import EchnoKit

/// Home's project figures, top to bottom: which part of the portfolio they
/// cover, the totals, the portfolio's progress, and the first few projects.
/// Or why there are none: loading, or a failure to retry.
///
/// Read from the session's ``EchnoKit/PortfolioStore``, the whole
/// organization, unsearched. The figures are worked out in
/// ``EchnoKit/PortfolioSummary``, where they are tested.
struct PortfolioSections: View {

    @Environment(PortfolioStore.self) private var store
    @Environment(IssueCountStore.self) private var issues
    @Environment(\.selectTab) private var selectTab

    /// Which list the picker sheet offers, while it is open.
    @State private var picking: ScopePicker.Mode?

    /// How many projects the overview lists before View All.
    private static let overviewLength = 3

    var body: some View {
        if let portfolio = store.portfolio, let summary = store.summary {
            VStack(alignment: .leading, spacing: Echno.Space.lg) {
                ScopeSelector(scope: store.scope, selectAll: { store.select(.all) }, pick: { picking = $0 })
                if store.scope != .all {
                    ScopeBanner(portfolio: portfolio, scope: store.scope, change: { picking = $0 })
                }
                // Reloading figures already shown.
                if store.isLoading {
                    UpdatingIndicator()
                }
                StatCards(summary: summary, issues: issues.counts(for: store.scope))
                if portfolio.isPartial, store.scope == .all {
                    Text("Figures cover the newest \(portfolio.projects.count) of \(portfolio.totalCount) projects.")
                        .font(.footnote)
                        .foregroundStyle(Echno.mutedForeground)
                }
                ProgressCard(summary: summary)
                ProjectsOverview(
                    projects: Array(summary.overview.prefix(Self.overviewLength)),
                    viewAll: { selectTab(.projects) }
                )
            }
            .sheet(item: $picking) { mode in
                ScopePicker(mode: mode, portfolio: portfolio, selected: store.scope) { scope in
                    store.select(scope)
                    picking = nil
                }
            }
        } else if let error = store.error {
            ErrorState(
                title: "Couldn't Load Your Projects",
                message: (error as? LocalizedError)?.errorDescription
                    ?? "Echno could not be reached. Check your connection and try again."
            ) {
                Task { await store.reload() }
            }
        } else {
            LoadingState()
                .frame(minHeight: 220)
        }
    }
}

// MARK: - Scope

/// All Projects, By Project, By Site. All Projects applies at once; the other
/// two open the picker, again to change the choice. Read by VoiceOver as one
/// group, with the chosen option marked selected.
private struct ScopeSelector: View {
    let scope: PortfolioScope
    let selectAll: () -> Void
    let pick: (ScopePicker.Mode) -> Void

    var body: some View {
        HStack(spacing: Echno.Space.xs) {
            option("All Projects", systemImage: MainTab.projects.symbol, selected: scope == .all, action: selectAll)
            option("By Project", systemImage: "building.2", selected: scope.isProject) { pick(.project) }
            option("By Site", systemImage: "mappin.and.ellipse", selected: scope.isSite) { pick(.site) }
        }
        .padding(3)
        .echnoCard(cornerRadius: Echno.Radius.control)
        .accessibilityElement(children: .contain)
    }

    private func option(_ title: String, systemImage: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // The icon gives way first when the words need the room.
            ViewThatFits(in: .horizontal) {
                Label(title, systemImage: systemImage)
                Text(title)
            }
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .foregroundStyle(selected ? Echno.onPrimary : Echno.foreground)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(selected ? Echno.primary : .clear, in: RoundedRectangle(cornerRadius: 9))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// "Showing Tower B", with Change to choose another project or site.
private struct ScopeBanner: View {
    let portfolio: Portfolio
    let scope: PortfolioScope
    let change: (ScopePicker.Mode) -> Void

    var body: some View {
        if let (mode, symbol, name) = described {
            HStack(spacing: Echno.Space.sm) {
                Image(systemName: symbol)
                    .foregroundStyle(Echno.primary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Showing")
                        .font(.caption)
                        .foregroundStyle(Echno.mutedForeground)
                    Text(name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Echno.foreground)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                Button("Change") { change(mode) }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Echno.primary)
            }
            .padding(.horizontal, Echno.Space.md)
            .padding(.vertical, Echno.Space.sm)
            .background(Echno.primaryTint, in: RoundedRectangle(cornerRadius: Echno.Radius.control))
        }
    }

    private var described: (ScopePicker.Mode, String, String)? {
        switch scope {
        case .all:
            nil
        case .project:
            portfolio.projects(in: scope).first.map { (.project, "building.2", $0.name) }
        case .site(let key):
            portfolio.sites.first { $0.key == key }.map { (.site, "mappin.and.ellipse", $0.name) }
        }
    }
}

/// The list to choose a project or a worksite from, with a search, the
/// current choice ticked. Choosing one applies it and closes the sheet.
private struct ScopePicker: View {
    enum Mode: String, Identifiable {
        case project, site
        var id: String { rawValue }
    }

    let mode: Mode
    let portfolio: Portfolio
    let selected: PortfolioScope
    let choose: (PortfolioScope) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    var body: some View {
        NavigationStack {
            Group {
                if isEmpty {
                    EmptyState(title: mode == .project ? "No Projects Yet" : "No Worksites Yet", message: emptyMessage)
                        .frame(maxHeight: .infinity, alignment: .top)
                } else {
                    List {
                        switch mode {
                        case .project:
                            ForEach(matchingProjects) { project in
                                row(
                                    title: project.name,
                                    detail: project.place,
                                    scope: .project(project.id)
                                )
                            }
                        case .site:
                            ForEach(matchingSites) { site in
                                row(
                                    title: site.name,
                                    detail: site.projects.count == 1 ? "1 project" : "\(site.projects.count) projects",
                                    scope: .site(site.key)
                                )
                            }
                        }
                    }
                    .searchable(text: $search, prompt: mode == .project ? "Search projects" : "Search worksites")
                }
            }
            .background(Echno.background)
            .navigationTitle(mode == .project ? "Choose a Project" : "Choose a Worksite")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private var isEmpty: Bool {
        mode == .project ? portfolio.projects.isEmpty : portfolio.sites.isEmpty
    }

    private var emptyMessage: String {
        mode == .project
            ? "There are no projects yet."
            : "No project has a site address yet. Add one to a project to see it here."
    }

    private var matchingProjects: [ProjectSummary] {
        let text = search.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return portfolio.projects }
        return portfolio.projects.filter { $0.name.localizedCaseInsensitiveContains(text) }
    }

    private var matchingSites: [Site] {
        let text = search.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return portfolio.sites }
        return portfolio.sites.filter { $0.name.localizedCaseInsensitiveContains(text) }
    }

    private func row(title: String, detail: String?, scope: PortfolioScope) -> some View {
        Button {
            choose(scope)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: Echno.Space.hairline) {
                    Text(title)
                        .foregroundStyle(Echno.foreground)
                    if let detail {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(Echno.mutedForeground)
                    }
                }
                Spacer()
                if scope == selected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Echno.primary)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(scope == selected ? .isSelected : [])
    }
}

private extension PortfolioScope {
    var isProject: Bool { if case .project = self { true } else { false } }
    var isSite: Bool { if case .site = self { true } else { false } }
}

// MARK: - Totals

/// Projects, worksites, workforce and open issues: four across when each card
/// has room for its words, otherwise two by two. The cards in a row are the
/// same height, so their chips line up.
private struct StatCards: View {
    let summary: PortfolioSummary
    /// The open and blocked issues in the same scope; `nil` until counted,
    /// or when they could not be.
    let issues: IssueCounts?

    @State private var width: CGFloat = 0

    /// The narrowest a card can be with four across, scaled with the text.
    @ScaledMetric(relativeTo: .body) private var minimumCardWidth: CGFloat = 82

    private static let gap = Echno.Space.sm

    private var across: Int {
        (width - Self.gap * 3) / 4 >= minimumCardWidth ? 4 : 2
    }

    var body: some View {
        let cards = self.cards
        Grid(horizontalSpacing: Self.gap, verticalSpacing: Self.gap) {
            ForEach(Array(stride(from: 0, to: cards.count, by: across)), id: \.self) { start in
                GridRow {
                    ForEach(start..<min(start + across, cards.count), id: \.self) { index in
                        StatCard(card: cards[index])
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    private var cards: [StatCard.Model] {
        [
            .init(
                systemImage: MainTab.projects.symbol, tone: .info, ground: .info,
                figure: summary.projectCount, label: "Projects",
                chip: .good("\(summary.activeCount) Active")
            ),
            .init(
                systemImage: "mappin.and.ellipse", tone: .success, ground: .success,
                figure: summary.siteCount, label: "Worksites",
                chip: summary.cityCount > 0
                    ? .good(summary.cityCount == 1 ? "1 city" : "\(summary.cityCount) Cities")
                    : nil
            ),
            .init(
                systemImage: "person.2", tone: .info, ground: .violet,
                figure: summary.teamCount > 0 ? summary.teamMemberCount : nil, label: "Workforce",
                chip: summary.teamCount > 0
                    ? .good(summary.teamCount == 1 ? "1 team" : "\(summary.teamCount) Teams")
                    : nil
            ),
            // How many of them are blocked, red when any are. No chip while
            // the count is unknown: a dash says enough.
            .init(
                systemImage: "exclamationmark.triangle", tone: .danger, ground: .warning,
                figure: issues?.open, label: "Open Issues",
                chip: issues.map { $0.blocked > 0 ? .bad("\($0.blocked) Blocked") : .good("0 Blocked") }
            ),
        ]
    }
}

/// One figure on a pale tint with a faint edge of its colour: the icon, the
/// number (a dash while it is not known), what it counts, and a chip at the
/// bottom, level across the row. A fact, not a change: the backend keeps no
/// history to compare with.
private struct StatCard: View {

    struct Model {
        enum Chip {
            /// Green: a fact in good standing.
            case good(String)
            /// Red: something needing attention.
            case bad(String)
            /// Grey: no figure to give.
            case plain(String)
        }

        let systemImage: String
        /// The icon's colour.
        let tone: Tone
        /// The card's ground.
        let ground: Tone
        let figure: Int?
        let label: String
        let chip: Chip?
    }

    let card: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: card.systemImage)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(Color(card.tone.mark))
                .frame(height: 24)
                .accessibilityHidden(true)
                .padding(.bottom, 6)
            Group {
                if let figure = card.figure {
                    Text(figure, format: .number)
                        .foregroundStyle(Echno.foreground)
                } else {
                    Text("–")
                        .foregroundStyle(Echno.mutedForeground)
                }
            }
            .font(.title3.weight(.bold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            Text(card.label)
                .font(.caption)
                .foregroundStyle(Echno.mutedForeground)
                .lineLimit(2)
            Spacer(minLength: 6)
            if let chip = card.chip {
                ChipLabel(chip: chip)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(card.ground.tint), in: RoundedRectangle(cornerRadius: Echno.Radius.tile))
        .overlay(
            RoundedRectangle(cornerRadius: Echno.Radius.tile)
                .stroke(Color(card.tone.mark).opacity(0.14), lineWidth: Echno.Size.hairline)
        )
        .accessibilityElement(children: .combine)
    }
}

/// The small pill at the bottom of a figure card.
private struct ChipLabel: View {
    let chip: StatCard.Model.Chip

    var body: some View {
        let (text, ink, ground): (String, Color, Color) = switch chip {
        case .good(let text): (text, Color(Tone.success.mark), Color(Tone.success.tint))
        case .bad(let text): (text, Color(Tone.danger.mark), Color(Tone.danger.tint))
        case .plain(let text): (text, Echno.mutedForeground, Echno.track)
        }
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundStyle(ink)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(ground, in: Capsule())
    }
}

// MARK: - Progress

/// The portfolio's average completion: the figure, a navy bar, and under them
/// Planned, Actual and Variance. The backend keeps no planned baseline, so
/// Planned and Variance say Coming Soon.
private struct ProgressCard: View {
    let summary: PortfolioSummary

    private var percent: String {
        summary.averageProgress.map { "\($0)%" } ?? "–"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Echno.Space.md) {
            SectionHeader(title: "Portfolio Progress")
            HStack(spacing: Echno.Space.lg) {
                VStack(alignment: .leading, spacing: Echno.Space.hairline) {
                    Text(percent)
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(Echno.foreground)
                    Text(basis)
                        .font(.footnote)
                        .foregroundStyle(Echno.mutedForeground)
                }
                .accessibilityElement(children: .combine)
                Bar(fraction: Double(summary.averageProgress ?? 0) / 100, color: Echno.primary)
                    .accessibilityHidden(true)
            }
            Divider()
            HStack(spacing: 0) {
                figure("Planned") { ComingSoonTag() }
                Divider()
                figure("Actual") {
                    Text(percent).font(.subheadline.weight(.semibold)).foregroundStyle(Echno.foreground)
                }
                Divider()
                figure("Variance") { ComingSoonTag() }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Echno.Space.lg)
        .echnoCard()
    }

    private var basis: String {
        guard summary.averageProgress != nil else { return "No progress recorded yet" }
        return summary.averagedProjectCount == 1
            ? "Across 1 project"
            : "Across \(summary.averagedProjectCount) projects"
    }

    private func figure(_ label: String, @ViewBuilder value: () -> some View) -> some View {
        VStack(spacing: Echno.Space.xs) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Echno.mutedForeground)
            value()
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// A small grey "Coming Soon" pill, for a figure the backend cannot give yet.
private struct ComingSoonTag: View {
    var body: some View {
        Text("Coming Soon")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Echno.mutedForeground)
            .padding(.horizontal, Echno.Space.sm)
            .padding(.vertical, Echno.Space.hairline)
            .background(Echno.track, in: Capsule())
    }
}

/// A thick rounded bar on the grey track, filled to `fraction`.
private struct Bar: View {
    let fraction: Double
    let color: Color
    var height: CGFloat = 10

    var body: some View {
        Capsule()
            .fill(Echno.track)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(color)
                        .frame(width: proxy.size.width * min(max(fraction, 0), 1))
                }
            }
            .frame(height: height)
    }
}

// MARK: - Overview

/// The first few projects, work under way first, in one card, with View All
/// leading to the Projects tab. Projects do not open yet.
private struct ProjectsOverview: View {
    let projects: [ProjectSummary]
    let viewAll: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Echno.Space.sm) {
            HStack {
                SectionHeader(title: "Projects Overview")
                Button("View All", action: viewAll)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Echno.primary)
                    .accessibilityLabel("View All Projects")
            }
            if projects.isEmpty {
                Text("No projects yet. Projects in this organization will appear here.")
                    .font(.subheadline)
                    .foregroundStyle(Echno.mutedForeground)
                    .padding(Echno.Space.lg)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .echnoCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(projects.enumerated()), id: \.element.id) { index, project in
                        if index > 0 { Divider().padding(.leading, Echno.Space.lg) }
                        OverviewRow(project: project)
                    }
                }
                .echnoCard()
            }
        }
    }
}

/// A project in the overview: a tile, its name, where it is and its
/// workforce, and its progress as a green bar and a figure.
private struct OverviewRow: View {
    let project: ProjectSummary

    private var percent: Int { Int((project.completedFraction * 100).rounded()) }

    private var detail: String? {
        let workforce = project.memberCount > 0 ? "\(project.memberCount) workforce" : nil
        let parts = [project.place, workforce].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: Echno.Space.md) {
            IconTile(systemImage: "building.2", tone: project.status.tone, size: 40)
            VStack(alignment: .leading, spacing: Echno.Space.xs) {
                Text(project.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Echno.foreground)
                    .lineLimit(2)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Echno.mutedForeground)
                }
                HStack(spacing: Echno.Space.sm) {
                    Bar(fraction: project.completedFraction, color: Echno.success, height: 6)
                    Text("\(percent)%")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Echno.foreground)
                }
            }
        }
        .padding(Echno.Space.md)
        .accessibilityElement(children: .combine)
    }
}
