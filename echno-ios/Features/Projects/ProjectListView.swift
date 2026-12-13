import SwiftUI
import EchnoKit

/// The Projects tab: the organization's projects, newest first, page by page,
/// with a search.
///
/// Reads the session's ``EchnoKit/ProjectStore``, the list Home reads too.
/// Loads when it first appears and whenever the organization changes; the
/// session clears the store on a switch, so the previous organization's
/// projects never show here.
///
/// A project does not open yet: its detail endpoint is untyped in the
/// backend's document, so there is nothing the app can read it into.
struct ProjectListView: View {

    @Environment(ProjectStore.self) private var store
    @Environment(OrganizationStore.self) private var organizations
    @State private var searchText = ""

    /// How many cards before the end the next page is asked for, so it is
    /// usually there before the list runs out.
    private static let loadAhead = 5

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Echno.Space.lg) {
                TopBar(title: "Projects") { AccountButton() }
                SearchField(text: $searchText, prompt: "Search projects")
                // A reload or a search of a list already shown. The first load
                // has its own state in place of the list.
                if store.isLoading, store.hasLoaded {
                    UpdatingIndicator()
                }
                content
            }
            .padding(.horizontal, Echno.Space.xl)
            .padding(.bottom, Echno.Space.xxl)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .background(Echno.background)
        .navigationTitle("Projects")
        .toolbar(.hidden, for: .navigationBar)
        // In a task of its own, which the pull only waits for. SwiftUI cancels
        // the refresh's own task when the screen redraws during it, and the
        // reload makes it redraw; the cancelled request then read as "Couldn't
        // refresh the projects".
        .refreshable { await Task { await store.reload() }.value }
        // Keyed on the organization: a switch clears the store, and this asks
        // for the new organization's first page.
        .task(id: organizations.selected?.id) { await store.load() }
        // A short pause after typing, so each keystroke is not a request.
        .task(id: searchText) {
            guard searchText.trimmingCharacters(in: .whitespacesAndNewlines) != store.query else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await store.search(searchText)
        }
    }

    @ViewBuilder
    private var content: some View {
        if store.projects.isEmpty {
            if store.isLoading || (!store.hasLoaded && store.error == nil) {
                LoadingState()
                    .frame(minHeight: 240)
            } else if let error = store.error {
                ErrorState(
                    title: "Couldn't Load the Projects",
                    message: (error as? LocalizedError)?.errorDescription
                        ?? "Echno could not be reached. Check your connection and try again."
                ) {
                    Task { await store.reload() }
                }
            } else if !store.query.isEmpty {
                EmptyState(title: "No Matching Projects", message: "No project matches “\(store.query)”.")
            } else {
                EmptyState(title: "No Projects Yet", message: "Projects in this organization will appear here.")
            }
        } else {
            if store.error != nil, !store.isLoadingMore {
                // The list stays usable underneath: what failed is the refresh
                // or the next page, not the projects already shown.
                Label("Couldn't refresh the projects. Pull down to try again.", systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(Echno.destructive)
            }
            LazyVStack(spacing: Echno.Space.md) {
                ForEach(Array(store.projects.enumerated()), id: \.element.id) { index, project in
                    ProjectCard(project: project)
                        .onAppear {
                            if index >= store.projects.count - Self.loadAhead {
                                Task { await store.loadMore() }
                            }
                        }
                }
                if store.isLoadingMore {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
        }
    }
}

/// One project: its status, name, kind and place, how far along it is, and
/// the size of its team and task list.
private struct ProjectCard: View {
    let project: ProjectSummary

    private var percent: Int { Int((project.completedFraction * 100).rounded()) }

    private var subtitle: String? {
        let parts = [project.type?.label, project.place].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Echno.Space.md) {
            HStack(alignment: .top, spacing: Echno.Space.md) {
                VStack(alignment: .leading, spacing: Echno.Space.xs) {
                    Tag(text: project.status.label, tone: project.status.tone)
                        .padding(.bottom, Echno.Space.xs)
                    Text(project.name)
                        .font(.headline)
                        .foregroundStyle(Echno.foreground)
                    if let subtitle {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(Echno.mutedForeground)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: Echno.Space.hairline) {
                    Text("\(percent)%")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(Echno.foreground)
                    Text("Complete")
                        .font(.caption)
                        .foregroundStyle(Echno.mutedForeground)
                }
                .accessibilityHidden(true)
            }
            EchnoProgressBar(percent: percent, label: "Project progress")
            Text(counts)
                .font(.footnote)
                .foregroundStyle(Echno.mutedForeground)
        }
        .padding(Echno.Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .echnoCard()
        .accessibilityElement(children: .combine)
    }

    private var counts: String {
        let members = project.memberCount == 1 ? "1 member" : "\(project.memberCount) members"
        let tasks = project.taskCount == 1 ? "1 task" : "\(project.taskCount) tasks"
        return "\(members) · \(tasks)"
    }
}

/// A search box on the page: a magnifier, the text, and a button to clear it.
private struct SearchField: View {
    @Binding var text: String
    let prompt: String

    var body: some View {
        HStack(spacing: Echno.Space.sm) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Echno.mutedForeground)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Echno.mutedForeground)
                }
                .accessibilityLabel("Clear Search")
            }
        }
        .padding(.horizontal, Echno.Space.md)
        .frame(minHeight: Echno.Size.field)
        .background(Echno.track, in: RoundedRectangle(cornerRadius: Echno.Radius.control))
    }
}

// MARK: - Previews

@MainActor
private func projectsPreview(_ projects: Result<[ProjectSummary], any Error> = .success(ProjectSummary.previews)) -> some View {
    let session = SessionController.preview(projects: projects)
    return NavigationStack { ProjectListView() }
        .environment(session)
        .environment(session.users)
        .environment(session.organizations)
        .environment(session.projects)
        .task { await session.loadWorkspace() }
}

#Preview("Projects") { projectsPreview() }

#Preview("None yet") { projectsPreview(.success([])) }

#Preview("Failed") {
    projectsPreview(.failure(APIError(message: "Echno could not be reached.", status: 0)))
}
