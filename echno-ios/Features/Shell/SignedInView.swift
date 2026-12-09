import SwiftUI
import EchnoKit

/// Everything after sign-in: Android's organization step, then the app.
///
/// The app cannot act without a tenant, so the tabs appear only once an
/// organization is chosen. Until then this shows what stands in the way —
/// loading, a failure to retry, nothing to belong to yet, or several to choose
/// from. Which one is ``EchnoKit/OrganizationGate``'s decision, tested there.
struct SignedInView: View {

    @Environment(AuthSession.self) private var session
    @State private var isJoining = false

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
                OrganizationPickerView(isJoining: $isJoining)
            case .ready:
                MainShell()
            }
        }
        // Here rather than on the picker, so the sheet outlives the gate
        // opening behind it: a successful join swaps the picker for the app,
        // and the sheet has to stay to say how it went. Nothing to do on
        // dismissal — the adopted organization is what opened the gate.
        .sheet(isPresented: $isJoining) { JoinOrganizationSheet() }
        // The session owns the stores; publishing them here lets each screen
        // depend on the data it needs rather than reaching through the session.
        .environment(session.users)
        .environment(session.organizations)
        .task { await session.loadWorkspace() }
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
    @Environment(AuthSession.self) private var session

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button("Sign Out") {
                Task { await session.signOut() }
            }
        }
    }
}
