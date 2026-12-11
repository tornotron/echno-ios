import SwiftUI

@main
struct EchnoApp: App {

    /// The app's one session, created once, here. Not in ``AuthFlowView``,
    /// so a preview can hand that view a session of its own — see
    /// `AuthSession+Preview.swift`.
    @State private var session = AuthSession()

    init() {
        NavigationBarAppearance.apply()
    }

    var body: some Scene {
        WindowGroup {
            AuthFlowView(session: session)
        }
    }
}
