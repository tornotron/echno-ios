import SwiftUI
import EchnoKit

/// What waits on the user, one row each: asset documents about to lapse, and
/// the leave and attendance waiting on their approval. A queue shows only
/// when it has something in it; one the user has no access to never shows.
///
/// What it makes of the figures — which rows, whether "nothing needs your
/// attention" is true — is ``EchnoKit/Attention``'s decision, tested there.
///
/// The rows do not open anything yet: approvals and assets are not in the
/// app. Material requisitions cannot be counted by the backend, so their row
/// says Coming Soon.
struct AttentionSection: View {

    @Environment(AttentionStore.self) private var store

    var body: some View {
        let attention = store.attention
        VStack(alignment: .leading, spacing: Echno.Space.sm) {
            SectionHeader(title: "Needs Attention")
            VStack(spacing: 0) {
                if attention.items.isEmpty {
                    if attention.isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 48)
                    } else if attention.isClear {
                        note("Nothing needs your attention right now.")
                    }
                }
                if attention.isPartial {
                    note("Some items couldn't be checked. Pull down to try again.")
                }
                ForEach(Array(attention.items.enumerated()), id: \.element.id) { index, item in
                    // A line between rows, and under a note when one is above.
                    if index > 0 || attention.isPartial {
                        Divider().padding(.leading, 56)
                    }
                    AttentionRow(systemImage: item.kind.systemImage, tone: item.kind.tone, text: item.text)
                }
                // Something is always above: rows, or a note saying why
                // there are none.
                Divider().padding(.leading, 56)
                AttentionRow(
                    systemImage: "shippingbox", tone: .info,
                    text: "Material requisitions awaiting approval", comingSoon: true
                )
            }
            .echnoCard()
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Echno.mutedForeground)
            .padding(.horizontal, Echno.Space.md)
            .padding(.vertical, Echno.Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A tinted icon, what is waiting, and a Coming Soon tag for what cannot be
/// counted yet.
private struct AttentionRow: View {
    let systemImage: String
    let tone: Tone
    let text: String
    var comingSoon = false

    var body: some View {
        HStack(spacing: Echno.Space.md) {
            IconTile(systemImage: systemImage, tone: tone, size: 32)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(comingSoon ? Echno.mutedForeground : Echno.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
            if comingSoon {
                Tag(text: "Coming Soon")
            }
        }
        .padding(.horizontal, Echno.Space.md)
        .padding(.vertical, Echno.Space.sm)
        .frame(minHeight: 48)
        .accessibilityElement(children: .combine)
    }
}

private extension AttentionKind {
    var systemImage: String {
        switch self {
        case .expiringDocuments: "doc.badge.clock"
        case .leaveApprovals: "person.badge.clock"
        case .attendanceApprovals: "clock.badge.checkmark"
        }
    }

    var tone: Tone {
        switch self {
        case .expiringDocuments: .danger
        case .leaveApprovals: .warning
        case .attendanceApprovals: .success
        }
    }
}

private extension AttentionItem {
    /// Sentence case: a row reads as a statement.
    var text: String {
        switch kind {
        case .expiringDocuments:
            count == 1
                ? "1 asset document expired or expiring within \(Attention.expiringWithinDays) days"
                : "\(count) asset documents expired or expiring within \(Attention.expiringWithinDays) days"
        case .leaveApprovals:
            count == 1 ? "1 leave request pending your approval" : "\(count) leave requests pending your approval"
        case .attendanceApprovals:
            count == 1 ? "1 attendance record awaiting your approval" : "\(count) attendance records awaiting your approval"
        }
    }
}
