import SwiftUI
import EchnoKit

/// Signed in, with no organization to act in yet — Android's organization
/// picker. Either the user belongs to several and must choose, or to none and
/// must join one with an invite code.
///
/// Sign Out sits in the bar, because this is a screen someone can be stuck on:
/// signed in to the wrong account, or waiting for a code that has not come.
struct OrganizationPickerView: View {

    @Environment(AuthSession.self) private var session
    @Environment(OrganizationStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// Owned by ``SignedInView``, which presents the sheet: a join that
    /// succeeds opens the app and removes this screen, and a sheet attached
    /// here would go with it — including the one outcome whose message must
    /// stay up, a join whose session could not be refreshed.
    @Binding var isJoining: Bool

    var body: some View {
        NavigationStack {
            Group {
                if store.organizations.isEmpty {
                    NoOrganizationView(isJoining: $isJoining)
                        .navigationTitle("Join an Organization")
                } else {
                    choices
                        .navigationTitle("Choose Organization")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Echno.background)
            .toolbar { SignOutButton() }
        }
    }

    /// One column on iPhone and an upright iPad, three across a wide one —
    /// a fixed count, as on Android, so the layout follows the window rather
    /// than however many cards happen to fit.
    private var choices: some View {
        ScrollView {
            LazyVGrid(
                columns: Array(
                    repeating: GridItem(.flexible(), spacing: 14, alignment: .top),
                    count: sizeClass == .regular ? 3 : 1
                ),
                spacing: Echno.Space.md
            ) {
                Section {
                    ForEach(store.organizations) { organization in
                        OrganizationCard(organization: organization) {
                            Task { await session.select(organization: organization.id) }
                        }
                    }
                } header: {
                    Text("You belong to more than one organization. Choose the one to work in; you can switch later from the Menu.")
                        .font(.subheadline)
                        .foregroundStyle(Echno.mutedForeground)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, Echno.Space.xs)
                }
            }
            .frame(maxWidth: sizeClass == .regular ? 1040 : 640)
            .padding(.horizontal, Echno.Space.xl)
            .padding(.bottom, Echno.Space.xxl)
            .frame(maxWidth: .infinity)
        }
        .refreshable { await session.reloadOrganizations() }
    }
}

/// An organization to work in, as a card. An inactive one cannot be chosen:
/// it is dimmed and tagged, as on Android. `isSelected` adds a checkmark, for
/// switching from the Menu.
struct OrganizationCard: View {
    let organization: Organization
    var isSelected = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                IconTile(systemImage: "building.2", tone: .navy, size: 44)
                VStack(alignment: .leading, spacing: Echno.Space.hairline) {
                    Text(organization.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Echno.foreground)
                    if let address = organization.address {
                        Text(address)
                            .font(.footnote)
                            .foregroundStyle(Echno.mutedForeground)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !organization.isActive {
                    Tag(text: "Inactive")
                } else if isSelected {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Echno.primary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, Echno.Space.lg)
            .padding(.vertical, 14)
            .frame(minHeight: 76)
            .contentShape(.rect)
            .echnoCard()
        }
        .buttonStyle(.plain)
        .disabled(!organization.isActive)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Signed in but a member of nothing — the normal state right after
/// registering.
///
/// Joining is the way out, so it is the one primary action. The web console is
/// offered too, because creating an organization is `organization:admin` only
/// and cannot be done anywhere else.
private struct NoOrganizationView: View {

    @Environment(\.openURL) private var openURL
    @Binding var isJoining: Bool

    var body: some View {
        EmptyState(
            title: "You're Not in an Organization Yet",
            message: "Ask your company's Echno admin for an invitation code, then join with it here. To create an organization, use the Echno web console."
        ) {
            VStack(spacing: 10) {
                EchnoPrimaryButton(title: "Join Organization") { isJoining = true }
                EchnoSecondaryButton(title: "Open the Web Console", systemImage: "arrow.up.forward.square") {
                    openURL(EchnoConfiguration.webConsole)
                }
                .accessibilityHint("Opens the Echno web console in your browser, where organizations are created")
            }
            .padding(.top, Echno.Space.sm)
        }
    }
}
