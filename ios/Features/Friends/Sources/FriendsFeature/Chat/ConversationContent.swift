import SwiftUI
import UIKit
import HydraDesign
import HydraModel
import HydraUI

// Port of Android's `ConversationScreen` body: the top bar, the message list and its scroll rules,
// the composer, and the sheets a message or the friend opens.

/// A link waiting on "You're leaving Hydra".
private struct LeavingLink: Identifiable {
    let url: String
    var id: String { url }
}

struct ConversationContent: View {
    @Bindable var model: ConversationViewModel

    @Environment(\.navigate) private var navigate
    @Environment(\.toast) private var toast
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.clearChatNotifications) private var clearChatNotifications
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Spoiler images you uncovered, and the image open full screen.
    @State private var revealed: Set<String> = []
    @State private var viewerImages: [FullscreenImage] = []
    @State private var viewerSelection: FullscreenImage.ID?

    @State private var friendOptions = false
    @State private var afterOptions: (@MainActor () -> Void)?
    @State private var confirmation: FriendConfirmation?
    @State private var pickerFor: Int?
    @State private var emojiPanel = EmojiPanelState.closed
    @State private var leaving: LeavingLink?
    @State private var flashSeq: Int?
    @State private var flashTask: Task<Void, Never>?

    @State private var position = ScrollPosition(idType: String.self)
    @State private var edges = ListEdges()
    @State private var listWidth: CGFloat = 390
    @State private var appeared = false
    #if DEBUG
    @State private var debugStateOpened = false
    #endif
    /// The keyboard's height above the bottom safe area, once it has shown: the emoji panel's.
    @State private var keyboardHeight: CGFloat?

    private var friend: UserSummary { model.shownFriend }

    var body: some View {
        let thread = model.thread
        let rows = chatRows(thread.messages, newMessagesFromSeq: model.dividerSeq)
        let replyTo = model.replyToSeq.flatMap { seq in thread.messages.first { $0.seq == seq } }
        messages(thread: thread, rows: rows)
            .overlay(alignment: .bottomTrailing) {
                if !edges.atBottom && !thread.messages.isEmpty {
                    JumpToLatest(unseen: model.unseen) { scrollToBottom() }
                        .padding(.trailing, 12)
                        .padding(.bottom, 4)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .animation(HydraMotion.animation(HydraMotion.quick, reduceMotion: reduceMotion), value: edges.atBottom)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(HydraColors.background.ignoresSafeArea())
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { listWidth = $0 }
            .scrollEdgeEffectHidden(true, for: .bottom)
            .safeAreaBar(edge: .bottom) {
                Composer(
                    model: model,
                    canSend: thread.canSend,
                    typing: model.typing,
                    replyTo: replyTo,
                    emojiPanel: $emojiPanel,
                    keyboardHeight: keyboardHeight,
                    onShowReply: { if let seq = replyTo?.seq { jumpTo(seq) } }
                )
                .toastsRestAbove()
            }
            // While the emoji panel is up it holds the keyboard's space, so the list and the
            // composer stay put as one replaces the other.
            .ignoresSafeArea(emojiPanel.holdsSpace ? .keyboard : [], edges: .bottom)
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
                keyboardWillChange(note)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .toolbarVisibility(.hidden, for: .tabBar)
            .onAppear {
                appeared = true
                model.onVisible(scenePhase == .active, clearChatNotifications: clearChatNotifications)
            }
            .onDisappear {
                appeared = false
                model.onVisible(false, clearChatNotifications: clearChatNotifications)
            }
            .onChange(of: scenePhase) { _, phase in
                if appeared { model.onVisible(phase == .active, clearChatNotifications: clearChatNotifications) }
            }
            .onChange(of: edges.end, initial: true) { _, end in model.listMoved(to: end) }
            .onChange(of: model.scrollToBottomRequests) { scrollToBottom() }
            .task {
                for await event in model.events.stream() {
                    switch event {
                    case let .friendAction(done):
                        if done { dismiss() } else { toast(Toast(String(localized: "That didn't go through. Try again.", bundle: #bundle), style: .failure)) }
                    case .reportSent:
                        toast(Toast(String(localized: "Report sent. Thanks, moderators will review it.", bundle: #bundle), style: .success))
                    }
                }
            }
            .sheet(isPresented: $friendOptions, onDismiss: runAfterOptions) { friendOptionsSheet }
            .alert(
                confirmation?.title ?? "",
                isPresented: Binding(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }),
                presenting: confirmation
            ) { confirmation in
                Button(confirmation.confirmLabel, role: .destructive) {
                    switch confirmation.type {
                    case .undoFriendship: model.undoFriendship()
                    case .block: model.blockFriend()
                    }
                }
                Button(String(localized: "Cancel", bundle: #bundle), role: .cancel) {}
            } message: { confirmation in
                Text(confirmation.message)
            }
            .sheet(isPresented: Binding(get: { model.reportSeq != nil }, set: { if !$0 { model.cancelReport() } })) {
                ReportMessageSheet(
                    sending: model.reportSending,
                    error: model.reportError,
                    onSend: model.sendReport,
                    onEdit: model.clearReportError,
                    onDismiss: model.cancelReport
                )
            }
            .sheet(isPresented: Binding(get: { pickerFor != nil }, set: { if !$0 { pickerFor = nil } })) {
                if let seq = pickerFor {
                    EmojiPickerSheet(
                        title: String(localized: "Choose a reaction", bundle: #bundle),
                        recent: model.recentEmoji,
                        selected: thread.messages.first { $0.seq == seq }?.reactions.first { $0.fromMe }?.emoji,
                        onPick: { emoji in
                            model.react(seq: seq, emoji: emoji)
                            pickerFor = nil
                        },
                        onDismiss: { pickerFor = nil }
                    )
                }
            }
            .sheet(item: $leaving) { link in
                LeavingHydraSheet(
                    url: link.url,
                    onOpen: { trust in
                        if trust { model.trustHost(linkHost(link.url)) }
                        leaving = nil
                        if let url = chatLinkURL(link.url) { openURL(url) }
                    },
                    onDismiss: { leaving = nil }
                )
            }
            .fullscreenImageViewer(images: viewerImages, selection: $viewerSelection, closeLabel: String(localized: "Close image", bundle: #bundle))
            #if DEBUG
            .task { await openDebugState() }
            #endif
    }

    // MARK: List

    @ViewBuilder
    private func messages(thread: ChatThread, rows: [ChatRow]) -> some View {
        if thread.messages.isEmpty && thread.load == .error {
            LoadFailed(onRetry: model.retryLoad)
        } else if thread.messages.isEmpty && thread.load != .loaded {
            ProgressView()
                .tint(HydraColors.muted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if thread.messages.isEmpty {
            NoMessages(friendName: friend.displayName)
        } else {
            ChatList(
                rows: rows,
                loadingOlder: thread.loadingOlder,
                canLoadOlder: thread.hasMoreBefore && !thread.loadingOlder,
                position: $position,
                edges: $edges,
                onLoadOlder: model.loadOlder
            ) { row in
                switch row {
                case let .day(day, _): DayDivider(day: day)
                case .newMessages: NewMessagesDivider()
                case let .message(messageRow): messageView(messageRow, canSend: thread.canSend)
                }
            }
        }
    }

    private func messageView(_ row: ChatMessageRow, canSend: Bool) -> some View {
        let message = row.message
        let seq = message.seq
        let highlight: Highlight = if seq != nil && seq == flashSeq {
            .flash
        } else if seq != nil && (seq == model.replyToSeq || seq == pickerFor) {
            .active
        } else {
            .none
        }
        return MessageRow(
            row: row,
            friendName: friend.displayName,
            maxBubbleWidth: maxBubbleWidth(listWidth: listWidth),
            highlight: highlight,
            canSend: canSend,
            revealedImages: revealed,
            actions: MessageActions(
                canSend: canSend,
                onReact: { emoji in if let seq { model.react(seq: seq, emoji: emoji) } },
                onMoreReactions: { pickerFor = seq },
                onReply: { if let seq { model.replyTo(seq: seq) } },
                onCopy: {
                    UIPasteboard.general.string = message.text
                    // iOS doesn't confirm a copy itself.
                    toast(Toast(String(localized: "Copied", bundle: #bundle)))
                },
                onReport: { if let seq { model.startReport(seq: seq) } }
            ),
            onSwipeReply: { if let seq { model.replyTo(seq: seq) } },
            onQuoteClick: { if let reply = message.replyToSeq { jumpTo(reply) } },
            onLinkClick: openLink,
            onReactionClick: { emoji in if let seq { model.react(seq: seq, emoji: emoji) } },
            onRevealImage: { id in revealed.insert(id) },
            onOpenImage: { image in openImage(image, of: message) },
            onRetry: { model.retry(messageId: message.id) },
            onRemove: { model.dismiss(messageId: message.id) }
        )
    }

    private func openImage(_ image: ChatImage, of message: ChatMessage) {
        guard let shown = viewerImage(image, sender: message.fromMe ? String(localized: "You", bundle: #bundle) : friend.displayName, createdAt: message.createdAt) else { return }
        viewerImages = [shown]
        viewerSelection = shown.id
    }

    private func openLink(_ url: String) {
        if model.trustedHosts.contains(linkHost(url)) {
            if let link = chatLinkURL(url) { openURL(link) }
        } else {
            leaving = LeavingLink(url: url)
        }
    }

    private func scrollToBottom() {
        withAnimation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion)) {
            position.scrollTo(edge: .bottom)
        }
    }

    private func jumpTo(_ seq: Int) {
        guard let message = model.thread.messages.first(where: { $0.seq == seq }) else { return }
        withAnimation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion)) {
            position.scrollTo(id: message.id, anchor: .center)
        }
        flashTask?.cancel()
        flashTask = Task {
            flashSeq = seq
            guard (try? await Task.sleep(for: .milliseconds(1_600))) != nil else { return }
            flashSeq = nil
        }
    }

    /// Remembers how far the keyboard rises above the home indicator, so the emoji panel takes
    /// exactly its place (Android's saved IME height).
    private func keyboardWillChange(_ note: Notification) {
        if let height = KeyboardChange(note)?.height { keyboardHeight = height }
    }

    // MARK: Top bar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            ConversationTitle(
                friend: friend,
                friendState: model.friendState,
                typing: model.typing,
                onProfileClick: openProfile,
                onGameClick: { leave(for: .game(gameId: $0)) }
            )
        }
        if model.friendState != nil {
            ToolbarItem(placement: .topBarTrailing) {
                Button(String(localized: "Options for \(friend.displayName)", bundle: #bundle), systemImage: symbol(.moreVertical)) { friendOptions = true }
                    .labelStyle(.iconOnly)
            }
        }
    }

    private func leave(for route: AppRoute) {
        HydraKeyboard.dismiss()
        navigate(route)
    }

    private func openProfile() {
        leave(for: .profile(
            userId: friend.id,
            displayName: friend.displayName,
            avatarURL: friend.avatarUrl.flatMap(URL.init(string:)),
            isCloudSubscriber: friend.isCloudSubscriber
        ))
    }

    @ViewBuilder
    private var friendOptionsSheet: some View {
        if let state = model.friendState {
            FriendActionsSheet(
                friend: state,
                onViewProfile: { later(openProfile) },
                onSendMessage: {},
                onOpenGame: { gameId in later { leave(for: .game(gameId: gameId)) } },
                onUndoFriendship: { later { confirmation = FriendConfirmation(type: .undoFriendship, user: friend) } },
                onBlock: { later { confirmation = FriendConfirmation(type: .block, user: friend) } },
                showSendMessage: false
            )
        } else {
            // No longer friends (removed elsewhere): close.
            Color.clear.onAppear { friendOptions = false }
        }
    }

    /// Closes the options sheet, then runs `action`, so a push or an alert doesn't race the dismissal.
    private func later(_ action: @escaping @MainActor () -> Void) {
        afterOptions = action
        friendOptions = false
    }

    private func runAfterOptions() {
        let action = afterOptions
        afterOptions = nil
        action?()
    }

    // MARK: Debug

    #if DEBUG
    /// `-HydraOpen chat.<state>`: the states listed at the top of ConversationScreen.swift.
    private func openDebugState() async {
        // Once: the task runs again each time the screen comes back from a push or the viewer.
        guard !debugStateOpened, let state = DebugOpen.states.first(where: { $0.hasPrefix("chat.") }) else { return }
        debugStateOpened = true
        // Let the thread load and the list settle first.
        try? await Task.sleep(for: .milliseconds(600))
        let messages = model.thread.messages
        let friendMessage = messages.last { !$0.fromMe && $0.seq != nil }
        switch state {
        case "chat.options": friendOptions = true
        case "chat.undo": confirmation = FriendConfirmation(type: .undoFriendship, user: friend)
        case "chat.block": confirmation = FriendConfirmation(type: .block, user: friend)
        case "chat.report": if let seq = friendMessage?.seq { model.startReport(seq: seq) }
        case "chat.picker": pickerFor = friendMessage?.seq
        case "chat.emoji": emojiPanel = .open
        // The keyboard first, so the panel takes its measured height.
        case "chat.emojiAfterKeyboard":
            if let seq = friendMessage?.seq { model.replyTo(seq: seq) }
            try? await Task.sleep(for: .milliseconds(1_500))
            emojiPanel = .open
        // Keyboard, panel, then keyboard again: a new reply focuses the field.
        case "chat.keyboardAfterEmoji":
            let friendSeqs = messages.filter { !$0.fromMe }.compactMap(\.seq)
            guard friendSeqs.count > 1 else { break }
            model.replyTo(seq: friendSeqs[friendSeqs.count - 1])
            try? await Task.sleep(for: .milliseconds(1_500))
            emojiPanel = .open
            try? await Task.sleep(for: .milliseconds(1_500))
            model.replyTo(seq: friendSeqs[friendSeqs.count - 2])
        case "chat.reply": if let seq = friendMessage?.seq { model.replyTo(seq: seq) }
        case "chat.leaving": leaving = LeavingLink(url: "https://eldenring.wiki.fextralife.com/Builds")
        case "chat.leavingInsecure": leaving = LeavingLink(url: "http://example.com/a-long/path?with=query&and=more")
        case "chat.draft": model.onDraftChange("See you at nine? I'll bring the snacks")
        case "chat.tooLong":
            model.onDraftChange(String(repeating: "This message keeps going and going. ", count: 57))
        // With `-HydraChatScenario failed`, whose sends hit the rate limit and reactions fail.
        case "chat.cooldown":
            model.onDraftChange("One more thing")
            model.send()
        case "chat.reactFailed": if let seq = friendMessage?.seq { model.react(seq: seq, emoji: "🔥") }
        case "chat.composerImages": model.addImages(uris: ChatScenario.sampleImageURLs())
        case "chat.top": position.scrollTo(edge: .top)
        case "chat.middle": if messages.count > 4 { position.scrollTo(id: messages[messages.count / 2].id, anchor: .center) }
        case "chat.viewer":
            if let message = messages.last(where: { $0.hasImages && $0.status == .sent }), let image = message.images.first {
                openImage(image, of: message)
            }
        default: break
        }
    }
    #endif
}

/// The friend in the top bar: avatar, name, and what they're up to. Tapping opens their profile;
/// the game they're playing opens the game.
private struct ConversationTitle: View {
    let friend: UserSummary
    let friendState: Friend?
    let typing: Bool
    let onProfileClick: @MainActor () -> Void
    let onGameClick: @MainActor (String) -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onProfileClick) {
                UserAvatar(user: friend, size: 36, presence: friendState?.presence, cornerRadius: 18, orbSize: 10)
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Button(action: onProfileClick) {
                    Text(friend.displayName)
                        .font(HydraFont.titleMedium)
                        .foregroundStyle(HydraColors.muted)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .accessibilityHint(String(localized: "View \(friend.displayName)'s profile", bundle: #bundle))
                status
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 14)
        .frame(minHeight: 44)
        // Glass behind the title, not around it: wrapping the avatar would tint it.
        .background { Color.clear.glassEffect(.regular, in: Capsule()) }
    }

    @ViewBuilder
    private var status: some View {
        if typing {
            HStack(spacing: 6) {
                RecentTypingDots(color: HydraColors.successText)
                Text("typing…", bundle: #bundle)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(HydraColors.successText)
            }
        } else if friendState?.presence == .inGame, let game = friendState?.currentGame {
            Button { onGameClick(game.game.id) } label: {
                FriendGameLine(currentGame: game)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Open \(game.game.title)", bundle: #bundle))
        } else if friendState?.presence == .online || friendState?.presence == .inGame {
            Text("Online", bundle: #bundle)
                .font(.caption.weight(.medium))
                .foregroundStyle(HydraColors.secondary)
        } else if friendState?.presence == .offline {
            Text(String(localized: "chat_offline", defaultValue: "Offline", bundle: #bundle))
                .font(.caption)
                .foregroundStyle(HydraColors.placeholder)
        }
    }
}

private struct NoMessages: View {
    let friendName: String

    var body: some View {
        VStack(spacing: 8) {
            let tile = RoundedRectangle(cornerRadius: 14, style: .continuous)
            HydraIconImage(.message)
                .font(.title2)
                .foregroundStyle(HydraColors.secondary)
                .frame(width: 56, height: 56)
                .background(HydraColors.surfaceLow, in: tile)
                .overlay(tile.strokeBorder(HydraColors.border, lineWidth: 1))
                .padding(.bottom, 8)
                .accessibilityHidden(true)
            Text("No messages yet", bundle: #bundle)
                .font(HydraFont.titleMedium)
                .foregroundStyle(HydraColors.muted)
            Text("Say hi to \(friendName).", bundle: #bundle)
                .font(HydraFont.body)
                .foregroundStyle(HydraColors.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
