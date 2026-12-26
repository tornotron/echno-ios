import SwiftUI
import EchnoKit

/// Where a Menu row leads.
enum MenuRoute: Hashable {
    case profile
    case organizations
    case feature(MenuFeature)
}

/// The last tab: everything that is not a tab, and the account — Android's
/// Menu.
///
/// A card for you, opening the profile, and one for your organization, opening
/// Switch Workspace. Then the places to go, grouped under a
/// label with a rule between groups, and signing out last. Inspections opens
/// its own screen; places not built yet open a Coming Soon page; Projects,
/// which is a tab, switches to it.
///
/// Owns its navigation stack, unlike the other tabs, because its rows push
/// programmatically: a row is a button that appends a route.
///
/// In a wide window Inspections takes the whole tab, its list beside the chosen
/// inspection; see ``EchnoKit/ListDetailLayout``. The choice is kept here, so
/// it survives the window being made narrow and wide again.
struct MenuView: View {

    /// Switches to the Projects tab.
    let openProjects: () -> Void

    @Environment(SessionController.self) private var session
    @Environment(UserStore.self) private var users
    @Environment(OrganizationStore.self) private var organizations
    @State private var path: [MenuRoute] = []
    @State private var layout = ListDetailLayout.stacked
    /// The inspection that is open, in either layout.
    @State private var inspection: InspectionRoute?
    @State private var inspectionSection = InspectionsView.Section.inspections

    var body: some View {
        Group {
            if layout == .sideBySide, path.first == .feature(.inspections) {
                inspectionsBesideDetail
            } else {
                stack
            }
        }
        .onGeometryChange(for: ListDetailLayout.self) { proxy in
            ListDetailLayout(width: proxy.size.width, height: proxy.size.height)
        } action: {
            layout = $0
        }
        .onChange(of: organizations.selected?.id) { inspection = nil }
    }

    private var inspectionsBesideDetail: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            InspectionsView(selection: $inspection, section: $inspectionSection)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Menu", systemImage: "chevron.backward") {
                            inspection = nil
                            path = []
                        }
                    }
                }
                // The app has its own rail at this edge.
                .toolbar(removing: .sidebarToggle)
                .navigationSplitViewColumnWidth(min: 300, ideal: 380)
        } detail: {
            NavigationStack {
                if let inspection {
                    detail(of: inspection)
                } else {
                    EmptyState(title: "Select an Inspection", message: "Choose one from the list to see it here.")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Echno.background)
                }
            }
            // Another choice starts from the inspection, not from a page
            // opened under the last one.
            .id(inspection?.id)
        }
        .navigationSplitViewStyle(.balanced)
    }

    private func detail(of inspection: InspectionRoute) -> some View {
        InspectionDetailView(module: session.inspections, id: inspection.id, title: inspection.title)
            .id(inspection.id)
    }

    private var stack: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    VStack(spacing: Echno.Space.md) {
                        profileCard
                        if organizations.selected != nil || organizations.organizations.count > 1 {
                            organizationCard
                        }
                    }
                    .padding(.bottom, Echno.Space.xl)

                    ForEach(Array(MenuGroup.allCases.enumerated()), id: \.element) { index, group in
                        if index > 0 { GroupRule() }
                        GroupLabel(title: group.title)
                        if group == .workspace {
                            // Built, so it leads its group and opens the tab.
                            MenuRow(
                                systemImage: MainTab.projects.symbol,
                                title: "Projects",
                                description: "All projects, status and progress",
                                tone: .info,
                                action: openProjects
                            )
                        }
                        ForEach(MenuFeature.features(in: group)) { feature in
                            MenuRow(
                                systemImage: feature.symbol,
                                title: feature.title,
                                description: feature.description,
                                tone: feature.tone
                            ) {
                                path.append(.feature(feature))
                            }
                        }
                    }

                    GroupRule()
                    GroupLabel(title: "Account")
                    MenuRow(
                        systemImage: "rectangle.portrait.and.arrow.right",
                        title: "Sign Out",
                        description: "Sign out of Echno on this device",
                        tone: .danger
                    ) {
                        Task { await session.signOut() }
                    }
                }
                .frame(maxWidth: 680)
                .padding(.horizontal, Echno.Space.xl)
                .padding(.bottom, Echno.Space.xxl)
                .frame(maxWidth: .infinity)
            }
            .background(Echno.background)
            // Still named, for the back button on the pages it opens.
            .navigationTitle("Menu")
            // The top bar and the title are the page's own, as on the other
            // tabs; the pages it opens bring the system bar back.
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: MenuRoute.self, destination: destination)
        }
    }

    // MARK: Header

    /// The top bar: the mark, "Menu", and Settings.
    private var header: some View {
        TopBar(title: "Menu") {
            Button {
                path.append(.feature(.settings))
            } label: {
                Image(systemName: MenuFeature.settings.symbol)
                    .font(.title3)
                    .foregroundStyle(Echno.foreground)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Settings")
        }
        .padding(.bottom, Echno.Space.lg)
    }

    // MARK: Cards

    /// You. Until the profile has loaded, a plain Profile card in its place,
    /// so the way to the profile is always there.
    private var profileCard: some View {
        SummaryCard(actionLabel: "View Profile", action: { path.append(.profile) }) {
            EchnoAvatar(initials: users.currentUser?.initials ?? "", diameter: 56)
        } content: {
            if let user = users.currentUser {
                Text(user.name)
                    .font(.headline)
                    .foregroundStyle(Echno.foreground)
                    .lineLimit(2)
                if let role = user.role {
                    Text(role.label)
                        .font(.subheadline)
                        .foregroundStyle(Echno.foreground)
                }
            } else {
                Text("Profile")
                    .font(.headline)
                    .foregroundStyle(Echno.foreground)
                Text("Your details, contact and work")
                    .font(.subheadline)
                    .foregroundStyle(Echno.mutedForeground)
            }
        }
    }

    /// The organization you are working in, and under it "Switch Workspace",
    /// laid out as the profile card lays out a name and a role.
    ///
    /// Offered even with one membership: the list it opens shows that one,
    /// ticked, and pulling it to refresh finds an organization that has invited
    /// the user since.
    private var organizationCard: some View {
        // Neither a trailing label nor a chevron: the "Switch Workspace" line
        // already says what tapping the card does.
        SummaryCard(action: { path.append(.organizations) }, showsChevron: false) {
            IconTile(systemImage: "building.2", tone: .navy, size: 56)
        } content: {
            if let organization = organizations.selected {
                Text(organization.name)
                    .font(.headline)
                    .foregroundStyle(Echno.foreground)
                    .lineLimit(2)
                Text("Switch Workspace")
                    .font(.subheadline)
                    .foregroundStyle(Echno.foreground)
            } else {
                Text("Switch Workspace")
                    .font(.headline)
                    .foregroundStyle(Echno.foreground)
                Text("Work in another of your organizations")
                    .font(.subheadline)
                    .foregroundStyle(Echno.mutedForeground)
            }
        }
    }

    // MARK: Destinations

    @ViewBuilder
    private func destination(_ route: MenuRoute) -> some View {
        switch route {
        case .profile:
            ProfileView()
        case .organizations:
            WorkspaceSwitchView { path.close(.organizations) }
        case .feature(.inspections):
            InspectionsView(selection: $inspection, section: $inspectionSection)
                .navigationDestination(item: $inspection) { detail(of: $0) }
        case .feature(let feature):
            ComingSoonView(
                title: feature.title,
                message: feature.comingSoonMessage,
                subtitle: feature.description
            )
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// The muted label over a group of rows. Read as a heading.
private struct GroupLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Echno.mutedForeground)
            .padding(.leading, Echno.Space.xs)
            .padding(.bottom, Echno.Space.xs)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The hairline across the page between one group and the next.
private struct GroupRule: View {
    var body: some View {
        Rectangle()
            .fill(Echno.border)
            .frame(height: Echno.Size.hairline)
            .padding(.vertical, Echno.Space.md)
    }
}
