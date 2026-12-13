import SwiftUI
import EchnoKit

/// Home's project figures, top to bottom: the totals, the portfolio's
/// progress, and the first few projects. Or why there are none: loading, or a
/// failure to retry.
///
/// Read from the session's ``EchnoKit/PortfolioStore``, the whole
/// organization, unsearched. The figures are worked out in
/// ``EchnoKit/PortfolioSummary``, where they are tested.
struct PortfolioSections: View {

    @Environment(PortfolioStore.self) private var store
    @Environment(\.selectTab) private var selectTab

    /// How many projects the overview lists before View All.
    private static let overviewLength = 3

    var body: some View {
        if let portfolio = store.portfolio {
            let summary = portfolio.summary
            VStack(alignment: .leading, spacing: Echno.Space.lg) {
                // Reloading figures already shown.
                if store.isLoading {
                    UpdatingIndicator()
                }
                StatCards(summary: summary)
                if portfolio.isPartial {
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

// MARK: - Totals

/// Projects, worksites and workforce: two across on a phone, three when there
/// is room.
private struct StatCards: View {
    let summary: PortfolioSummary

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 150), spacing: Echno.Space.sm)],
            spacing: Echno.Space.sm
        ) {
            StatCard(
                systemImage: MainTab.projects.symbol, tone: .info,
                figure: summary.projectCount, label: "Projects",
                fact: "\(summary.activeCount) active"
            )
            StatCard(
                systemImage: "mappin.and.ellipse", tone: .success,
                figure: summary.siteCount, label: "Worksites",
                fact: summary.cityCount > 0
                    ? (summary.cityCount == 1 ? "1 city" : "\(summary.cityCount) cities")
                    : nil
            )
            StatCard(
                systemImage: "person.2", tone: .violet,
                figure: summary.teamMemberCount, label: "Workforce",
                fact: summary.teamCount > 0
                    ? (summary.teamCount == 1 ? "1 team" : "\(summary.teamCount) teams")
                    : nil
            )
        }
    }
}

/// One figure: its icon, the number, what it counts, and a fact that goes
/// with it. A fact, not a change: the backend keeps no history to compare
/// with.
private struct StatCard: View {
    let systemImage: String
    let tone: Tone
    let figure: Int
    let label: String
    let fact: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Echno.Space.sm) {
            IconTile(systemImage: systemImage, tone: tone, size: 36)
            VStack(alignment: .leading, spacing: Echno.Space.hairline) {
                Text(figure, format: .number)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Echno.foreground)
                Text(label)
                    .font(.subheadline)
                    .foregroundStyle(Echno.mutedForeground)
            }
            if let fact {
                Text(fact)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Echno.foreground)
                    .padding(.horizontal, Echno.Space.sm)
                    .padding(.vertical, Echno.Space.hairline)
                    .background(Color(tone.tint), in: Capsule())
            }
        }
        .padding(Echno.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .echnoCard()
        .accessibilityElement(children: .combine)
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
