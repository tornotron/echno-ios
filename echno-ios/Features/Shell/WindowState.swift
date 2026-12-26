import SwiftUI
import EchnoKit

/// The stores one window has to itself, made the first time a tab asks.
@MainActor
final class WindowStores {
    private var projectList: ProjectStore?
    private var inbox: NotificationInboxStore?

    func projects(from session: SessionController) -> ProjectStore {
        let store = projectList ?? session.makeProjectList()
        projectList = store
        return store
    }

    func notifications(from session: SessionController) -> NotificationInboxStore {
        let store = inbox ?? session.makeInbox()
        inbox = store
        return store
    }
}

extension EnvironmentValues {
    /// The window's searches and filters. ``MainShell`` keeps them in the
    /// scene's storage.
    @Entry var windowFilters: Binding<WindowFilters> = .constant(WindowFilters())
}
