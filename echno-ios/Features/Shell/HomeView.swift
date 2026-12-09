import SwiftUI
import EchnoKit

/// The first tab: who is signed in and which organization they are working in.
///
/// Built on what the app actually knows. The account (the profile,
/// switching organization, signing out) is in the Menu, as on Android, and the
/// summary of projects, tasks and inspections arrives with those modules —
/// filling it from mock data would make the screen look finished while telling
/// the user nothing true. Until then the card under the greeting says so.
struct HomeView: View {

    @Environment(AuthSession.self) private var session
    @Environment(UserStore.self) private var store
    @Environment(OrganizationStore.self) private var organizations

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                greeting
                    .padding(.horizontal, Echno.Space.xl)
                    .padding(.top, Echno.Space.lg)
                // TODO(projects module): the summary, when there is one to show.
                EmptyState(
                    title: "Coming Soon",
                    message: "A summary of your projects, tasks and inspections will appear here."
                )
            }
            // The empty state's card is at most 480 wide inside a 20-point
            // margin; the same width here keeps the greeting's edge on the
            // card's edge on an iPad, instead of hanging out to its left.
            .frame(maxWidth: 480 + 2 * Echno.Space.xl)
            .frame(maxWidth: .infinity)
        }
        .background(Echno.background)
        .navigationTitle("Home")
        // No bar: the greeting is this screen's header, and a bar above it
        // only said "Home", which the tab bar already says. Nothing pushes
        // from Home, so there is no back button to lose either.
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await session.reloadWorkspace() }
    }

    private var greeting: some View {
        VStack(alignment: .leading, spacing: Echno.Space.xs) {
            Text(Greeting.line(for: store.currentUser?.name ?? ""))
                .font(.echnoScreenTitle)
                .foregroundStyle(Echno.foreground)
            if let organization = organizations.selected {
                Text(organization.name)
                    .font(.subheadline)
                    .foregroundStyle(Echno.mutedForeground)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}


// MARK: - Previews
//
// HomeView takes both stores from the environment rather than reaching through
// the session, so each state is reachable here without signing in.

private struct PreviewLoader: UserLoading {
    var result: Result<User, any Error>
    func currentUser() async throws -> User { try result.get() }
}

private struct PreviewOrganizations: OrganizationLoading {
    var result: Result<[Organization], any Error>
    func organizations(forUser id: Int64) async throws -> [Organization] { try result.get() }
}

private let previewUser = User(
    id: 42,
    name: "Ravi Kumar",
    email: "ravi.kumar@echno.in",
    phone: "+911234567890",
    role: .employee
)

@MainActor
private func homePreview(user: Result<User, any Error> = .success(previewUser)) -> some View {
    let users = UserStore(loader: PreviewLoader(result: user))
    let organizations = OrganizationStore(loader: PreviewOrganizations(result: .success([
        Organization(id: 7, name: "Tornotron Constructions")
    ])))
    return NavigationStack { HomeView() }
        .environment(AuthSession())
        .environment(users)
        .environment(organizations)
        .task {
            await users.load()
            await organizations.load(forUser: 42, preferring: nil)
        }
}

#Preview("Signed in") { homePreview() }

#Preview("Profile not loaded") {
    homePreview(user: .failure(APIError(message: "Could not reach the server.", status: 0)))
}
