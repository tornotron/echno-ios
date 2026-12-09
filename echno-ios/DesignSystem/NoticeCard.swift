import SwiftUI

/// A failure the user can act on, shown in place on a card — Android's notice
/// card, in place of an alert.
///
/// An alert covers the screen the user has to correct and has to be dismissed
/// before they can try again. This sits beside the action that failed, stays
/// until it is dismissed or the action is retried, and is announced to
/// VoiceOver when it appears.
struct NoticeCard: View {
    let message: String
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Echno.Space.sm) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Echno.destructive)
                .accessibilityHidden(true)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Echno.destructive)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Echno.mutedForeground)
                    .frame(minWidth: Echno.Size.field, minHeight: Echno.Size.field)
            }
            .accessibilityLabel("Dismiss")
        }
        .padding(.leading, Echno.Space.lg)
        .background(Echno.card, in: RoundedRectangle(cornerRadius: Echno.Radius.card))
        .accessibilityElement(children: .contain)
        // On a change too: a second failure with a different reason replaces
        // the text without the card ever disappearing.
        .onChange(of: message, initial: true) { _, message in
            AccessibilityNotification.Announcement(message).post()
        }
    }
}

#Preview {
    NoticeCard(message: "Can't reach Echno. Check your internet connection.") {}
        .padding()
        .background(Echno.background)
}
