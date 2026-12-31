import SwiftUI
import EchnoKit

@main
struct EchnoApp: App {

    /// The app's one session, created once, here. Not in ``AuthFlowView``,
    /// so a preview can hand that view a session of its own — see
    /// `SessionController+Preview.swift`.
    @State private var session = SessionController.live()

    init() {
        NavigationBarAppearance.apply()
        Task { await LegacySession.remove() }
    }

    var body: some Scene {
        WindowGroup {
            AuthFlowView(session: session)
        }
        .commands { AppCommands() }
    }
}
