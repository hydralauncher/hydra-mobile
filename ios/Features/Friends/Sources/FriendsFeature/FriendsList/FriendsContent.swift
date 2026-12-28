import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

private enum FriendsSheet: Identifiable, Equatable {
    case requests, addFriend, picker
    case actions(friendId: String)

    var id: String {
        switch self {
        case .requests: "requests"
        case .addFriend: "addFriend"
        case .picker: "picker"
        case let .actions(friendId): "actions-\(friendId)"
        }
    }
}

/// The Friends tab: requests and add friend up top, then Recent conversations, then friends by
/// presence. Debug states (`-HydraOpen friends.…`) are listed in `FriendsScreen.swift`.
/// Port of Android's `FriendsContent` and `FriendsList`.
struct FriendsContent: View {
    let model: FriendsViewModel
    let recent: FriendsRecentModel

    @Environment(\.account) private var account
    @Environment(\.navigate) private var navigate
    @Environment(\.toast) private var toast

    @State private var sheet: FriendsSheet?
    /// Runs once the sheet is gone, so a push or an alert doesn't compete with its dismissal.
    @State private var afterSheet: (@MainActor () -> Void)?
    @State private var confirmation: FriendConfirmation?
    @State private var recentExpanded = true
    @State private var onlineExpanded = true
    @State private var offlineExpanded = true
    @State private var searchOpen = false
    @State private var searchFocused = false

    var body: some View {
        let success = account.signedIn ? model.state.success : nil
        let allFriends = success.map { $0.online + $0.offline } ?? []
        let shownConfirmation = confirmation?.live(in: allFriends)
        Group {
            if !account.signedIn {
                // Friends, requests and friend codes all need a Hydra account.
                SignInPrompt(
                    icon: .friends,
                    title: String(localized: "Sign in to add friends", bundle: #bundle),
                    message: String(localized: "See what your friends are playing and share your friend code.", bundle: #bundle)
                )
            } else if let success {
                FriendsList(
                    model: model,
                    recent: recent,
                    state: success,
                    expansion: ListExpansion(recent: $recentExpanded, online: $onlineExpanded, offline: $offlineExpanded),
                    onProfileClick: openProfile,
                    onMoreClick: { sheet = .actions(friendId: $0) },
                    onMessageClick: openConversation,
                    onConfirm: { confirmation = $0 },
                    onRequestsClick: { sheet = .requests },
                    onAddFriendClick: { sheet = .addFriend }
                )
                .refreshable { await model.refresh() }
            } else {
                ProgressView()
                    .tint(HydraColors.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(HydraColors.background)
        .navigationTitle(String(localized: "Friends", bundle: #bundle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            let showSearch = success != nil && (searchOpen || !model.query.isEmpty)
            if showSearch {
                ToolbarItem(placement: .principal) {
                    HydraSearchField(
                        text: query,
                        prompt: String(localized: "Search friends", bundle: #bundle),
                        toolbarFocus: $searchFocused,
                        onClose: closeSearch
                    )
                }
            } else {
                ToolbarItem(placement: .principal) {
                    Text("Friends", bundle: #bundle)
                        .font(HydraFont.titleLarge)
                        .foregroundStyle(HydraColors.muted)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                }
            }
            if let success {
                if !showSearch {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: openSearch) {
                            Label(String(localized: "Search friends", bundle: #bundle), hydraIcon: .search)
                        }
                        .hydraIconButton(.plain, tint: HydraColors.muted)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: pickFriend) {
                        Label(String(localized: "New conversation", bundle: #bundle), hydraIcon: .pencil)
                    }
                    .disabled(allFriends.isEmpty)
                }
                MyAvatarToolbarItem(success.me)
            }
        }
        .sheet(item: $sheet, onDismiss: runAfterSheet) { sheet in
            sheetContent(sheet, success: success, allFriends: allFriends)
        }
        .alert(
            shownConfirmation?.title ?? "",
            isPresented: Binding(get: { shownConfirmation != nil }, set: { if !$0 { confirmation = nil } }),
            presenting: shownConfirmation
        ) { confirmation in
            Button(confirmation.confirmLabel, role: .destructive) {
                switch confirmation.type {
                case .undoFriendship: model.undoFriendship(confirmation.user.id)
                case .block: model.blockUser(confirmation.user.id)
                }
            }
            Button(String(localized: "Cancel", bundle: #bundle), role: .cancel) {}
        } message: { confirmation in
            Text(confirmation.message)
        }
        .onChange(of: account.signedIn) { _, signedIn in
            if !signedIn { sheet = nil }
        }
        .task {
            for await event in model.events.stream() {
                event.playHaptic()
                toast(event.toast)
            }
        }
        #if DEBUG
        .task { await openDebugState() }
        #endif
    }

    #if DEBUG
    /// `-HydraOpen friends.<state>` (listed in `FriendsScreen.swift`), once the list has loaded.
    private func openDebugState() async {
        guard let state = FriendsDebug.state else { return }
        for _ in 0..<100 where model.state.success == nil { try? await Task.sleep(for: .milliseconds(50)) }
        guard let success = model.state.success, let friend = (success.online + success.offline).first else { return }
        switch state {
        case "requests", "requests.empty": sheet = .requests
        case "accept":
            // Accepts, then closes the sheet: toasts show under sheets (ToastHost is in TabShell).
            sheet = .requests
            try? await Task.sleep(for: .seconds(1))
            if let request = success.received.first { model.acceptRequest(request.id) }
            try? await Task.sleep(for: .milliseconds(300))
            sheet = nil
        case "addFriend", "addFriend.keyboard": sheet = .addFriend
        case "picker": sheet = .picker
        case "actions": sheet = .actions(friendId: friend.user.id)
        case "undo": confirmation = FriendConfirmation(type: .undoFriendship, user: friend.user)
        case "block": confirmation = FriendConfirmation(type: .block, user: friend.user)
        default:
            guard let code = FriendsDebug.lookupCode else { return }
            sheet = .addFriend
            try? await Task.sleep(for: .milliseconds(600))
            model.onFriendCodeChange(code)
            guard state == "lookup.sent" else { return }
            try? await Task.sleep(for: .seconds(1))
            model.sendFriendRequest()
        }
    }
    #endif

    // MARK: Sheets

    @ViewBuilder
    private func sheetContent(_ sheet: FriendsSheet, success: FriendsSuccess?, allFriends: [Friend]) -> some View {
        switch sheet {
        case .requests:
            if let success {
                RequestsSheet(
                    state: success,
                    onProfileClick: { user in later { openProfile(user) } },
                    onAccept: model.acceptRequest,
                    onRefuse: model.refuseRequest,
                    onCancel: model.cancelRequest
                )
            }
        case .picker:
            FriendPickerSheet(friends: allFriends) { friend in later { openConversation(friend.user) } }
        case let .actions(friendId):
            if let friend = allFriends.first(where: { $0.user.id == friendId }) {
                FriendActionsSheet(
                    friend: friend,
                    onViewProfile: { later { openProfile(friend.user) } },
                    onSendMessage: { later { openConversation(friend.user) } },
                    onOpenGame: { gameId in later { navigate(.game(gameId: gameId)) } },
                    onUndoFriendship: { later { confirmation = FriendConfirmation(type: .undoFriendship, user: friend.user) } },
                    onBlock: { later { confirmation = FriendConfirmation(type: .block, user: friend.user) } }
                )
            } else {
                // The friend is gone (removed elsewhere): close.
                Color.clear.onAppear { self.sheet = nil }
            }
        case .addFriend:
            if let success {
                AddFriendSheet(
                    state: model.addFriendState,
                    myFriendCode: success.myFriendCode,
                    onCodeChange: model.onFriendCodeChange,
                    onLookUp: model.lookUpFriendCode,
                    onPaste: {
                        if let text = UIPasteboard.general.string,
                           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            model.onFriendCodeChange(text)
                        }
                    },
                    onSendRequest: model.sendFriendRequest,
                    onSeeProfile: { user in later { openProfile(user) } },
                    // The sheet confirms the copy itself: a toast would show under it.
                    onCopyCode: { UIPasteboard.general.string = success.myFriendCode }
                )
                .onDisappear { model.resetAddFriend() }
            }
        }
    }

    /// Closes the sheet, then runs `action`.
    private func later(_ action: @escaping @MainActor () -> Void) {
        afterSheet = action
        sheet = nil
    }

    private func runAfterSheet() {
        let action = afterSheet
        afterSheet = nil
        action?()
    }

    // MARK: Search

    private var query: Binding<String> {
        Binding(get: { model.query }, set: { model.onQueryChange($0) })
    }

    private func openSearch() {
        searchOpen = true
        searchFocused = true
    }

    private func closeSearch() {
        searchFocused = false
        searchOpen = false
        model.onQueryChange("")
    }

    private func pickFriend() {
        HydraKeyboard.dismiss()
        sheet = .picker
    }

    // MARK: Navigation

    private func openProfile(_ user: UserSummary) {
        navigate(.profile(
            userId: user.id,
            displayName: user.displayName,
            avatarURL: user.avatarUrl.flatMap(URL.init(string:)),
            isCloudSubscriber: user.isCloudSubscriber
        ))
    }

    private func openConversation(_ user: UserSummary) {
        navigate(.conversation(
            friendId: user.id,
            displayName: user.displayName,
            avatarURL: user.avatarUrl.flatMap(URL.init(string:)),
            isCloudSubscriber: user.isCloudSubscriber
        ))
    }
}

extension FriendsEvent {
    /// The toast Android's snackbar shows for each.
    var toast: Toast {
        switch self {
        case .accepted: Toast(String(localized: "Friend request accepted", bundle: #bundle), style: .success)
        case .refused: Toast(String(localized: "Friend request refused", bundle: #bundle), style: .success)
        case .cancelled: Toast(String(localized: "Request cancelled", bundle: #bundle), style: .success)
        case .removed: Toast(String(localized: "Friend removed", bundle: #bundle), style: .success)
        case .blocked: Toast(String(localized: "User blocked successfully", bundle: #bundle), style: .success)
        case .failed: Toast(String(localized: "That didn't go through. Try again.", bundle: #bundle), style: .failure)
        case .offline: Toast(String(localized: "You're offline. Try again once you're connected.", bundle: #bundle), style: .failure)
        }
    }

    /// A new friend celebrates; a request the server turned down knocks.
    @MainActor func playHaptic() {
        switch self {
        case .accepted: HydraHaptics.celebrate()
        case .failed, .offline: HydraHaptics.error()
        case .refused, .cancelled, .removed, .blocked: break
        }
    }
}

private struct ListExpansion {
    var recent: Binding<Bool>
    var online: Binding<Bool>
    var offline: Binding<Bool>
}

private struct FriendsList: View {
    let model: FriendsViewModel
    let recent: FriendsRecentModel
    let state: FriendsSuccess
    let expansion: ListExpansion
    let onProfileClick: (UserSummary) -> Void
    let onMoreClick: (String) -> Void
    let onMessageClick: (UserSummary) -> Void
    let onConfirm: (FriendConfirmation) -> Void
    let onRequestsClick: () -> Void
    let onAddFriendClick: () -> Void

    @Environment(\.navigate) private var navigate

    var body: some View {
        let needle = model.query.trimmingCharacters(in: .whitespacesAndNewlines)
        let conversations = recent.conversations ?? []
        let shownRecent = conversations.filter { FriendsViewModel.nameMatches($0.conversation.friend.displayName, needle) }
        let shownOfficial = recent.official.flatMap { FriendsViewModel.nameMatches(String(localized: "Hydra", bundle: #bundle), needle) ? $0 : nil }
        let chatting = Set(conversations.map(\.conversation.friend.id))
        let online = state.online.filter { !chatting.contains($0.user.id) }
        let offline = state.offline.filter { !chatting.contains($0.user.id) }
        let friends = Dictionary((state.online + state.offline).map { ($0.user.id, $0) }, uniquingKeysWith: { _, last in last })
        let hasRecent = !shownRecent.isEmpty || shownOfficial != nil
        let paging = recent.paging
        let stillLoading = paging.loadingOlder
            || (!paging.firstPageLoaded && !paging.firstPageFailed)
            || (!needle.isEmpty && paging.hasOlder && !paging.olderFailed)
        let autoLoad = expansion.recent.wrappedValue && paging.firstPageLoaded && !paging.olderFailed

        ScrollView {
            LazyVStack(spacing: 0) {
                if !state.isFiltering {
                    RequestsBar(pending: state.received.count, onRequestsClick: onRequestsClick, onAddFriendClick: onAddFriendClick)
                }

                if !hasRecent && online.isEmpty && offline.isEmpty && !stillLoading {
                    emptyState
                }

                if hasRecent {
                    ExpandableSectionHeader(
                        String(localized: "Recent", bundle: #bundle),
                        isExpanded: expansion.recent.wrappedValue,
                        onToggle: { toggle(expansion.recent) }
                    )
                    if expansion.recent.wrappedValue {
                        if let shownOfficial {
                            RecentOfficialRow(
                                official: shownOfficial,
                                time: recentListTime(shownOfficial.last.createdAt),
                                onClick: { navigate(.officialChat) }
                            )
                        }
                        ForEach(shownRecent.map { (key: "chat-\($0.id)", item: $0) }, id: \.key) { row in
                            recentRow(row.item, friend: friends[row.item.id])
                        }
                    }
                }
                recentEnd(paging: paging, autoLoad: autoLoad, rowCount: conversations.count)

                if !online.isEmpty {
                    ExpandableSectionHeader(
                        String(localized: "Online", bundle: #bundle),
                        isExpanded: expansion.online.wrappedValue,
                        onToggle: { toggle(expansion.online) },
                        leading: { StatusDot(HydraColors.success) },
                        badge: { SectionCount(count: online.count) }
                    )
                    if expansion.online.wrappedValue { friendRows(online, section: "online") }
                }

                if !offline.isEmpty {
                    ExpandableSectionHeader(
                        String(localized: "Offline", bundle: #bundle),
                        isExpanded: expansion.offline.wrappedValue,
                        onToggle: { toggle(expansion.offline) },
                        leading: { StatusDot(HydraColors.offline) },
                        badge: { SectionCount(count: offline.count) }
                    )
                    if expansion.offline.wrappedValue { friendRows(offline, section: "offline") }
                }
            }
            .padding(.bottom, 16)
        }
        .scrollToTopOnTabReselect()
        .scrollEdgeEffectStyle(.soft, for: .top)
    }

    private func toggle(_ binding: Binding<Bool>) {
        withAnimation(HydraMotion.standard) { binding.wrappedValue.toggle() }
    }

    @ViewBuilder
    private func recentRow(_ item: RecentConversation, friend: Friend?) -> some View {
        let row = RecentConversationRow(item: item) { onMessageClick(item.conversation.friend) }
        if let friend {
            let items = FriendActionsMenuItems(
                friend: friend,
                onViewProfile: { onProfileClick(friend.user) },
                onOpenGame: { navigate(.game(gameId: $0)) },
                onConfirm: onConfirm
            )
            row
                .contextMenu { items }
                .accessibilityActions { items }
        } else {
            row
        }
    }

    private func friendRows(_ friends: [Friend], section: String) -> some View {
        ForEach(friends.map { (key: "\(section)-\($0.user.id)", friend: $0) }, id: \.key) { row in
            let friend = row.friend
            FriendRow(
                friend: friend,
                onClick: { onProfileClick(friend.user) },
                onMoreClick: { onMoreClick(friend.user.id) },
                onMessageClick: { onMessageClick(friend.user) }
            )
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if state.isFiltering {
            EmptyState(icon: .search, title: String(localized: "No friends found", bundle: #bundle), message: String(localized: "Try a different name.", bundle: #bundle))
        } else if !state.hasRequests {
            EmptyState(
                icon: .friends,
                title: String(localized: "No friends yet", bundle: #bundle),
                message: String(localized: "You haven't added any friends yet. Share your friend code to get started.", bundle: #bundle)
            ) {
                Button(action: onAddFriendClick) {
                    Label(String(localized: "Add friend", bundle: #bundle), hydraIcon: .userPlus)
                }
                .hydraButton(.primary)
            }
        }
    }

    /// The end of Recent: loads the next page when it scrolls into view, and says when that fails.
    @ViewBuilder
    private func recentEnd(paging: ConversationPaging, autoLoad: Bool, rowCount: Int) -> some View {
        Group {
            if paging.loadingOlder {
                RecentOlderLoading()
            } else if paging.olderFailed {
                RecentOlderFailed(onRetry: recent.loadMore)
            } else if paging.firstPageFailed {
                RecentOlderFailed(message: String(localized: "Couldn't load conversations", bundle: #bundle), onRetry: recent.loadMore)
            } else {
                Color.clear.frame(height: 1)
            }
        }
        // Runs when the end appears and again for each page that arrives while it's still on screen.
        .task(id: LoadMoreTrigger(rowCount: rowCount, autoLoad: autoLoad)) {
            if autoLoad && rowCount > 0 { recent.loadMore() }
        }
    }
}

private struct LoadMoreTrigger: Hashable {
    var rowCount: Int
    var autoLoad: Bool
}
