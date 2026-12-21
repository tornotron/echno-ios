import SwiftUI
import EchnoKit

/// A place that is not built yet: its title, and a note on what will appear
/// there — Android's `ComingSoonScreen`.
///
/// A stand-in for the real screen, to be replaced when the feature lands; the
/// tabs and Menu entries for modules still to be ported open one. Lives inside
/// the caller's navigation stack.
///
/// Two forms. As a tab's own screen there is no bar — it would only repeat the
/// tab's name, which the tab bar already shows — so the title is the page's
/// serif heading, as Home's greeting is. Opened from a Menu row it keeps the
/// bar, which carries the back button.
struct ComingSoonView: View {
    let title: String
    let message: String
    /// What the place is for, under the title — set on a page opened from the
    /// Menu, where it repeats the row's description.
    var subtitle: String?
    /// The root of a tab rather than a page pushed onto one.
    var isTabRoot = false

    var body: some View {
        Group {
            if isTabRoot { tabRoot } else { page }
        }
        .background(Echno.background)
        .navigationTitle(title)
    }

    /// Laid out as Home is: the top bar with the title and your avatar, then
    /// the card under it.
    private var tabRoot: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                TopBar(title: title) { AccountButton() }
                    .padding(.horizontal, Echno.Space.xl)
                EmptyState(title: "Coming Soon", message: message)
            }
            // The card's width and margin, so the heading's edge is the card's.
            .frame(maxWidth: 480 + 2 * Echno.Space.xl)
            .frame(maxWidth: .infinity)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let subtitle {
                // In the content rather than the bar: a navigation subtitle
                // needs iOS 26, and the app supports 18.
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Echno.mutedForeground)
                    .padding(.horizontal, Echno.Space.xl)
            }
            EmptyState(title: "Coming Soon", message: message)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

#Preview("Tab") {
    // The account button reads the session and its stores.
    @Previewable @State var session = SessionController.preview()
    NavigationStack {
        ComingSoonView(title: "Scan", message: "Scanning on site will be available here in a later update.", isTabRoot: true)
    }
    .environment(session)
    .environment(session.users)
    .environment(session.organizations)
    .task { await session.loadWorkspace() }
}

#Preview("From the Menu") {
    NavigationStack {
        ComingSoonView(
            title: "Inspections & QA/QC",
            message: "Inspections & QA/QC will be available in a later update.",
            subtitle: "Inspections, NCRs, observations and approvals"
        )
        .navigationBarTitleDisplayMode(.inline)
    }
}
