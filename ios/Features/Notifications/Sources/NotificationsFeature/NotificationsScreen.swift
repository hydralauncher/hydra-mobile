import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
///
/// `-HydraOpen` states (Debug): `notifications.loading`, `notifications.failed`,
/// `notifications.empty`, `notifications.loadMoreFailed` (a long inbox whose second page fails)
/// and `notifications.refreshFailed` (pull to refresh failing over a loaded list) shape the data;
/// `notifications.unread` opens the Unread tab, `notifications.clear` the Clear all alert (see
/// `DebugStates.swift`).
public struct NotificationsScreen: View {
    @State private var model: NotificationsViewModel

    public init(dependencies: HydraDependencies) {
        var notifications = dependencies.notifications
        #if DEBUG
        notifications = DebugNotificationsState.wrap(notifications)
        #endif
        _model = State(initialValue: NotificationsViewModel(
            notifications: notifications,
            friends: dependencies.friends
        ))
    }

    public var body: some View {
        NotificationsContent(model: model)
            .task { await model.start() }
    }
}

struct NotificationsContent: View {
    let model: NotificationsViewModel
    @Environment(\.navigate) private var navigate
    @Environment(\.toast) private var toast
    @State private var confirmClear = false

    var body: some View {
        let state = model.uiState
        content(state)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(HydraColors.background)
            .safeAreaInset(edge: .top, spacing: 0) {
                HydraTabRow(
                    tabs: [
                        HydraTab(String(localized: "All", bundle: #bundle)),
                        HydraTab(String(localized: "Unread", bundle: #bundle), count: state.unreadCount > 0 ? state.unreadCount : nil),
                    ],
                    selectedIndex: state.unreadOnly ? 1 : 0,
                    scrollable: true,
                    onSelect: { model.setUnreadOnly($0 == 1) }
                )
                .padding(.bottom, 8)
            }
            .navigationTitle(String(localized: "Notifications", bundle: #bundle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if state.hasUnread || state.unreadCount > 0 {
                        Button { model.markAllRead() } label: {
                            Label { Text("Mark all as read", bundle: #bundle) } icon: { HydraIconImage(.checkCircle, size: 22) }
                        }
                        .labelStyle(.iconOnly)
                    }
                    if !state.notifications.isEmpty {
                        Menu {
                            Button(role: .destructive) { confirmClear = true } label: {
                                Label(String(localized: "Clear all", bundle: #bundle), systemImage: HydraIcon.trash.systemName ?? "trash")
                            }
                        } label: {
                            Label { Text("More options", bundle: #bundle) } icon: { HydraIconImage(.moreVertical, size: 22) }
                        }
                        .labelStyle(.iconOnly)
                    }
                }
            }
            .alert(String(localized: "Clear all notifications?", bundle: #bundle), isPresented: $confirmClear) {
                Button(String(localized: "Cancel", bundle: #bundle), role: .cancel) {}
                Button(String(localized: "Clear all", bundle: #bundle), role: .destructive) { model.clearAll() }
            } message: {
                Text("Every notification will be removed. This can't be undone.", bundle: #bundle)
            }
            .onAppear { model.onEvent = show }
            #if DEBUG
            .task {
                if DebugOpen.contains("notifications.unread") { model.setUnreadOnly(true) }
                if DebugOpen.contains("notifications.clear") {
                    // After the push settles: an alert asked for mid-transition never shows.
                    try? await Task.sleep(for: .seconds(1))
                    confirmClear = true
                }
                if DebugOpen.contains("notifications.refreshFailed") {
                    try? await Task.sleep(for: .seconds(1))
                    await model.pullToRefresh()
                }
            }
            #endif
    }

    @ViewBuilder
    private func content(_ state: NotificationsUiState) -> some View {
        if state.notifications.isEmpty && state.loading {
            ProgressView().tint(HydraColors.muted)
        } else if state.notifications.isEmpty && state.failed {
            EmptyState(
                icon: .info,
                title: String(localized: "Couldn't load notifications", bundle: #bundle),
                message: String(localized: "Check your connection and try again.", bundle: #bundle)
            ) {
                Button(String(localized: "Retry", bundle: #bundle), systemImage: HydraIcon.sync.systemName ?? "arrow.clockwise") { model.reload() }
                    .hydraButton(.outline, size: .regular)
            }
        } else if state.notifications.isEmpty {
            EmptyState(
                icon: .bell,
                title: String(localized: "You're all caught up", bundle: #bundle),
                message: state.unreadOnly
                    ? String(localized: "No notifications match this filter.", bundle: #bundle)
                    : String(localized: "Friend requests, badges, review replies and likes show up here.", bundle: #bundle)
            )
        } else {
            list(state)
        }
    }

    private func list(_ state: NotificationsUiState) -> some View {
        List {
            ForEach(state.notifications, id: \.id) { notification in
                NotificationRow(
                    notification: notification,
                    requestStatus: state.requestStatus(for: notification),
                    onOpen: { openTarget(notification) },
                    onAnswer: { model.answerRequest(notification, accept: $0) }
                )
                .contentShape(.rect)
                .onTapGesture { openTarget(notification) }
                // Android's trailing X: swipe (a full swipe dismisses at once, as the X did, with
                // no confirmation) and the long-press menu. VoiceOver lists both as actions.
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) { model.delete(notification) } label: {
                        Label(String(localized: "Dismiss", bundle: #bundle), systemImage: "xmark")
                    }
                }
                .contextMenu {
                    Button(role: .destructive) { model.delete(notification) } label: {
                        Label(String(localized: "Dismiss", bundle: #bundle), systemImage: "xmark")
                    }
                }
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(notification.isRead ? HydraColors.background : HydraColors.surfaceLow)
            }
            if state.nextSkip != nil {
                footer(state)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(HydraColors.background)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .refreshable { await model.pullToRefresh() }
    }

    @ViewBuilder
    private func footer(_ state: NotificationsUiState) -> some View {
        if state.failed {
            HStack {
                Text("Couldn't load more notifications", bundle: #bundle)
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(String(localized: "Retry", bundle: #bundle)) { model.loadMore() }.hydraButton(.text)
            }
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
        } else {
            ProgressView()
                .tint(HydraColors.muted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .task(id: state.notifications.count) { model.loadMore() }
        }
    }

    /// Android's `openTarget`: mark it read, then go where it points, if anywhere.
    private func openTarget(_ notification: HydraNotification) {
        model.open(notification)
        if let route = notificationRoute(for: notification) { navigate(route) }
    }

    private func show(_ event: NotificationsEvent) {
        switch event {
        case .actionFailed: toast(Toast(String(localized: "Couldn't do that. Try again.", bundle: #bundle), style: .failure))
        case .refreshFailed: toast(Toast(String(localized: "Couldn't refresh notifications", bundle: #bundle), style: .failure))
        case .allRead: toast(Toast(String(localized: "All notifications marked as read", bundle: #bundle)))
        case .cleared: toast(Toast(String(localized: "Notifications cleared", bundle: #bundle)))
        case .requestAccepted: toast(Toast(String(localized: "Friend request accepted", bundle: #bundle)))
        case .requestRefused: toast(Toast(String(localized: "Friend request refused", bundle: #bundle)))
        }
    }
}

private struct NotificationRow: View {
    let notification: HydraNotification
    let requestStatus: FriendRequestStatus?
    let onOpen: () -> Void
    let onAnswer: (_ accept: Bool) -> Void

    var body: some View {
        let unread = !notification.isRead
        HStack(alignment: .top, spacing: 12) {
            NotificationPicture(notification: notification).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                // One VoiceOver button for what the row says (Android's clickable Row with role
                // Button, merged text); Accept and Refuse stay their own buttons.
                VStack(alignment: .leading, spacing: 4) {
                    Text(notificationText(for: notification.kind))
                        .font(unread ? HydraFont.body.weight(.semibold) : HydraFont.body)
                        .foregroundStyle(unread ? HydraColors.muted : HydraColors.body)
                        .lineLimit(3)
                    if notification.createdAt > 0 {
                        Text(formatRelativeTime(notification.createdAt))
                            .font(HydraFont.labelSmall)
                            .foregroundStyle(HydraColors.secondary)
                    }
                    switch requestStatus {
                    case .accepted: requestStatusText(String(localized: "Friend request accepted", bundle: #bundle))
                    case .refused: requestStatusText(String(localized: "Friend request refused", bundle: #bundle))
                    case .answered: requestStatusText(String(localized: "Friend request already answered", bundle: #bundle))
                    case nil, .pending: EmptyView()
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, onOpen)
                if requestStatus == .pending {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { answerButtons }
                        VStack(alignment: .leading, spacing: 8) { answerButtons }
                    }
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            if unread { HydraColors.brandTeal.frame(width: 3) }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var answerButtons: some View {
        Button(String(localized: "Accept", bundle: #bundle)) { onAnswer(true) }.hydraButton(.primary, size: .small)
        Button(String(localized: "Refuse", bundle: #bundle)) { onAnswer(false) }.hydraButton(.outline, size: .small)
    }

    private func requestStatusText(_ text: String) -> some View {
        Text(text).font(HydraFont.labelMedium).foregroundStyle(HydraColors.secondary)
    }
}

private struct NotificationPicture: View {
    let notification: HydraNotification

    var body: some View {
        if let user = notification.kind.requester {
            UserAvatar(user: user, size: 40)
        } else if let url = notification.pictureUrl {
            RemoteImage(url)
                .frame(width: 40, height: 40)
                .clipShape(.hydraRounded(HydraRadius.medium))
        } else {
            // Fixed, like the 40 pt tile and the avatar beside it (Android's 20dp icon): a glyph
            // that grows with Dynamic Type spills out of its tile.
            HydraIconImage(notification.kind.icon, size: 20)
                .dynamicTypeSize(.large)
                .foregroundStyle(HydraColors.body)
                .frame(width: 40, height: 40)
                .background(HydraColors.surfaceHigh, in: .hydraRounded(HydraRadius.medium))
        }
    }
}

extension NotificationKind {
    /// The person a friend-request notification is about; their avatar is its picture.
    var requester: UserSummary? {
        switch self {
        case let .friendRequestReceived(user), let .friendRequestAccepted(user): user
        default: nil
        }
    }

    var icon: HydraIcon {
        switch self {
        case .friendRequestReceived, .friendRequestAccepted: .userPlus
        case .badgeReceived: .trophy
        case .reviewUpvoted, .replyUpvoted, .screenshotCommentUpvoted: .thumbsUp
        case .reviewReplied, .screenshotCommented: .message
        case .souvenirLiked, .screenshotLiked: .heart
        case .cloudGiftReceived: .hydraLogo
        case .retroAchievementsSyncFailed, .retroAchievementsCredentialsInvalid: .alertTriangle
        case .retroAchievementsCredentialsRestored: .checkCircle
        case .other: .bell
        }
    }
}

#Preview("Inbox") {
    NavigationStack { NotificationsScreen(dependencies: .fake()) }
        .preferredColorScheme(.dark)
}

#Preview("Empty") {
    NavigationStack {
        NotificationsContent(model: NotificationsViewModel(
            notifications: FakeNotificationsRepository(notifications: []),
            friends: FakeFriendsRepository()
        ))
        .task { }
    }
    .preferredColorScheme(.dark)
}
