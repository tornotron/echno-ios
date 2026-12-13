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

    @Environment(SessionController.self) private var session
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
// One session, and its own stores in the environment — what `SignedInView`
// gives HomeView in the app. A preview that built stores beside the session
// showed one set of data and acted through another (audit F-17).

@MainActor
private func homePreview(user: Result<User, any Error> = .success(.preview)) -> some View {
    let session = SessionController.preview(user: user)
    return NavigationStack { HomeView() }
        .environment(session)
        .environment(session.users)
        .environment(session.organizations)
        .task { await session.loadWorkspace() }
}

#Preview("Signed in") { homePreview() }

#Preview("Profile not loaded") {
    homePreview(user: .failure(APIError(message: "Could not reach the server.", status: 0)))
}
