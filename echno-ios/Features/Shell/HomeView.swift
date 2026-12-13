import SwiftUI
import EchnoKit

/// The first tab: who is signed in, which organization they are working in,
/// and that organization's projects in figures.
///
/// Built on what the app actually knows. The portfolio comes from the
/// projects; issues, approvals and activity arrive with those modules, rather
/// than from mock data that would make the screen look finished while telling
/// the user nothing true.
struct HomeView: View {

    @Environment(SessionController.self) private var session
    @Environment(PortfolioStore.self) private var portfolio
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
                PortfolioSections()
                    .padding(.top, Echno.Space.lg)
            }
            .padding(.horizontal, Echno.Space.xl)
            .padding(.bottom, Echno.Space.xxl)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .background(Echno.background)
        .navigationTitle("Home")
        // No system bar: the top bar and the greeting are this screen's
        // header. The pages the account button opens bring it back, with
        // their back button.
        .toolbar(.hidden, for: .navigationBar)
        // In a task of its own, which the pull only waits for: SwiftUI cancels
        // the refresh's own task when the screen redraws during it.
        .refreshable {
            await Task {
                await session.reloadWorkspace()
                await portfolio.reload()
            }.value
        }
        // Keyed on the organization: a switch clears the portfolio, and this
        // asks for the new organization's.
        .task(id: organizations.selected?.id) { await portfolio.load() }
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
        .environment(session.portfolio)
        .task { await session.loadWorkspace() }
}

#Preview("Signed in") { homePreview() }

#Preview("Profile not loaded") {
    homePreview(user: .failure(APIError(message: "Could not reach the server.", status: 0)))
}
