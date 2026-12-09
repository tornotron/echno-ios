import SwiftUI

@main
struct EchnoApp: App {

    init() {
        NavigationBarAppearance.apply()
    }

    var body: some Scene {
        WindowGroup {
            AuthFlowView()
        }
    }
}
