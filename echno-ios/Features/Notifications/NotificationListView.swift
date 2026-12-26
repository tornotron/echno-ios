import SwiftUI
import EchnoKit

/// The Notifications tab: the signed-in user's inbox, as on Android.
///
/// How many are unread, All or only Unread, and Mark All Read at the top;
/// below, the notifications as cards under Today, Yesterday and Earlier,
/// newest first. An unread card is tinted, with a dot, and tapping it marks
/// it read. Pulling down reloads; the next page loads near the end.
///
/// Reads the session's ``EchnoKit/NotificationInboxStore``, which keeps the
/// bell on Home current. Loads when it first appears and whenever the
/// organization changes; the session clears the store on a switch.
struct NotificationListView: View {

    @Environment(NotificationInboxStore.self) private var store
    @Environment(UnreadNotificationStore.self) private var unread
    @Environment(OrganizationStore.self) private var organizations
    @Environment(\.windowFilters) private var filters

    /// How many cards before the end the next page is asked for.
    private static let loadAhead = 5

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Echno.Space.lg) {
                TopBar(title: "Notifications") { AccountButton() }
                if let summary {
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(Echno.mutedForeground)
                        .padding(.top, -Echno.Space.sm)
                }
                if !store.hasNoInbox {
                    filterRow
                }
                if let error = store.actionError {
                    NoticeCard(message: "Couldn't mark them as read. \(Self.reason(error))") {
                        store.dismissActionError()
                    }
                }
                content
            }
            .padding(.horizontal, Echno.Space.xl)
            .padding(.bottom, Echno.Space.xxl)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .background(Echno.background)
        .navigationTitle("Notifications")
        .toolbar(.hidden, for: .navigationBar)
        // In a task of its own, which the pull only waits for: SwiftUI
        // cancels the refresh's own task when the screen redraws during it.
        .refreshable {
            await Task { await store.reload() }.value
        }
        .task(id: organizations.selected?.id) {
            store.restore(filters.wrappedValue.notificationFilter)
            await store.load()
        }
    }

    /// "3 unread", or that nothing is; nothing while the count is unknown.
    private var summary: String? {
        guard let count = unread.count else { return nil }
        return count > 0 ? "\(count) unread" : "You're all caught up"
    }

    private var filterRow: some View {
        HStack(spacing: Echno.Space.md) {
            Picker(
                "Show",
                selection: Binding(
                    get: { store.filter },
                    set: { filter in
                        filters.wrappedValue.unreadOnly = filter == .unread
                        Task { await store.select(filter) }
                    }
                )
            ) {
                ForEach(NotificationFilter.allCases, id: \.self) { filter in
                    Text(filter.title).tag(filter)
                }
            }
            .pickerStyle(.segmented)

            Button {
                Task { await store.markAllAsRead() }
            } label: {
                // Fills the row, which takes its height from the segmented
                // control, so the two always match, at every text size. The
                // control's own height cannot be set.
                ZStack {
                    Text("Mark All Read")
                        .opacity(store.isMarkingAllRead ? 0 : 1)
                    if store.isMarkingAllRead {
                        ProgressView()
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(store.canMarkAllRead ? Echno.primary : Echno.mutedForeground)
                .padding(.horizontal, Echno.Space.md)
                .frame(maxHeight: .infinity)
                .background(Echno.track, in: RoundedRectangle(cornerRadius: Echno.Radius.tile))
            }
            .buttonStyle(.plain)
            .disabled(!store.canMarkAllRead)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var content: some View {
        if store.notifications.isEmpty {
            if store.isLoading || (!store.hasLoaded && store.error == nil) {
                LoadingState()
                    .frame(minHeight: 240)
            } else if store.hasNoInbox {
                EmptyState(
                    title: "No Inbox for This Account",
                    message: "Notifications go to employees of this organization. Ask your admin to add you as an employee."
                )
            } else if let error = store.error {
                ErrorState(title: "Couldn't Load Your Notifications", message: Self.reason(error)) {
                    Task { await store.reload() }
                }
            } else if store.filter == .unread {
                EmptyState(title: "Nothing Unread", message: "New updates will appear here.")
            } else {
                EmptyState(
                    title: "No Notifications Yet",
                    message: "Leave requests, approvals, low stock and other updates for you will appear here."
                )
            }
        } else {
            if store.isLoading {
                UpdatingIndicator()
            } else if store.error != nil {
                // The list stays usable underneath: what failed is the refresh.
                Label("Couldn't refresh your notifications. Pull down to try again.", systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(Echno.destructive)
            }
            // Once a minute, so "5 min ago" keeps up while the screen is open.
            TimelineView(.periodic(from: .now, by: 60)) { context in
                list(now: context.date)
            }
        }
    }

    private func list(now: Date) -> some View {
        let groups = store.notifications.groupedByDay(now: now, calendar: .current)
        let nearEnd = Set(store.notifications.suffix(Self.loadAhead).map(\.id))
        return LazyVStack(alignment: .leading, spacing: Echno.Space.md) {
            ForEach(groups) { group in
                SectionHeader(title: group.day.title)
                    .padding(.top, group.id == groups.first?.id ? 0 : Echno.Space.sm)
                ForEach(group.notifications) { notification in
                    NotificationCard(notification: notification, now: now) {
                        Task { await store.markAsRead(notification.id) }
                    }
                    .onAppear {
                        if nearEnd.contains(notification.id) {
                            Task { await store.loadMore() }
                        }
                    }
                }
            }
            footer
        }
    }

    /// Under the last card: a spinner while the next page loads, or why it
    /// did not and a way to try again.
    @ViewBuilder
    private var footer: some View {
        if store.isLoadingMore {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 44)
        } else if let error = store.loadMoreError {
            VStack(spacing: Echno.Space.sm) {
                Text("Couldn't load more notifications. \(Self.reason(error))")
                    .font(.subheadline)
                    .foregroundStyle(Echno.mutedForeground)
                    .multilineTextAlignment(.center)
                Button("Try Again") { Task { await store.loadMore() } }
                    .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private static func reason(_ error: any Error) -> String {
        (error as? LocalizedError)?.errorDescription
            ?? "Echno could not be reached. Check your connection and try again."
    }
}

/// One notification: its kind's icon, the title, the message, and the part of
/// the app it is from and when. An unread one is tinted, with a bold title
/// and a dot; VoiceOver says "Unread" and offers to mark it read. A read one
/// does nothing when tapped.
private struct NotificationCard: View {
    let notification: InboxNotification
    let now: Date
    let markRead: () -> Void

    private var isUnread: Bool { !notification.isRead }

    var body: some View {
        Button(action: markRead) {
            HStack(alignment: .top, spacing: Echno.Space.md) {
                IconTile(systemImage: notification.kind.symbol, tone: notification.kind.tone)
                VStack(alignment: .leading, spacing: Echno.Space.xs) {
                    HStack(alignment: .firstTextBaseline, spacing: Echno.Space.sm) {
                        Text(notification.title ?? notification.kind.fallbackTitle)
                            .font(.body.weight(isUnread ? .bold : .medium))
                            .foregroundStyle(Echno.foreground)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if isUnread {
                            StatusDot(tone: .info)
                        }
                    }
                    if let message = notification.message {
                        Text(message)
                            .font(.subheadline)
                            .foregroundStyle(Echno.mutedForeground)
                    }
                    if let meta {
                        Text(meta)
                            .font(.footnote)
                            .foregroundStyle(Echno.mutedForeground)
                    }
                }
            }
            .multilineTextAlignment(.leading)
            .padding(Echno.Space.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isUnread ? Echno.Tint.info : Echno.card, in: RoundedRectangle(cornerRadius: Echno.Radius.card))
            .overlay(
                RoundedRectangle(cornerRadius: Echno.Radius.card)
                    .stroke(Echno.border, lineWidth: Echno.Size.hairline)
            )
        }
        .buttonStyle(.plain)
        .pointerHighlight(.rect(cornerRadius: Echno.Radius.card))
        .disabled(!isUnread)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isUnread ? "Unread" : "")
        .accessibilityHint(isUnread ? "Marks it as read." : "")
        .accessibilityRemoveTraits(isUnread ? [] : .isButton)
    }

    /// "Leave · 5 min ago": the part of the app and the time, whichever are
    /// known.
    private var meta: String? {
        let time = NotificationAge(notification.createdAt, now: now, calendar: .current)?
            .label(now: now, calendar: .current, locale: .current)
        let parts = [notification.kind?.category.label, time].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

extension NotificationCategory {
    var label: String {
        switch self {
        case .leave: "Leave"
        case .approvals: "Approvals"
        case .materials: "Materials"
        case .documents: "Documents"
        }
    }
}

extension NotificationKind? {
    /// The name of a notification that came without a title, as Android
    /// words it.
    var fallbackTitle: String {
        switch self {
        case .leaveSubmitted: "Leave request submitted"
        case .leavePendingApproval: "Leave request pending your approval"
        case .leaveApproved: "Leave approved"
        case .leaveRejected: "Leave rejected"
        case .leaveCancelled: "Leave cancelled"
        case .leaveBalanceLow: "Leave balance low"
        case .leaveReminder: "Leave reminder"
        case .approvalDelegated: "Approval delegated to you"
        case .materialLowStock: "Material running low"
        case .documentReversalApproved: "Reversal approved"
        case .documentReversalRejected: "Reversal rejected"
        case nil: "Notification"
        }
    }

    var symbol: String {
        switch self {
        case .leavePendingApproval, .approvalDelegated: "checkmark.seal"
        case .materialLowStock: "shippingbox"
        case .documentReversalApproved, .documentReversalRejected: "doc.text"
        case nil: MainTab.notifications.symbol
        default: "calendar"
        }
    }

    /// Good news green, bad news red, something to act on amber, the rest
    /// blue; grey when it is unknown or moot. Android's colours.
    var tone: Tone {
        switch self {
        case .leaveApproved, .documentReversalApproved: .success
        case .leaveRejected, .documentReversalRejected: .danger
        case .leavePendingApproval, .leaveBalanceLow, .materialLowStock: .warning
        case .leaveSubmitted, .leaveReminder, .approvalDelegated: .info
        case .leaveCancelled, nil: .neutral
        }
    }
}

// MARK: - Previews

@MainActor
private func notificationsPreview(_ result: Result<[InboxNotification], any Error> = .success(InboxNotification.previews)) -> some View {
    let session = SessionController.preview(notifications: result)
    return NavigationStack { NotificationListView() }
        .environment(session)
        .environment(session.users)
        .environment(session.organizations)
        .environment(session.notifications)
        .environment(session.unreadNotifications)
        .task { await session.loadWorkspace() }
}

#Preview("Inbox") { notificationsPreview() }

#Preview("None yet") { notificationsPreview(.success([])) }

#Preview("No inbox") {
    notificationsPreview(.failure(APIError(message: "No inbox", status: 403)))
}
