import SwiftUI
import EchnoKit

// Whole-screen placeholders shared by every list and detail screen, so loading,
// empty and error look the same everywhere — Android's `StateViews.kt`. Each
// sits on a white card no wider than a phone, so it stays compact on an iPad,
// and scrolls if the text is enlarged too far to fit.

/// Waiting for a screen's first load.
struct LoadingState: View {
    var body: some View {
        ProgressView()
            .tint(Echno.primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A small spinner and "Updating…", in the page, while what is shown is being
/// loaded again.
///
/// The pull-to-refresh spinner is the system's, drawn up by the status bar on
/// a page with no navigation bar, where it is easy to miss. This says the same
/// thing where the eye already is. VoiceOver reads it once, as "Updating".
struct UpdatingIndicator: View {
    var body: some View {
        HStack(spacing: Echno.Space.sm) {
            ProgressView()
                .tint(Echno.primary)
            Text("Updating…")
                .font(.footnote)
                .foregroundStyle(Echno.mutedForeground)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Updating")
    }
}

/// Nothing to show: the crane, what is missing, and what to expect.
/// `actions` is an optional way on.
struct EmptyState<Actions: View>: View {
    let title: String
    var message: String?
    @ViewBuilder var actions: Actions

    var body: some View {
        StateCard(alignment: .center) {
            CraneIllustration()
            Text(title)
                .font(.headline)
                .foregroundStyle(Echno.foreground)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            if let message {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(Echno.mutedForeground)
                    .multilineTextAlignment(.center)
            }
            actions
        }
    }
}

extension EmptyState where Actions == EmptyView {
    init(title: String, message: String? = nil) {
        self.init(title: title, message: message) { EmptyView() }
    }
}

/// Something went wrong: what failed, why, and a way to try again.
struct ErrorState: View {
    var title = "Something Went Wrong"
    let message: String
    let retry: () -> Void

    var body: some View {
        StateCard(alignment: .leading) {
            HStack(spacing: Echno.Space.md) {
                IconTile(systemImage: "exclamationmark.triangle", tone: .warning)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Echno.foreground)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Echno.foreground)
            EchnoPrimaryButton(title: "Try Again", action: retry)
                .padding(.top, Echno.Space.xs)
        }
        // Android marks this a live region so TalkBack reads the failure when
        // it replaces the spinner. VoiceOver's equivalent is an announcement:
        // without it, focus stays where it was and the failure goes unheard.
        .onAppear {
            AccessibilityNotification.Announcement("\(title). \(message)").post()
        }
    }
}

private struct StateCard<Content: View>: View {
    let alignment: HorizontalAlignment
    @ViewBuilder var content: Content

    var body: some View {
        // Centred while it fits; scrolls only once enlarged text outgrows the
        // screen. A scroll view alone would pin a short card to the top.
        ViewThatFits(in: .vertical) {
            card.frame(maxHeight: .infinity)
            ScrollView { card }
        }
    }

    private var card: some View {
        VStack(alignment: alignment, spacing: 10) { content }
            .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
            .padding(.horizontal, Echno.Space.xl)
            .padding(.vertical, Echno.Space.xxl)
            .echnoCard(cornerRadius: Echno.Radius.sheet)
            .frame(maxWidth: 480)
            .padding(Echno.Space.xl)
            .frame(maxWidth: .infinity)
    }
}

#Preview("Empty") {
    EmptyState(title: "No Projects Yet", message: "Projects in this organization will appear here.")
        .background(Echno.background)
}

#Preview("Error") {
    ErrorState(message: "Can't reach Echno. Check your internet connection.") {}
        .background(Echno.background)
}
