import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

// The message list both chats share. Android draws it as a reversed LazyColumn; here it's a
// bottom-anchored ScrollView, so it opens at the newest message, stays there as messages arrive,
// keeps its place when older ones load above, and rides the keyboard.

/// Where the list sits: at its newest messages (Kotlin's `atBottom`, under 200 pt away), about a
/// row away (Kotlin's `firstVisibleItemIndex <= 1`), or further up; and whether the oldest rows
/// are close enough to load the page before them.
struct ListEdges: Equatable, Sendable {
    enum End: Sendable { case atBottom, near, far }

    var end: End = .atBottom
    var nearTop = false

    var atBottom: Bool { end == .atBottom }

    init(end: End = .atBottom, nearTop: Bool = false) {
        self.end = end
        self.nearTop = nearTop
    }

    init(_ geometry: ScrollGeometry) {
        // `containerSize` is the area between the bars; `contentInsets.top` also holds the space
        // the bottom anchor leaves above content shorter than that.
        let fromTop = geometry.contentOffset.y + geometry.contentInsets.top
        let fromBottom = geometry.contentSize.height - geometry.containerSize.height - fromTop
        end = fromBottom < 200 ? .atBottom : fromBottom < 400 ? .near : .far
        // About six rows, Kotlin's `rowCount - 6`.
        nearTop = fromTop < 600
    }
}

struct ChatList<Row: View>: View {
    let rows: [ChatRow]
    let loadingOlder: Bool
    let canLoadOlder: Bool
    @Binding var position: ScrollPosition
    @Binding var edges: ListEdges
    let onLoadOlder: @MainActor () -> Void
    @ViewBuilder let row: (ChatRow) -> Row

    @State private var settled = false
    @State private var phase = ScrollPhase.idle
    @State private var kept = KeptViewport()
    @State private var olderAskedFrom: ChatRow.ID?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if loadingOlder {
                    ProgressView()
                        .controlSize(.small)
                        .tint(HydraColors.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(16)
                }
                ForEach(rows) { item in
                    row(item)
                        .padding(.bottom, item.id == rows.last?.id ? 12 : 0)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)
        }
        .defaultScrollAnchor(.bottom)
        .scrollPosition($position)
        .scrollDismissesKeyboard(.interactively)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onScrollGeometryChange(for: Viewport.self, of: Viewport.init) { old, new in
            if settled && phase != .interacting && new.height != old.height && !new.fitsContent {
                keepBottomEdge(in: new)
            } else {
                kept.viewport = new
                if awayFromNewest { scrollToNewestAfterLayout() }
                if edges != new.edges { edges = new.edges }
            }
        }
        .onScrollPhaseChange { _, new in
            phase = new
            if [ScrollPhase.tracking, .interacting, .decelerating].contains(new) { settled = true }
            if [ScrollPhase.interacting, .animating].contains(new) {
                olderAskedFrom = nil
                if shouldLoadOlder { loadOlder() }
            }
        }
        .task {
            // The first layouts pass through the top before the bottom anchor settles.
            try? await Task.sleep(for: .milliseconds(500))
            settled = true
        }
        .onChange(of: shouldLoadOlder, initial: true) { _, load in
            if load && olderAskedFrom != rows.first?.id { loadOlder() }
        }
    }

    private var shouldLoadOlder: Bool { settled && edges.nearTop && canLoadOlder }

    private var awayFromNewest: Bool { !settled && (kept.viewport?.belowBottomEdge ?? 0) >= 1 }

    private func loadOlder() {
        olderAskedFrom = rows.first?.id
        onLoadOlder()
    }

    private func scrollToNewestAfterLayout() {
        guard !kept.scrollScheduled else { return }
        kept.scrollScheduled = true
        Task {
            kept.scrollScheduled = false
            if awayFromNewest { scrollToNewest() }
        }
    }

    private func scrollToNewest() {
        if let newest = rows.last { position.scrollTo(id: newest.id, anchor: .bottom) }
    }

    private func keepBottomEdge(in new: Viewport) {
        guard let old = kept.viewport, old.belowBottomEdge >= 1 else { return scrollToNewest() }
        position.scrollTo(y: old.bottomEdge - new.height)
    }
}

private final class KeptViewport {
    var viewport: Viewport?
    var scrollScheduled = false
}

private struct Viewport: Equatable {
    let edges: ListEdges
    let height: CGFloat
    let bottomEdge: CGFloat
    let belowBottomEdge: CGFloat
    let fitsContent: Bool

    init(_ geometry: ScrollGeometry) {
        edges = ListEdges(geometry)
        height = geometry.containerSize.height
        bottomEdge = geometry.contentOffset.y + geometry.contentInsets.top + height
        belowBottomEdge = geometry.contentSize.height - bottomEdge
        fitsContent = geometry.contentSize.height <= height
    }
}

/// "TODAY", "YESTERDAY", "MAR 4", "MAR 4, 2024" between days.
struct DayDivider: View {
    let day: ChatDay

    var body: some View {
        ChatDivider(label: dayLabel(day).uppercased(), text: ChatColors.metaText, line: HydraColors.border, tracking: 0.5)
    }
}

/// Before the first message that came in unread.
struct NewMessagesDivider: View {
    var body: some View {
        ChatDivider(label: String(localized: "New messages", bundle: #bundle), text: HydraColors.muted, line: HydraColors.muted.opacity(0.4), tracking: 0)
    }
}

private struct ChatDivider: View {
    let label: String
    let text: Color
    let line: Color
    let tracking: CGFloat

    var body: some View {
        HStack(spacing: 12) {
            line.frame(height: 1)
            Text(label)
                .font(.caption.weight(.bold))
                .tracking(tracking)
                .foregroundStyle(text)
                .layoutPriority(1)
            line.frame(height: 1)
        }
        .padding(.horizontal, 4)
        .padding(.top, 16)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Kotlin's `DateTimeFormatter.ofPattern("MMM d")`: the pattern as written, the month's name in the
/// device's locale.
func dayLabel(
    _ day: ChatDay,
    today: ChatDay = ChatDay(epochMillis: currentEpochMillis(), timeZone: .current),
    timeZone: TimeZone = .current,
    locale: Locale = DeviceLocale.current
) -> String {
    if day == today { return String(localized: "Today", bundle: #bundle) }
    if day == today.previous(in: timeZone) { return String(localized: "Yesterday", bundle: #bundle) }
    let formatter = DateFormatter()
    formatter.locale = locale
    formatter.timeZone = timeZone
    formatter.dateFormat = day.year == today.year ? "MMM d" : "MMM d, yyyy"
    return formatter.string(from: day.date(in: timeZone))
}

/// Back to the newest message, with how many came in while you were scrolled up.
struct JumpToLatest: View {
    let unseen: Int
    let action: @MainActor () -> Void

    var body: some View {
        Button(action: action) {
            HydraIconImage(.chevronDown)
                .font(.title3.weight(.medium))
                .foregroundStyle(HydraColors.muted)
                .frame(width: 48, height: 48)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .overlay(alignment: .topTrailing) {
            if unseen > 0 {
                Text(verbatim: unseen > 99 ? "99+" : "\(unseen)")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(HydraColors.background)
                    .padding(.horizontal, 5)
                    .frame(minWidth: 18, minHeight: 18)
                    .background(HydraColors.muted, in: Capsule())
                    .offset(x: 4, y: -4)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityLabel(unseen > 0 ? String(localized: "Jump to \(unseen) new messages", bundle: #bundle) : String(localized: "Jump to latest messages", bundle: #bundle))
    }
}

/// The thread couldn't load and there's nothing to show.
struct LoadFailed: View {
    let onRetry: @MainActor () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Text("Couldn't load messages.", bundle: #bundle)
                .font(HydraFont.body)
                .foregroundStyle(HydraColors.secondary)
            Button(String(localized: "Retry", bundle: #bundle)) { onRetry() }
                .hydraButton(.outline, size: .regular)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A delivered image, as the full-screen viewer shows it.
func viewerImage(_ image: ChatImage, sender: String, createdAt: Int64) -> FullscreenImage? {
    guard let source = chatImageSource(image.url) else { return nil }
    return FullscreenImage(url: source, cacheKey: nil, accessibilityLabel: "\(sender) · \(formatTime(createdAt))")
}

/// The thread's first message after `lastReadSeq` (from your friend, for a conversation): where
/// "New messages" goes when the thread first loads.
func firstUnreadSeq(_ thread: ChatThread, friendOnly: Bool) -> Int? {
    thread.messages.first { (!friendOnly || !$0.fromMe) && ($0.seq ?? 0) > thread.lastReadSeq }?.seq
}

/// The largest bubble: 78% of the list's width inside its 12 pt margins.
func maxBubbleWidth(listWidth: CGFloat) -> CGFloat {
    (listWidth - 24) * 0.78
}
