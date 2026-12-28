import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

// Port of Android's `chat/OfficialChat.kt`: the Hydra team's read-only announcements. Its row in
// the Friends tab (`OfficialConversation`, `OfficialConversationRow`) is the Friends list's
// `RecentOfficial` / `RecentOfficialRow`.

@MainActor @Observable
final class OfficialChatViewModel {
    private(set) var thread: ChatThread
    /// Where "New messages" sits: before the first message after what you'd read, placed once the
    /// thread first loads.
    private(set) var dividerSeq: Int?

    @ObservationIgnored private let officialChat: any OfficialChatRepository
    @ObservationIgnored private var opened = false
    @ObservationIgnored private var jobs: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var dividerPlaced = false
    @ObservationIgnored private var atBottom = true
    /// The screen is on top and the app is active (Android's resumed lifecycle).
    @ObservationIgnored private var visible = false
    @ObservationIgnored private var readTrigger: OfficialReadTrigger?

    init(officialChat: any OfficialChatRepository) {
        self.officialChat = officialChat
        thread = officialChat.currentThread
        placeDividerOnce()
    }

    isolated deinit {
        for job in jobs.values { job.cancel() }
    }

    /// Opens the thread the first time (Kotlin does it in `init`), then follows it.
    func start() async {
        if !opened {
            opened = true
            open()
        }
        for await thread in officialChat.thread where thread != self.thread {
            self.thread = thread
            placeDividerOnce()
            updateReadState()
        }
    }

    func open() {
        launch { [officialChat] in try? await officialChat.open() }
    }

    func loadOlder() {
        launch { [officialChat] in try? await officialChat.loadOlder() }
    }

    func markRead() {
        officialChat.markRead()
    }

    /// The screen came on top with the app active, or left (Android's resume / pause).
    func onVisible(_ visible: Bool) {
        self.visible = visible
        updateReadState()
    }

    /// The list scrolled to its newest messages, or away from them.
    func listMoved(atBottom: Bool) {
        self.atBottom = atBottom
        updateReadState()
    }

    private func placeDividerOnce() {
        guard !dividerPlaced, thread.load == .loaded else { return }
        dividerPlaced = true
        dividerSeq = firstUnreadSeq(thread, friendOnly: false)
    }

    /// Marks the thread read once its newest messages are on screen, only while you can see them.
    private func updateReadState() {
        let trigger = OfficialReadTrigger(atBottom: atBottom, visible: visible, latestSeq: thread.latestSeq, load: thread.load)
        guard trigger != readTrigger else { return }
        readTrigger = trigger
        if trigger.atBottom && trigger.visible && trigger.load == .loaded { markRead() }
    }

    private func launch(_ work: @escaping @MainActor () async -> Void) {
        let id = UUID()
        jobs[id] = Task { [weak self] in
            await work()
            self?.jobs[id] = nil
        }
    }
}

struct OfficialChatContent: View {
    let model: OfficialChatViewModel

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    @State private var revealed: Set<String> = []
    @State private var viewerImages: [FullscreenImage] = []
    @State private var viewerSelection: FullscreenImage.ID?
    @State private var appeared = false
    @State private var position = ScrollPosition(idType: String.self)
    @State private var edges = ListEdges()
    @State private var listWidth: CGFloat = 390

    private static var name: String { String(localized: "Hydra", bundle: #bundle) }

    var body: some View {
        let thread = model.thread
        let rows = chatRows(thread.messages, newMessagesFromSeq: model.dividerSeq)
        messages(thread: thread, rows: rows)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(HydraColors.background.ignoresSafeArea())
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { listWidth = $0 }
            .safeAreaBar(edge: .bottom) {
                Text("Only Hydra can send messages here.", bundle: #bundle)
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { OfficialTitle() }
            }
            .toolbarVisibility(.hidden, for: .tabBar)
            .onAppear {
                appeared = true
                model.onVisible(scenePhase == .active)
            }
            .onDisappear {
                appeared = false
                model.onVisible(false)
            }
            .onChange(of: scenePhase) { _, phase in
                if appeared { model.onVisible(phase == .active) }
            }
            .onChange(of: edges.atBottom, initial: true) { _, atBottom in model.listMoved(atBottom: atBottom) }
            .fullscreenImageViewer(images: viewerImages, selection: $viewerSelection, closeLabel: String(localized: "Close image", bundle: #bundle))
    }

    @ViewBuilder
    private func messages(thread: ChatThread, rows: [ChatRow]) -> some View {
        if thread.messages.isEmpty && thread.load == .error {
            LoadFailed(onRetry: model.open)
        } else if thread.messages.isEmpty && thread.load != .loaded {
            ProgressView()
                .tint(HydraColors.muted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if thread.messages.isEmpty {
            OfficialEmpty()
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
                case let .message(messageRow):
                    MessageRow(
                        row: messageRow,
                        friendName: Self.name,
                        maxBubbleWidth: maxBubbleWidth(listWidth: listWidth),
                        highlight: .none,
                        canSend: false,
                        revealedImages: revealed,
                        actions: nil,
                        onLinkClick: { link in if let url = chatLinkURL(link) { openURL(url) } },
                        onRevealImage: { id in revealed.insert(id) },
                        onOpenImage: { image in
                            guard let shown = viewerImage(image, sender: Self.name, createdAt: messageRow.message.createdAt) else { return }
                            viewerImages = [shown]
                            viewerSelection = shown.id
                        }
                    )
                }
            }
        }
    }
}

private struct OfficialReadTrigger: Equatable {
    let atBottom: Bool
    let visible: Bool
    let latestSeq: Int
    let load: ChatThread.Load
}

private struct OfficialTitle: View {
    var body: some View {
        HStack(spacing: 10) {
            RecentOfficialAvatar(size: 36)
            VStack(alignment: .leading, spacing: 1) {
                OfficialName()
                    .accessibilityAddTraits(.isHeader)
                Text("Announcements from the Hydra team", bundle: #bundle)
                    .font(.caption)
                    .foregroundStyle(HydraColors.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 14)
        .frame(minHeight: 44)
        // The same glass as a friend's title, so the history scrolling under it stays legible.
        .background { Color.clear.glassEffect(.regular, in: Capsule()) }
        .accessibilityElement(children: .combine)
    }
}

/// "Hydra" with the official account's check.
private struct OfficialName: View {
    var body: some View {
        HStack(spacing: 6) {
            Text("Hydra", bundle: #bundle)
                .font(HydraFont.titleMedium.weight(.bold))
                .foregroundStyle(HydraColors.muted)
                .lineLimit(1)
            HydraIconImage(.checkCircle, size: 14, relativeTo: .caption)
                .font(.caption.weight(.semibold))
                .foregroundStyle(HydraColors.muted)
                .accessibilityLabel(String(localized: "Official Hydra account", bundle: #bundle))
        }
    }
}

private struct OfficialEmpty: View {
    var body: some View {
        VStack(spacing: 8) {
            RecentOfficialAvatar(size: 56)
                .padding(.bottom, 8)
            Text("No messages yet", bundle: #bundle)
                .font(HydraFont.titleMedium)
                .foregroundStyle(HydraColors.muted)
            Text("News and updates from Hydra will show up here.", bundle: #bundle)
                .font(HydraFont.body)
                .foregroundStyle(HydraColors.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
