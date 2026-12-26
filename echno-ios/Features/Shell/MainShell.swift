import SwiftUI
import EchnoKit

/// The signed-in app: five sections under the app's own tab bar, or beside
/// its rail when the window is wide and on its side — see ``MainTabBar`` and
/// ``EchnoKit/MainNavigationStyle``.
///
/// Every tab stays alive while another is shown, each with its own navigation
/// stack, so going to another tab and back returns to where the user was.
/// The layout keeps the tabs in the same place in the view tree whether the
/// bar or the rail is showing, so rotating an iPad does not reset them either.
struct MainShell: View {

    @Environment(SessionController.self) private var session
    @Environment(UserStore.self) private var users
    @Environment(OrganizationStore.self) private var organizations
    @State private var selection = MainTab.initial
    /// This window's own lists, and its searches and filters.
    @State private var stores = WindowStores()
    @SceneStorage("windowFilters") private var storedFilters = ""
    /// The tabs opened so far. A tab is built the first time it is shown, so a
    /// launch loads Home alone, and is kept from then on.
    @State private var opened: Set<MainTab> = [.initial]
    @State private var style = MainNavigationStyle.bar
    /// The home indicator's inset: 0 on a phone with a Home button.
    @State private var homeIndicator: CGFloat = 0
    /// What the account button has opened on each tab that has one. The Menu
    /// keeps its own.
    @State private var accountPaths: [MainTab: [AccountRoute]] = [:]
    /// How often the search was asked for from the keyboard.
    @State private var searchRequests = 0

    var body: some View {
        HStack(spacing: 0) {
            if style == .rail {
                MainTabRail(selection: $selection)
            }
            tabs
                // Room at the end of every page for the bar laid over it.
                // Not a safe-area inset: each tab's page is inside its own
                // NavigationStack, and an inset added outside a stack did not
                // reach the scroll view inside it, so the Menu's last row, Sign
                // Out, came to rest behind the bar. Content margins reach every
                // scroll view below, pushed pages included. Pages still run
                // full-height behind the bar while scrolling; only where they
                // stop changes.
                .contentMargins(.bottom, barRoom, for: .scrollContent)
                .contentMargins(.bottom, barRoom, for: .scrollIndicators)
        }
        .overlay(alignment: .bottom) {
            if style == .bar {
                MainTabBar(selection: $selection, homeIndicator: homeIndicator)
            }
        }
        .onGeometryChange(for: MainNavigationStyle.self) { proxy in
            MainNavigationStyle(width: proxy.size.width, height: proxy.size.height)
        } action: {
            style = $0
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.safeAreaInsets.bottom
        } action: {
            homeIndicator = $0
        }
        .environment(\.searchRequests, searchRequests)
        .environment(\.windowFilters, filters)
        // Over the session's own, so each window searches on its own.
        .environment(stores.projects(from: session))
        .environment(stores.notifications(from: session))
        .focusedSceneValue(\.shellActions, ShellActions(select: { selection = $0 }, searchProjects: searchProjects))
    }

    private var filters: Binding<WindowFilters> {
        let owner = "\(users.currentUser?.id ?? 0)/\(organizations.selected?.id ?? 0)"
        // Read here, so that a change redraws this view.
        _ = storedFilters
        return Binding(
            get: { WindowFilters(stored: storedFilters, owner: owner) },
            set: { storedFilters = $0.stored }
        )
    }

    /// Opens the Projects tab at its list, with the cursor in its search.
    private func searchProjects() {
        selection = .projects
        accountPaths[.projects] = []
        searchRequests += 1
    }

    /// How much of a page the bar covers above the home indicator: nothing on
    /// the rail.
    private var barRoom: CGFloat {
        style == .bar ? MainTabBar.height(homeIndicator: homeIndicator) : 0
    }

    /// The tabs opened so far, stacked, with only the selected one visible,
    /// touchable and read by VoiceOver.
    private var tabs: some View {
        ZStack {
            ForEach(MainTab.allCases.filter { opened.contains($0) || $0 == selection }) { tab in
                let isSelected = tab == selection
                root(for: tab)
                    .opacity(isSelected ? 1 : 0)
                    .allowsHitTesting(isSelected)
                    .accessibilityHidden(!isSelected)
            }
        }
        .onChange(of: selection) { _, tab in opened.insert(tab) }
    }

    @ViewBuilder
    private func root(for tab: MainTab) -> some View {
        switch tab {
        case .home:
            accountStack(for: tab) { HomeView() }
        case .projects:
            accountStack(for: tab) { ProjectListView() }
        case .scan:
            accountStack(for: tab) {
                ComingSoonView(title: tab.title, message: "Scanning on site will be available here in a later update.", isTabRoot: true)
            }
        case .notifications:
            accountStack(for: tab) { NotificationListView() }
        case .menu:
            // Owns its stack: its rows push programmatically.
            MenuView { selection = .projects }
        }
    }

    /// A tab's stack, able to open what its account button offers.
    ///
    /// Pushed onto the tab it was tapped on, not by switching to the Menu,
    /// so Back returns to where the user was.
    private func accountStack(for tab: MainTab, @ViewBuilder root: () -> some View) -> some View {
        let path = Binding(
            get: { accountPaths[tab, default: []] },
            set: { accountPaths[tab] = $0 }
        )
        return NavigationStack(path: path) {
            root()
                .navigationDestination(for: AccountRoute.self) { route in
                    switch route {
                    case .profile:
                        ProfileView()
                    case .switchWorkspace:
                        WorkspaceSwitchView { accountPaths[tab, default: []].close(.switchWorkspace) }
                    }
                }
        }
        .environment(\.openAccountRoute, OpenAccountRoute { accountPaths[tab, default: []].append($0) })
        .environment(\.selectTab, SelectTab { selection = $0 })
    }
}

/// Switches to another tab, from a control on a tab's page: Home's bell
/// opens Notifications.
struct SelectTab {
    var action: @MainActor (MainTab) -> Void = { _ in }

    @MainActor func callAsFunction(_ tab: MainTab) { action(tab) }
}

extension EnvironmentValues {
    @Entry var selectTab = SelectTab()
}
