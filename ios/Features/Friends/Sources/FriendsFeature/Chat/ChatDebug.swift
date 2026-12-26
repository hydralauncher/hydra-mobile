#if DEBUG
import Foundation
import Synchronization
import UIKit
import HydraData
import HydraModel

// Debug-only: scripted chat repositories for previews and the screenshot
// scenarios behind `-HydraChatScenario <name>` (with `-HydraFakes YES`):
//
//   conversation: long, images, empty, loading, error, notFriends, offline, typing, failed, noImages
//   official chat: officialLong, officialEmpty, officialLoading, officialError
//
// The fakes in HydraData can't show these: their `open` marks everything read, nothing types,
// sends always succeed and there are no images on disk.

/// A `ChatRepository` for one conversation whose results you choose and whose calls are recorded.
final class ScriptedChatRepository: ChatRepository {
    struct Script: Sendable {
        /// What `open` leaves the thread as.
        var openLoad: ChatThread.Load = .loaded
        var sendResult: ChatSendResult = .sent
        var retryResult: ChatSendResult = .sent
        var reactResult: ChatReactResult = .saved
        var reportResult: ChatReportResult = .sent
        var reportDelay: Duration = .zero
        /// Pages `loadOlder` prepends, oldest page last.
        var olderPages: [[ChatMessage]] = []
        var prepare: @Sendable (_ uris: [String], _ held: [ChatDraftImage]) -> ChatImagePick = { uris, held in
            ChatImagePick(images: uris.enumerated().map { offset, uri in
                let path = URL(string: uri)?.path ?? uri
                return ChatDraftImage(id: "draft-\(held.count + offset)", path: path, contentType: "image/png", width: 1200, height: 800, bytes: 250_000)
            }, error: nil)
        }
    }

    struct Records: Sendable {
        var sent: [(text: String, replyToSeq: Int?, images: [ChatDraftImage])] = []
        var reactions: [(seq: Int, emoji: String?)] = []
        var reports: [(seq: Int, reason: ChatReportReason, details: String)] = []
        var discarded: [ChatDraftImage] = []
        var prepared: [[String]] = []
        var retried: [String] = []
        var dismissed: [String] = []
        var markReadCount = 0
        var typingNotified = 0
        var visible: [String?] = []
        var olderLoads = 0
        var opens = 0
    }

    let friendId: String
    private let threadState: ValueBroadcast<ChatThread>
    private let typingState: ValueBroadcast<Set<String>>
    private let trusted: ValueBroadcast<Set<String>>
    private let imagesState: ValueBroadcast<Bool>
    private let scriptState: Mutex<Script>
    private let recordState = Mutex(Records())
    private let nextSeq: Mutex<Int>

    init(
        friendId: String = FakeData.ana.id,
        thread: ChatThread,
        typing: Bool = false,
        imagesEnabled: Bool = true,
        trustedHosts: Set<String> = [],
        script: Script = Script()
    ) {
        self.friendId = friendId
        threadState = ValueBroadcast(thread)
        typingState = ValueBroadcast(typing ? [friendId] : [])
        trusted = ValueBroadcast(trustedHosts)
        imagesState = ValueBroadcast(imagesEnabled)
        scriptState = Mutex(script)
        nextSeq = Mutex(thread.latestSeq + 1)
    }

    var records: Records { recordState.withLock { $0 } }
    var script: Script {
        get { scriptState.withLock { $0 } }
        set { scriptState.withLock { $0 = newValue } }
    }

    /// Changes the thread as the socket would.
    func update(_ transform: (inout ChatThread) -> Void) { threadState.update(transform) }
    func setTyping(_ typing: Bool) { typingState.send(typing ? [friendId] : []) }
    func setImagesEnabled(_ enabled: Bool) { imagesState.send(enabled) }

    /// A message from the friend arriving.
    func receive(_ text: String) {
        let seq = nextSeq.withLock { seq in defer { seq += 1 }; return seq }
        update { $0.messages.append(ChatMessage(id: "in-\(seq)", seq: seq, fromMe: false, text: text, createdAt: currentMillis())) }
    }

    func conversations() -> AsyncStream<[ChatConversation]> { AsyncStream { $0.yield([]) } }
    func incomingMessages() -> AsyncStream<String> { AsyncStream { _ in } }
    var conversationPaging: AsyncStream<ConversationPaging> { AsyncStream { $0.yield(ConversationPaging(firstPageLoaded: true)) } }
    var currentConversationPaging: ConversationPaging { ConversationPaging(firstPageLoaded: true) }
    func loadMoreConversations() {}
    var imagesEnabled: AsyncStream<Bool> { imagesState.stream() }
    var currentImagesEnabled: Bool { imagesState.value }
    var totalUnread: AsyncStream<Int> { AsyncStream { $0.yield(0) } }
    var currentTotalUnread: Int { 0 }
    var typing: AsyncStream<Set<String>> { typingState.stream() }
    var currentTyping: Set<String> { typingState.value }

    func thread(friendId: String) -> AsyncStream<ChatThread> { threadState.stream() }
    func currentThread(friendId: String) -> ChatThread { threadState.value }

    func open(friend: UserSummary) async throws {
        recordState.withLock { $0.opens += 1 }
        let load = script.openLoad
        update { $0.load = load }
    }

    func loadOlder(friendId: String) async throws {
        recordState.withLock { $0.olderLoads += 1 }
        let page = scriptState.withLock { script -> [ChatMessage]? in
            script.olderPages.isEmpty ? nil : script.olderPages.removeFirst()
        }
        let more = !script.olderPages.isEmpty
        update { thread in
            if let page { thread.messages.insert(contentsOf: page, at: 0) }
            thread.hasMoreBefore = more
        }
    }

    func send(friend: UserSummary, text: String, replyToSeq: Int?, images: [ChatDraftImage]) async throws -> ChatSendResult {
        recordState.withLock { $0.sent.append((text, replyToSeq, images)) }
        let result = script.sendResult
        let status: ChatMessage.Status? = switch result {
        case .sent: .sent
        case .failed, .rateLimited(_, kept: true): .failed
        case .rateLimited, .notFriends: nil
        }
        if let status {
            let seq = status == .sent ? nextSeq.withLock { seq in defer { seq += 1 }; return seq } : nil
            let reply = replyToSeq.flatMap { target in threadState.value.messages.first { $0.seq == target } }
            update { thread in
                thread.messages.append(ChatMessage(
                    id: "out-\(UUID().uuidString.prefix(6))", seq: seq, fromMe: true, text: text, createdAt: currentMillis(), status: status,
                    replyToSeq: replyToSeq,
                    reply: reply.map { ChatReply(fromMe: $0.fromMe, text: $0.text, hidden: $0.hidden, imageCount: $0.images.count) },
                    images: images.map { ChatImage(id: $0.id, url: $0.path, width: $0.width, height: $0.height, spoiler: $0.spoiler) }
                ))
            }
        }
        return result
    }

    func retry(friendId: String, messageId: String) async throws -> ChatSendResult {
        recordState.withLock { $0.retried.append(messageId) }
        let result = script.retryResult
        if result == .sent {
            let seq = nextSeq.withLock { seq in defer { seq += 1 }; return seq }
            update { thread in
                guard let index = thread.messages.firstIndex(where: { $0.id == messageId }) else { return }
                thread.messages[index].status = .sent
                thread.messages[index].seq = seq
            }
        }
        return result
    }

    func dismiss(friendId: String, messageId: String) async throws -> Bool {
        recordState.withLock { $0.dismissed.append(messageId) }
        update { $0.messages.removeAll { $0.id == messageId } }
        return true
    }

    func prepareImages(uris: [String], held: [ChatDraftImage]) async throws -> ChatImagePick {
        recordState.withLock { $0.prepared.append(uris) }
        return script.prepare(uris, held)
    }

    func discardImages(images: [ChatDraftImage]) {
        recordState.withLock { $0.discarded.append(contentsOf: images) }
    }

    func report(friendId: String, seq: Int, reason: ChatReportReason, details: String) async throws -> ChatReportResult {
        recordState.withLock { $0.reports.append((seq, reason, details)) }
        let delay = script.reportDelay
        if delay > .zero { try await Task.sleep(for: delay) }
        return script.reportResult
    }

    func react(friendId: String, seq: Int, emoji: String?) async throws -> ChatReactResult {
        recordState.withLock { $0.reactions.append((seq, emoji)) }
        let result = script.reactResult
        if result == .saved {
            update { thread in
                guard let index = thread.messages.firstIndex(where: { $0.seq == seq }) else { return }
                thread.messages[index].reactions.removeAll { $0.fromMe }
                if let emoji { thread.messages[index].reactions.append(ChatReaction(emoji: emoji, fromMe: true)) }
            }
        }
        return result
    }

    func markRead(friendId: String) {
        recordState.withLock { $0.markReadCount += 1 }
        update { $0.lastReadSeq = $0.latestSeq }
    }

    func markRead(friendId: String, seq: Int) async throws -> Bool {
        recordState.withLock { $0.markReadCount += 1 }
        update { $0.lastReadSeq = max($0.lastReadSeq, seq) }
        return true
    }

    func notifyTyping(friendId: String) { recordState.withLock { $0.typingNotified += 1 } }
    func setVisibleConversation(friendId: String?) { recordState.withLock { $0.visible.append(friendId) } }
    func setForeground(foreground: Bool) {}

    var trustedLinkHosts: AsyncStream<Set<String>> { trusted.stream() }
    var currentTrustedLinkHosts: Set<String> { trusted.value }
    func trustLinkHost(host: String) { trusted.update { _ = $0.insert(host) } }
}

/// The official chat with a thread you set, and `open` leaving it as `openLoad`.
final class ScriptedOfficialChatRepository: OfficialChatRepository {
    private let state: ValueBroadcast<ChatThread>
    private let openLoad: ChatThread.Load
    private let reads = Mutex(0)
    private let opens = Mutex(0)

    init(thread: ChatThread, openLoad: ChatThread.Load = .loaded) {
        state = ValueBroadcast(thread)
        self.openLoad = openLoad
    }

    var markReadCount: Int { reads.withLock { $0 } }
    var openCount: Int { opens.withLock { $0 } }

    var thread: AsyncStream<ChatThread> { state.stream() }
    var currentThread: ChatThread { state.value }
    var unreadCount: AsyncStream<Int> { AsyncStream { $0.yield(0) } }
    var currentUnreadCount: Int { 0 }
    func open() async throws {
        opens.withLock { $0 += 1 }
        let load = openLoad
        state.update { $0.load = load }
    }
    func loadOlder() async throws {}
    func markRead() {
        reads.withLock { $0 += 1 }
        state.update { $0.lastReadSeq = $0.latestSeq }
    }
    func setForeground(foreground: Bool) {}
}

private func currentMillis() -> Int64 {
    Int64((Date().timeIntervalSince1970 * 1_000).rounded(.down))
}

// MARK: - Scenarios

enum ChatScenario {
    /// The scenario `-HydraChatScenario` names, if any.
    static var requested: String? { UserDefaults.standard.string(forKey: "HydraChatScenario") }

    /// A chat and friends repository for the conversation scenario `name`, or nil to keep the app's.
    static func conversation(_ name: String, friendId: String) -> (chat: any ChatRepository, friends: any FriendsRepository)? {
        let ana = FakeData.friends.first { $0.user.id == friendId } ?? Friend(user: FakeData.ana, presence: .online, currentGame: nil)
        let friends = FakeFriendsRepository(friends: [ana])
        let base = ChatThread(friendId: friendId, load: .loaded)
        switch name {
        case "long":
            var thread = base
            thread.messages = longHistory()
            thread.hasMoreBefore = true
            thread.lastReadSeq = (thread.messages.last { !$0.fromMe }?.seq ?? 2) - 2
            var script = ScriptedChatRepository.Script()
            script.olderPages = [olderPage(before: thread.messages.first?.seq ?? 1)]
            return (ScriptedChatRepository(friendId: friendId, thread: thread, trustedHosts: ["store.steampowered.com"], script: script), friends)
        case "images":
            var thread = base
            thread.messages = imageMessages()
            return (ScriptedChatRepository(friendId: friendId, thread: thread), friends)
        case "empty":
            return (ScriptedChatRepository(friendId: friendId, thread: base), friends)
        case "loading":
            var script = ScriptedChatRepository.Script()
            script.openLoad = .loading
            return (ScriptedChatRepository(friendId: friendId, thread: ChatThread(friendId: friendId, load: .loading), script: script), friends)
        case "error":
            var script = ScriptedChatRepository.Script()
            script.openLoad = .error
            return (ScriptedChatRepository(friendId: friendId, thread: ChatThread(friendId: friendId, load: .error), script: script), friends)
        case "notFriends":
            var thread = base
            thread.messages = shortHistory()
            thread.canSend = false
            thread.lastReadSeq = thread.latestSeq
            return (ScriptedChatRepository(friendId: friendId, thread: thread), FakeFriendsRepository(friends: []))
        case "offline":
            var thread = base
            thread.messages = shortHistory()
            thread.lastReadSeq = thread.latestSeq
            return (ScriptedChatRepository(friendId: friendId, thread: thread), FakeFriendsRepository(friends: [Friend(user: ana.user, presence: .offline, currentGame: nil)]))
        case "typing":
            var thread = base
            thread.messages = shortHistory()
            thread.lastReadSeq = thread.latestSeq
            return (ScriptedChatRepository(friendId: friendId, thread: thread, typing: true), friends)
        case "failed":
            var thread = base
            thread.messages = shortHistory() + [
                ChatMessage(id: "f-1", seq: nil, fromMe: true, text: "This one didn't make it", createdAt: minutesAgo(1), status: .failed),
            ]
            thread.lastReadSeq = thread.latestSeq
            var script = ScriptedChatRepository.Script()
            script.sendResult = .rateLimited(untilMillis: currentMillis() + 8_000)
            script.reactResult = .failed
            return (ScriptedChatRepository(friendId: friendId, thread: thread, script: script), friends)
        case "noImages":
            var thread = base
            thread.messages = shortHistory()
            thread.lastReadSeq = thread.latestSeq
            return (ScriptedChatRepository(friendId: friendId, thread: thread, imagesEnabled: false), friends)
        default:
            return nil
        }
    }

    static func official(_ name: String) -> (any OfficialChatRepository)? {
        let id = OfficialChatRepositoryConstants.senderId
        switch name {
        case "officialLong":
            let messages = officialHistory()
            return ScriptedOfficialChatRepository(thread: ChatThread(
                friendId: id, messages: messages, load: .loaded, canSend: false, lastReadSeq: (messages.last?.seq ?? 1) - 1
            ))
        case "officialEmpty":
            return ScriptedOfficialChatRepository(thread: ChatThread(friendId: id, load: .loaded, canSend: false))
        case "officialLoading":
            return ScriptedOfficialChatRepository(thread: ChatThread(friendId: id, load: .loading, canSend: false), openLoad: .loading)
        case "officialError":
            return ScriptedOfficialChatRepository(thread: ChatThread(friendId: id, load: .error, canSend: false), openLoad: .error)
        default:
            return nil
        }
    }

    // MARK: Data

    private static func minutesAgo(_ minutes: Int) -> Int64 { currentMillis() - Int64(minutes) * 60_000 }

    private static func message(
        _ seq: Int, _ fromMe: Bool, _ text: String, _ minutes: Int,
        reply: ChatMessage? = nil, reactions: [ChatReaction] = [], hidden: Bool = false
    ) -> ChatMessage {
        ChatMessage(
            id: "s-\(seq)", seq: seq, fromMe: fromMe, text: text, createdAt: minutesAgo(minutes),
            replyToSeq: reply?.seq,
            reply: reply.map { ChatReply(fromMe: $0.fromMe, text: $0.text, hidden: $0.hidden, imageCount: $0.images.count) },
            reactions: reactions, hidden: hidden
        )
    }

    static func shortHistory() -> [ChatMessage] {
        [
            message(1, false, "Up for Hades tonight?", 95),
            message(2, true, "Sure, give me ten minutes.", 92),
            message(3, false, "Perfect.", 90),
        ]
    }

    static func longHistory() -> [ChatMessage] {
        let day = 60 * 24
        var list: [ChatMessage] = []
        var seq = 20
        func add(_ fromMe: Bool, _ text: String, _ minutes: Int, reply: Int? = nil, reactions: [ChatReaction] = [], hidden: Bool = false) {
            let target = reply.flatMap { index in list.indices.contains(index) ? list[index] : nil }
            list.append(message(seq, fromMe, text, minutes, reply: target, reactions: reactions, hidden: hidden))
            seq += 1
        }
        add(false, "Did you see the patch notes?", 2 * day + 300)
        add(false, "They finally fixed the co-op desync", 2 * day + 299)
        add(true, "No way. Link?", 2 * day + 290)
        add(false, "https://store.steampowered.com/news/app/1145350", 2 * day + 289)
        add(true, "Huge", 2 * day + 288, reactions: [ChatReaction(emoji: "🔥", fromMe: false)])
        add(false, "Want to try a run tonight?", day + 200)
        add(true, "Can't tonight, tomorrow?", day + 190)
        add(false, "Deal", day + 189, reactions: [ChatReaction(emoji: "👍", fromMe: true), ChatReaction(emoji: "👍", fromMe: false)])
        add(false, "This was removed", day + 100, hidden: true)
        add(true, "🎮🎮", day + 60)
        add(false, "Here's the build guide I mentioned: https://eldenring.wiki.fextralife.com/Builds, the strength one is great", 240)
        add(true, "Saving that", 238, reply: 10)
        add(true, "Also which boss are you stuck on?", 237)
        add(false, "The second one. Every time.", 120, reply: 12, reactions: [ChatReaction(emoji: "😂", fromMe: true)])
        add(false, "I'll try the shield build", 119)
        add(false, "🔥", 118)
        add(true, "Good luck. Tell me how it goes, I want to hear about every single phase of that fight because it's honestly the hardest one in the game.", 30)
        add(false, "Ok I beat it", 6)
        add(false, "First try with the shield", 5)
        add(false, "🙏", 4)
        return list
    }

    private static func olderPage(before seq: Int) -> [ChatMessage] {
        let start = max(seq - 12, 1)
        return (start..<seq).map { index in
            message(index, index.isMultiple(of: 2), index.isMultiple(of: 3) ? "Older message \(index), a bit longer to wrap onto a second line" : "Older message \(index)", 3 * 60 * 24 + (seq - index) * 7)
        }
    }

    static func imageMessages() -> [ChatMessage] {
        let files = sampleImages()
        func images(_ prefix: String, _ count: Int, spoiler: Int? = nil) -> [ChatImage] {
            (0..<count).map { index in
                let file = files[index % files.count]
                return ChatImage(id: "\(prefix)-\(index)", url: file.url, width: file.width, height: file.height, spoiler: index == spoiler)
            }
        }
        return [
            ChatMessage(id: "i-1", seq: 1, fromMe: false, text: "", createdAt: minutesAgo(300), images: images("a", 1)),
            ChatMessage(id: "i-2", seq: 2, fromMe: false, text: "Look at these", createdAt: minutesAgo(299), images: images("b", 2)),
            ChatMessage(id: "i-3", seq: 3, fromMe: true, text: "", createdAt: minutesAgo(250), images: images("c", 3, spoiler: 1)),
            ChatMessage(id: "i-4", seq: 4, fromMe: false, text: "Spoiler for the ending", createdAt: minutesAgo(200), images: images("d", 4, spoiler: 0)),
            ChatMessage(id: "i-5", seq: 5, fromMe: false, text: "", createdAt: minutesAgo(150), hidden: true, images: images("e", 1)),
            ChatMessage(id: "i-6", seq: nil, fromMe: true, text: "Sending this", createdAt: minutesAgo(3), status: .pending, images: images("f", 1), uploadProgress: 0.42),
            ChatMessage(id: "i-7", seq: nil, fromMe: true, text: "", createdAt: minutesAgo(2), status: .checking, images: images("g", 2)),
            ChatMessage(id: "i-8", seq: nil, fromMe: true, text: "", createdAt: minutesAgo(2), status: .blocked, images: images("h", 1)),
            ChatMessage(id: "i-9", seq: nil, fromMe: true, text: "", createdAt: minutesAgo(1), status: .failed, images: images("j", 1)),
            ChatMessage(id: "i-10", seq: nil, fromMe: true, text: "", createdAt: minutesAgo(1), status: .failed, images: images("k", 2), failure: .dailyImageLimit),
        ]
    }

    static func officialHistory() -> [ChatMessage] {
        let files = sampleImages()
        return [
            ChatMessage(id: "o-1", seq: 1, fromMe: false, text: "Welcome to Hydra! News and updates from the team will show up here.", createdAt: minutesAgo(60 * 24 * 6)),
            ChatMessage(id: "o-2", seq: 2, fromMe: false, text: "Leaderboards are live. See where you rank: https://hydralauncher.gg/leaderboards", createdAt: minutesAgo(60 * 24 * 2)),
            ChatMessage(
                id: "o-3", seq: 3, fromMe: false, text: "Cloud saves now sync achievements too.", createdAt: minutesAgo(60 * 3),
                images: [ChatImage(id: "o-3-0", url: files[0].url, width: files[0].width, height: files[0].height, spoiler: false)]
            ),
            ChatMessage(id: "o-4", seq: 4, fromMe: false, text: "Scheduled maintenance tonight at 02:00 UTC.", createdAt: minutesAgo(20)),
        ]
    }

    /// Sample images as file URLs, for the composer.
    static func sampleImageURLs() -> [String] {
        sampleImages().prefix(2).map(\.url)
    }

    private struct SampleImage {
        let url: String
        let width: Int
        let height: Int
    }

    /// Plain colour cards written to Caches once, so image states show without the network.
    private static func sampleImages() -> [SampleImage] {
        let sizes: [(Int, Int, UInt32)] = [(1600, 900, 0x3E62C0), (900, 1200, 0x16B195), (1200, 1200, 0x8A4B2A), (1600, 1000, 0x5A2F4A)]
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "chat-scenario")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return sizes.enumerated().map { index, size in
            let file = folder.appending(path: "sample-\(index).png")
            if !FileManager.default.fileExists(atPath: file.path) {
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                let image = UIGraphicsImageRenderer(size: CGSize(width: size.0 / 4, height: size.1 / 4), format: format).image { context in
                    let hex = size.2
                    UIColor(
                        red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1
                    ).setFill()
                    context.fill(CGRect(x: 0, y: 0, width: size.0 / 4, height: size.1 / 4))
                }
                try? image.pngData()?.write(to: file)
            }
            return SampleImage(url: file.absoluteString, width: size.0, height: size.1)
        }
    }
}
#endif
