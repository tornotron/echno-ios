import SwiftUI
import EchnoKit

/// Where the account button leads, on whichever tab it was tapped.
enum AccountRoute: Hashable {
    case profile
    case switchWorkspace
}

/// Opens an ``AccountRoute`` on the current tab's navigation stack.
///
/// Set by the shell on each tab, so the button on that tab's page pushes onto
/// that tab's stack. The default does nothing, which is what a preview gets.
struct OpenAccountRoute {
    var action: @MainActor (AccountRoute) -> Void = { _ in }

    @MainActor func callAsFunction(_ route: AccountRoute) { action(route) }
}

extension EnvironmentValues {
    @Entry var openAccountRoute = OpenAccountRoute()
}

/// Your avatar, at the right of a tab's top bar, opening the account menu:
/// Profile, Switch Workspace and Sign Out. Android's `AccountMenu`.
///
/// Read as "Account" by VoiceOver, whatever the initials are.
struct AccountButton: View {

    @Environment(SessionController.self) private var session
    @Environment(UserStore.self) private var users
    @Environment(\.openAccountRoute) private var open

    var body: some View {
        Menu {
            Button {
                open(.profile)
            } label: {
                Label("Profile", systemImage: "person")
            }
            Button {
                open(.switchWorkspace)
            } label: {
                Label("Switch Workspace", systemImage: "building.2")
            }
            Divider()
            Button(role: .destructive) {
                Task { await session.signOut() }
            } label: {
                Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
            }
        } label: {
            EchnoAvatar(initials: users.currentUser?.initials ?? "", diameter: 40)
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel("Account")
    }
}
