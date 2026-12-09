import SwiftUI

/// A place that is not built yet: its title, and a note on what will appear
/// there — Android's `ComingSoonScreen`.
///
/// A stand-in for the real screen, to be replaced when the feature lands; the
/// tabs and Menu entries for modules still to be ported open one. Lives inside
/// the caller's navigation stack, which supplies the title bar and, on a page
/// opened from the Menu, the back button.
struct ComingSoonView: View {
    let title: String
    let message: String
    /// What the place is for, under the title — set on a page opened from the
    /// Menu, where it repeats the row's description.
    var subtitle: String?

    var body: some View {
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
        .background(Echno.background)
        .navigationTitle(title)
    }
}

#Preview("Tab") {
    NavigationStack {
        ComingSoonView(title: "Notifications", message: "Updates from your projects will appear here.")
    }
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
