import SwiftUI
import EchnoKit

/// Everything after sign-in: Android's organization step, then the app.
///
/// The app cannot act without a tenant, so the tabs appear only once an
/// organization is chosen. Until then this shows what stands in the way —
/// loading, a failure to retry, nothing to belong to yet, or several to choose
/// from. Which one is ``EchnoKit/OrganizationGate``'s decision, tested there.
struct SignedInView: View {

    @Environment(SessionController.self) private var session

    @State private var showSignInPrompt = false

    var body: some View {
        Group {
            switch session.organizationGate {
            case .loading:
                LoadingState()
                    .background(Echno.background)
            case .failed:
                NavigationStack {
                    ErrorState(
                        title: "Couldn't Load Your Organizations",
                        message: failureMessage
                    ) {
                        Task { await session.reloadWorkspace() }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Echno.background)
                    .toolbar { SignOutButton() }
                }
            case .join, .choose:
                OrganizationPickerView()
            case .ready:
                MainShell()
            }
        }
        // The session owns the stores; publishing them here lets each screen
        // depend on the data it needs rather than reaching through the session.
        .environment(session.users)
        .environment(session.organizations)
        .environment(session.projects)
        .environment(session.portfolio)
        .environment(session.issues)
        .environment(session.attention)
        .environment(session.notifications)
        .environment(session.unreadNotifications)
        .environment(session.inspections)
        .task { await session.loadWorkspace() }
        // Cancel holds until the next load: one refused again asks again.
        .onChange(of: session.unauthorizedLoads, initial: true) { _, unauthorized in
            showSignInPrompt = !unauthorized.isEmpty
        }
        .alert("Sign In Again?", isPresented: $showSignInPrompt) {
            Button("Return to Sign In") { Task { await session.signOut() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The server rejected your session. You can sign out and reconnect to your workspace.")
        }
        .alert("Couldn’t Sign Out", isPresented: Bindable(session).signOutFailed) {
            Button("Try Again") { Task { await session.signOut() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your saved session could not be removed from this device. Please try again.")
        }
    }

    private var failureMessage: String {
        let error = session.users.error ?? session.organizations.error
        return (error as? LocalizedError)?.errorDescription
            ?? "Echno could not be reached. Check your connection and try again."
    }
}

/// Sign Out, in the bar of a screen the user may be stuck on — the
/// organization step, or its failure. Android's header pill.
struct SignOutButton: ToolbarContent {
    @Environment(SessionController.self) private var session

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button("Sign Out") {
                Task { await session.signOut() }
            }
        }
    }
}
