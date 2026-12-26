import SwiftUI
import EchnoKit

/// The app's keyboard commands: a tab for each number, and the search.
///
/// Commands rather than shortcuts on the controls themselves, for two reasons.
/// iPadOS lists them in its menu bar and while Command is held. And every tab
/// stays alive in ``MainShell``, so a shortcut on a page would still fire while
/// another tab is showing.
///
/// They act on the window in front, and are dimmed while it shows no tabs, at
/// sign-in for example.
struct AppCommands: Commands {

    @FocusedValue(\.shellActions) private var shell

    var body: some Commands {
        CommandMenu("Go") {
            // Once unbuilt tabs are hidden (#64), list only the shown ones.
            ForEach(Array(MainTab.allCases.enumerated()), id: \.element) { index, tab in
                Button(tab.title) { shell?.select(tab) }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                    .disabled(shell == nil)
            }
            Divider()
            Button("Search Projects") { shell?.searchProjects() }
                .keyboardShortcut("f", modifiers: .command)
                .disabled(shell == nil)
        }
    }
}

/// What a keyboard command can do to a window's tabs. ``MainShell`` publishes
/// its own; the window in front is the one a command reaches.
struct ShellActions {
    var select: @MainActor (MainTab) -> Void
    var searchProjects: @MainActor () -> Void
}

extension FocusedValues {
    @Entry var shellActions: ShellActions?
}

extension EnvironmentValues {
    /// Counts the times the search was asked for from the keyboard. The
    /// Projects tab puts the cursor in its search field when it changes.
    @Entry var searchRequests = 0
}
