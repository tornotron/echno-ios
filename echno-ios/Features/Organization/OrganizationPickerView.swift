import SwiftUI
import EchnoKit

/// Signed in, with no organization to act in yet — Android's organization
/// picker. Either the user belongs to several and must choose, or to none and
/// is waiting to be invited.
///
/// Sign Out sits in the bar, because this is a screen someone can be stuck on:
/// signed in to the wrong account, or waiting for an invitation that has not
/// come.
struct OrganizationPickerView: View {

    @Environment(SessionController.self) private var session
    @Environment(OrganizationStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        NavigationStack {
            Group {
                if store.organizations.isEmpty {
                    NoOrganizationView()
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
        .pointerHighlight(.rect(cornerRadius: Echno.Radius.card))
        .disabled(!organization.isActive)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Signed in but a member of nothing — the normal state for someone whose
/// invitation has not been accepted yet.
///
/// People join by invitation: an admin invites them by email, they accept it,
/// and the backend makes them a member the next time the app asks who they
/// are (`GET /api/v1/user/web`, `IdentityLinkService`). So the way out is to
/// ask again, and Check Again reloads the profile before the memberships for
/// exactly that reason. Invite codes are gone; the backend removed them with
/// its move to identity-provider invitations.
///
/// The web console is offered too, for someone starting a new organization,
/// which cannot be done in the app.
private struct NoOrganizationView: View {

    @Environment(SessionController.self) private var session
    @Environment(\.openURL) private var openURL
    @State private var isChecking = false

    var body: some View {
        ScrollView {
            EmptyState(
                title: "You're Not in an Organization Yet",
                message:
                    "Ask your company's Echno admin to invite you by email. Once you've accepted the invitation, check again here. To start a new organization, use the Echno web console."
            ) {
                VStack(spacing: 10) {
                    EchnoPrimaryButton(title: "Check Again", isLoading: isChecking) {
                        Task { await checkAgain() }
                    }
                    .accessibilityHint("Checks whether your invitation has been accepted")
                    EchnoSecondaryButton(title: "Open the Web Console", systemImage: "arrow.up.forward.square") {
                        openURL(EchnoConfiguration.webConsole)
                    }
                    .accessibilityHint("Opens the Echno web console in your browser, where organizations are created")
                }
                .padding(.top, Echno.Space.sm)
            }
        }
        .refreshable { await session.reloadWorkspace() }
    }

    private func checkAgain() async {
        isChecking = true
        await session.reloadWorkspace()
        isChecking = false
    }
}
