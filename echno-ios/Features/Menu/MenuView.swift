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
/// label with a rule between groups, and signing out last. Places not built yet
/// open a Coming Soon page; Projects, which is a tab, switches to it.
///
/// Owns its navigation stack, unlike the other tabs, because its rows push
/// programmatically: a row is a button that appends a route.
struct MenuView: View {

    /// Switches to the Projects tab.
    let openProjects: () -> Void

    @Environment(SessionController.self) private var session
    @Environment(UserStore.self) private var users
    @Environment(OrganizationStore.self) private var organizations
    @State private var path: [MenuRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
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
            .navigationTitle("Menu")
            // Large and left-aligned, on the same row as Settings, rather than
            // a large title on a row of its own under an otherwise empty bar.
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        path.append(.feature(.settings))
                    } label: {
                        Image(systemName: MenuFeature.settings.symbol)
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .navigationDestination(for: MenuRoute.self, destination: destination)
        }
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
            OrganizationSwitchView { path.removeLast() }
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

/// Switch Workspace, from the Menu: the memberships as the picker shows them,
/// the current one ticked. Choosing one switches and goes back.
private struct OrganizationSwitchView: View {
    let done: () -> Void

    @Environment(SessionController.self) private var session
    @Environment(OrganizationStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(spacing: Echno.Space.md) {
                ForEach(store.organizations) { organization in
                    OrganizationCard(
                        organization: organization,
                        isSelected: organization.id == store.selected?.id
                    ) {
                        Task {
                            await session.select(organization: organization.id)
                            done()
                        }
                    }
                }
            }
            .frame(maxWidth: 640)
            .padding(Echno.Space.xl)
            .frame(maxWidth: .infinity)
        }
        .background(Echno.background)
        .navigationTitle("Switch Workspace")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await session.reloadOrganizations() }
    }
}
