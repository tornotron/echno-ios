import SwiftUI
import EchnoKit

/// The first tab: who is signed in, which organization they are working in,
/// and that organization's projects in figures.
///
/// Built on what the app actually knows. The portfolio comes from the
/// projects, the open issues and what needs attention from their counts;
/// activity arrives with its module, rather
/// than from mock data that would make the screen look finished while telling
/// the user nothing true.
struct HomeView: View {

    @Environment(SessionController.self) private var session
    @Environment(PortfolioStore.self) private var portfolio
    @Environment(IssueCountStore.self) private var issues
    @Environment(AttentionStore.self) private var attention
    @Environment(UnreadNotificationStore.self) private var unread
    @Environment(\.scenePhase) private var scenePhase
    @Environment(UserStore.self) private var store
    @Environment(OrganizationStore.self) private var organizations
    @Environment(\.selectTab) private var selectTab
    @Environment(\.windowFilters) private var filters

    /// The project or site this window's figures cover.
    private var scope: PortfolioScope { filters.wrappedValue.scope(in: portfolio.portfolio) }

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
                AttentionSection()
                    .padding(.top, Echno.Space.xl)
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
                async let needs: Void = attention.reload()
                async let bell: Void = unread.reload()
                await portfolio.reload()
                if let loaded = portfolio.portfolio {
                    await issues.reload(scope, in: loaded)
                }
                await needs
                await bell
            }.value
        }
        // Keyed on the organization: a switch clears the portfolio and what
        // waits on the user, and this asks for the new organization's.
        .task(id: organizations.selected?.id) {
            async let needs: Void = attention.load()
            async let bell: Void = unread.load()
            await portfolio.load()
            await needs
            await bell
        }
        // Tabs stay alive, so Home does not reappear on a tab switch. Coming
        // back to the app is when the bell may be out of date; the store asks
        // no more than once a minute.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await unread.load() } }
        }
        // The issue count follows the figures: whenever the scope changes,
        // or a portfolio arrives, for a new organization or after a switch.
        // A scope already counted is not asked for again.
        // Another window's refresh can drop this scope's count; asked again.
        .task(
            id: IssueCountKey(
                organization: organizations.selected?.id, scope: scope,
                isLoaded: portfolio.portfolio != nil, isCounted: issues.counts(for: scope) != nil
            )
        ) {
            guard let loaded = portfolio.portfolio else { return }
            await issues.load(scope, in: loaded)
        }
    }

    /// What the issue count depends on, for its `.task`.
    private struct IssueCountKey: Equatable {
        let organization: Int64?
        let scope: PortfolioScope
        let isLoaded: Bool
        let isCounted: Bool
    }

    /// The bell, opening Notifications, with an amber dot while anything is
    /// unread, as on Android. VoiceOver says how many.
    private var notificationsButton: some View {
        let count = unread.count ?? 0
        return Button {
            selectTab(.notifications)
        } label: {
            Image(systemName: MainTab.notifications.symbol)
                .font(.title3)
                .foregroundStyle(Echno.foreground)
                .overlay(alignment: .topTrailing) {
                    if count > 0 {
                        Circle()
                            .fill(Echno.warning)
                            .frame(width: 10, height: 10)
                            .offset(x: 3, y: -3)
                    }
                }
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(count > 0 ? "Notifications, \(count) unread" : "Notifications")
    }
}

// MARK: - Previews
//
// One session, and its own stores in the environment — what `SignedInView`
// gives HomeView in the app. A preview that built stores beside the session
// showed one set of data and acted through another.

@MainActor
private func homePreview(user: Result<User, any Error> = .success(.preview)) -> some View {
    let session = SessionController.preview(user: user)
    return NavigationStack { HomeView() }
        .environment(session)
        .environment(session.users)
        .environment(session.organizations)
        .environment(session.portfolio)
        .environment(session.issues)
        .environment(session.attention)
        .environment(session.notifications)
        .environment(session.unreadNotifications)
        .task { await session.loadWorkspace() }
}

#Preview("Signed in") { homePreview() }

#Preview("Profile not loaded") {
    homePreview(user: .failure(APIError(message: "Could not reach the server.", status: 0)))
}
