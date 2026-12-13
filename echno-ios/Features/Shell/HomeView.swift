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
    @Environment(\.selectTab) private var selectTab

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: Echno.Space.xs) {
                    // The greeting is Home's title, where the other tabs have
                    // their name. It shrinks to stay on one line when the name
                    // is long.
                    TopBar(title: Greeting.line(for: store.currentUser?.name ?? "")) {
                        notificationsButton
                        AccountButton()
                    }
                    if let organization = organizations.selected {
                        Text(organization.name)
                            .font(.subheadline)
                            .foregroundStyle(Echno.mutedForeground)
                    }
                }
                .padding(.horizontal, Echno.Space.xl)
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
        // No system bar: the top bar and the greeting are this screen's
        // header. The pages the account button opens bring it back, with
        // their back button.
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await session.reloadWorkspace() }
    }

    /// The bell, opening Notifications, as on Android. No unread count yet:
    /// there are no notifications to count until that module is ported.
    private var notificationsButton: some View {
        Button {
            selectTab(.notifications)
        } label: {
            Image(systemName: MainTab.notifications.symbol)
                .font(.title3)
                .foregroundStyle(Echno.foreground)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel("Notifications")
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
