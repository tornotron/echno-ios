import SwiftUI
import EchnoKit

/// One place to go — Android's Menu row: a tinted icon tile, the name with a
/// line on what is there, and a chevron, straight on the page rather than in a
/// card.
///
/// The line follows the name where it fits (an iPad, a phone on its side) and
/// goes under it where it does not, so a phone never truncates the description
/// to make room. The whole row is one button to VoiceOver.
struct MenuRow: View {
    let systemImage: String
    let title: String
    let description: String
    var tone: Tone = .info
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Echno.Space.lg) {
                IconTile(systemImage: systemImage, tone: tone)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: Echno.Space.md) {
                        titleText
                        descriptionText
                        Spacer(minLength: 0)
                    }
                    VStack(alignment: .leading, spacing: Echno.Space.hairline) {
                        titleText
                        descriptionText
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Chevron()
            }
            .padding(Echno.Space.sm)
            .frame(minHeight: 56)
            .contentShape(.rect(cornerRadius: Echno.Radius.control))
        }
        .buttonStyle(MenuRowStyle())
        .pointerHighlight(.rect(cornerRadius: Echno.Radius.control))
    }

    private var titleText: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Echno.foreground)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var descriptionText: some View {
        Text(description)
            .font(.footnote)
            .foregroundStyle(Echno.mutedForeground)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A row that shows it was touched, as a list row does, without the list.
private struct MenuRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: Echno.Radius.control)
                    .fill(configuration.isPressed ? Echno.track : .clear)
            )
    }
}

#Preview {
    VStack(spacing: 0) {
        MenuRow(systemImage: "building.2", title: "Projects", description: "Sites, progress and teams", tone: .info) {}
        MenuRow(systemImage: "person.2", title: "People", description: "Your team and contractors", tone: .navy) {}
        MenuRow(systemImage: "doc.text", title: "Documents", description: "Drawings, permits and reports", tone: .violet) {}
        MenuRow(systemImage: "rectangle.portrait.and.arrow.right", title: "Sign Out", description: "End this session", tone: .danger) {}
    }
    .padding()
    .background(Echno.background)
}
