import SwiftUI
import EchnoKit

/// The signed-in user's profile, opened from the Menu — Android's profile,
/// in its single-column layout on every width.
///
/// Who you are on a card at the top, then Contact, Personal and Work, each
/// showing only the rows the profile actually has: a "Not set" row says
/// nothing the missing row does not.
struct ProfileView: View {

    @Environment(UserStore.self) private var users
    @Environment(OrganizationStore.self) private var organizations
    @Environment(\.openURL) private var openURL
    @State private var reports: [URL] = []

    var body: some View {
        Group {
            if let user = users.currentUser {
                ScrollView {
                    VStack(alignment: .leading, spacing: Echno.Space.xxl) {
                        identity(user)
                        sections(for: user)
                        if let since = user.createdAt {
                            Text("Member Since \(since.formatted(.dateTime.month(.wide).year()))")
                                .font(.footnote)
                                .foregroundStyle(Echno.mutedForeground)
                                .frame(maxWidth: .infinity)
                        }
                        if !reports.isEmpty {
                            ShareLink("Share Crash Reports", items: reports)
                                .font(.footnote.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                    }
                    .frame(maxWidth: 640)
                    .padding(.horizontal, Echno.Space.xl)
                    .padding(.vertical, Echno.Space.sm)
                    .frame(maxWidth: .infinity)
                }
                .refreshable { await users.reload() }
            } else if users.error != nil {
                ErrorState(
                    title: "Couldn't Load Your Profile",
                    message: (users.error as? LocalizedError)?.errorDescription
                        ?? "Echno could not be reached. Check your connection and try again."
                ) {
                    Task { await users.reload() }
                }
            } else {
                LoadingState()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Echno.background)
        .navigationTitle("Profile")
        .navigationBarTitleDisplayMode(.inline)
        .task { await users.load() }
        .onAppear { reports = DiagnosticReports.archive.reports() }
    }

    /// Who you are and where you work, on a card under the title.
    private func identity(_ user: User) -> some View {
        HStack(spacing: Echno.Space.lg) {
            EchnoAvatar(initials: user.initials, diameter: 64)
            VStack(alignment: .leading, spacing: Echno.Space.hairline) {
                Text(user.name)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Echno.foreground)
                if let role = user.role {
                    Text(role.label)
                        .font(.subheadline)
                        .foregroundStyle(Echno.foreground)
                }
                if let organization = organizations.selected {
                    Text(organization.name)
                        .font(.subheadline)
                        .foregroundStyle(Echno.mutedForeground)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Echno.Space.lg)
        .echnoCard()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func sections(for user: User) -> some View {
        section("Contact") {
            DetailRow(label: "Email", value: user.email, showsRule: user.phone != nil) {
                if let url = URL(string: "mailto:\(user.email)") {
                    RowActionButton(title: "Email", accessibilityLabel: "Email \(user.email)") { openURL(url) }
                }
            }
            if let phone = user.phone {
                DetailRow(label: "Phone", value: phone) {
                    if let url = URL(string: "tel:\(phone.filter { !$0.isWhitespace })") {
                        RowActionButton(title: "Call", accessibilityLabel: "Call \(phone)") { openURL(url) }
                    }
                }
            }
        }

        rows(
            "Personal",
            [
                ("Gender", user.gender),
                ("Date of Birth", user.dateOfBirth?.formatted(date: .long, time: .omitted)),
            ])

        rows(
            "Work",
            [
                ("Qualification", user.qualification),
                ("Experience", user.experience.map(Self.years)),
                ("Skills", Self.list(user.skills)),
                ("Certifications", Self.list(user.certifications)),
            ])
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Echno.Space.md) {
            SectionHeader(title: title)
            DetailCard { content() }
        }
    }

    /// A section of plain rows, leaving out the ones with no value — and the
    /// whole section when none has one.
    @ViewBuilder
    private func rows(_ title: String, _ candidates: [(String, String?)]) -> some View {
        let present = candidates.compactMap { label, value in value.map { (label, $0) } }
        if !present.isEmpty {
            section(title) {
                ForEach(Array(present.enumerated()), id: \.offset) { index, row in
                    DetailRow(label: row.0, value: row.1, showsRule: index < present.count - 1)
                }
            }
        }
    }

    /// "1 year", "12 years", with the plural agreed by Foundation rather than
    /// by an `if`, so it stays right in any language.
    private static func years(_ count: Int) -> String {
        String(AttributedString(localized: "^[\(count) year](inflect: true)").characters)
    }

    private static func list(_ items: [String]) -> String? {
        items.isEmpty ? nil : items.formatted(.list(type: .and))
    }
}
