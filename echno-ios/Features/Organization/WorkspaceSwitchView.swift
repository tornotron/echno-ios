import SwiftUI
import EchnoKit

/// Switch Workspace: the memberships as the picker shows them, the current one
/// ticked. Choosing one switches and goes back.
///
/// Opened from the Menu's organization card, and from the account button on
/// any tab's top bar.
struct WorkspaceSwitchView: View {
    let done: () -> Void

    @Environment(SessionController.self) private var session
    @Environment(OrganizationStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(spacing: Echno.Space.md) {
                ForEach(store.organizations) { organization in
                    OrganizationCard(
                        organization: organization,
                        isSelected: organization.id == store.selected?.id
                    ) {
                        Task {
                            await session.select(organization: organization.id)
                            done()
                        }
                    }
                }
            }
            .frame(maxWidth: 640)
            .padding(Echno.Space.xl)
            .frame(maxWidth: .infinity)
        }
        .background(Echno.background)
        .navigationTitle("Switch Workspace")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await session.reloadOrganizations() }
    }
}
