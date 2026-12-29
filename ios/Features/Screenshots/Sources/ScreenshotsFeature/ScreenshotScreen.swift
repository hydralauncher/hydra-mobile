import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
///
/// Debug `-HydraOpen` states, with `-HydraRoute screenshot` (your `s-1`): `screenshot.settings`,
/// `screenshot.report` (needs someone else's screenshot: open one with `screenshots.open`),
/// `screenshot.delete`, `screenshot.save` (Save to device, as if picked from the menu), and on the fake's comments: `screenshot.comments`, `screenshot.typing`
/// (a draft near the limit), `screenshot.editComment`, `screenshot.reportComment`,
/// `screenshot.browse` (neighbours to swipe or arrow to).
///
/// One screenshot with its details and comments. With `browse` keys you can swipe (or tap the
/// arrows) to the screenshot before or after it, as Android's replace-and-slide navigation does.
public struct ScreenshotScreen: View {
    private let browse: [String]
    private let repository: any ScreenshotsRepository
    @State private var current: ScreenshotRef
    @State private var forward = true

    public init(ownerId: String, screenshotId: String, browse: [String], dependencies: HydraDependencies) {
        var browse = browse
        #if DEBUG
        if browse.isEmpty && ScreenshotsDebug.state == "screenshot.browse" {
            browse = ["s-1", "s-4", "s-5"].map { ScreenshotBrowse.key(ownerId: FakeData.me.id, screenshotId: $0) }
        }
        #endif
        self.init(ownerId: ownerId, screenshotId: screenshotId, browse: browse, repository: dependencies.screenshots)
    }

    init(ownerId: String, screenshotId: String, browse: [String], repository: any ScreenshotsRepository) {
        let key = ScreenshotBrowse.key(ownerId: ownerId, screenshotId: screenshotId)
        self.browse = ScreenshotBrowse.around(browse, key)
        self.repository = repository
        _current = State(initialValue: ScreenshotRef(ownerId: ownerId, screenshotId: screenshotId))
    }

    public var body: some View {
        ZStack {
            ScreenshotDetailPage(ref: current, browse: browse, repository: repository, onBrowse: show)
                .id(ScreenshotBrowse.key(current))
                .transition(.push(from: forward ? .trailing : .leading))
        }
    }

    private func show(_ next: ScreenshotRef) {
        let from = browse.firstIndex(of: ScreenshotBrowse.key(current)) ?? 0
        let to = browse.firstIndex(of: ScreenshotBrowse.key(next)) ?? 0
        forward = to > from
        Task {
            // The leaving page reads the direction as it was last drawn, so let it draw first.
            await Task.yield()
            withAnimation(.timingCurve(0.2, 0, 0, 1, duration: 0.4)) { current = next }
        }
    }
}

struct ScreenshotDetailPage: View {
    @State private var model: ScreenshotViewModel
    let onBrowse: (ScreenshotRef) -> Void

    init(ref: ScreenshotRef, browse: [String], repository: any ScreenshotsRepository, onBrowse: @escaping (ScreenshotRef) -> Void) {
        _model = State(initialValue: ScreenshotViewModel(ownerId: ref.ownerId, screenshotId: ref.screenshotId, browse: browse, repository: repository))
        self.onBrowse = onBrowse
    }

    var body: some View {
        ScreenshotContent(model: model, onBrowse: onBrowse)
            .task { await model.start() }
    }
}

private enum ScreenshotSheet: Identifiable {
    case settings
    case report
    case reportComment(ScreenshotComment)

    var id: String {
        switch self {
        case .settings: "settings"
        case .report: "report"
        case let .reportComment(comment): "report-\(comment.id)"
        }
    }
}

extension ScreenshotEvent {
    var toastStyle: Toast.Style {
        switch tone {
        case .success: .success
        case .notice: .info
        case .failure: .failure
        }
    }
}

struct ScreenshotContent: View {
    let model: ScreenshotViewModel
    let onBrowse: (ScreenshotRef) -> Void

    @Environment(\.account) private var account
    @Environment(\.toast) private var toast
    @Environment(\.navigate) private var navigate
    @Environment(\.signInSnackbar) private var promptSignIn
    @Environment(\.dismiss) private var dismiss
    @State private var sheet: ScreenshotSheet?
    @State private var confirmDelete = false
    @State private var commentToDelete: ScreenshotComment?
    @State private var exporting = false

    private var previous: ScreenshotRef? { model.neighbor(-1) }
    private var next: ScreenshotRef? { model.neighbor(1) }

    var body: some View {
        Group {
            switch model.load {
            case .loading:
                ScreenshotSkeleton(previous: previous.map { r in { onBrowse(r) } }, next: next.map { r in { onBrowse(r) } })
            case .unavailable:
                EmptyState(icon: .lock, title: String(localized: "This screenshot is no longer available", bundle: #bundle), message: String(localized: "It may have been deleted, or its owner made it private.", bundle: #bundle))
            case .adultContentHidden:
                AdultContentHiddenState()
            case .withheld:
                EmptyState(icon: .eyeOff, title: String(localized: "This screenshot isn't available on mobile", bundle: #bundle), message: String(localized: "It's marked as sensitive. You can see it in Hydra on your PC.", bundle: #bundle))
            case .error:
                EmptyState(icon: .wifiOff, title: String(localized: "Could not load the screenshot", bundle: #bundle), message: String(localized: "Check your connection and try again.", bundle: #bundle)) {
                    Button { model.refresh() } label: { Label(String(localized: "Try again", bundle: #bundle), hydraIcon: .sync) }.hydraButton(.outline, size: .regular)
                }
            case let .ready(screenshot):
                ScreenshotBody(
                    screenshot: screenshot, model: model, previous: previous, next: next, onBrowse: onBrowse,
                    onReportComment: { sheet = .reportComment($0) }, onDeleteComment: { commentToDelete = $0 }
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HydraColors.background)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.hidden, for: .tabBar)
        .toolbar {
            if let screenshot = model.current, hasMenu(screenshot) {
                ToolbarItem(placement: .primaryAction) { menu(screenshot) }
            }
        }
        .task {
            for await event in model.events.stream() {
                toast(Toast(event.message, style: event.toastStyle))
                if event == .deleted { dismiss() }
            }
        }
        #if DEBUG
        .task(id: model.current?.id) {
            guard model.current != nil else { return }
            switch ScreenshotsDebug.state {
            case "screenshot.settings": sheet = .settings
            case "screenshot.report": sheet = .report
            case "screenshot.delete": confirmDelete = true
            // The menu's Save to device, end to end: the Photos prompt, the download, the toast.
            case "screenshot.save": if let url = model.current?.imageUrl { save(url) }
            case "screenshot.typing":
                model.updateDraft("Ultra with the next-gen patch. " + String(repeating: "Velen at dusk is something else. ", count: 14))
            case "screenshot.editComment", "screenshot.reportComment":
                for _ in 0..<100 where !model.feed.loaded { try? await Task.sleep(for: .milliseconds(50)) }
                if ScreenshotsDebug.state == "screenshot.editComment" {
                    if let own = model.feed.comments.first(where: \.isOwn) { model.startEditing(own) }
                } else if let other = model.feed.comments.first(where: { !$0.isOwn }) {
                    sheet = .reportComment(other)
                }
            default: break
            }
        }
        #endif
        .hydraSheet(item: $sheet) { sheet in
            switch sheet {
            case .settings:
                if let screenshot = model.current {
                    ScreenshotSettingsSheet(screenshot: screenshot, commentsFeature: model.features.comments, onDismiss: { self.sheet = nil }) { edit in
                        self.sheet = nil
                        model.save(edit)
                    }
                }
            case .report:
                ScreenshotReportSheet(forComment: false) { reason, description in
                    self.sheet = nil
                    model.report(reason: reason, description: description)
                }
            case let .reportComment(comment):
                ScreenshotReportSheet(forComment: true) { reason, description in
                    self.sheet = nil
                    model.reportComment(comment, reason: reason, description: description)
                }
            }
        }
        .confirmationDialog(String(localized: "Delete screenshot?", bundle: #bundle), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(String(localized: "Delete screenshot", bundle: #bundle), role: .destructive) { model.delete() }
            Button(String(localized: "Cancel", bundle: #bundle), role: .cancel) {}
        } message: {
            Text("This screenshot, its likes and its comments will be removed. This can't be undone.", bundle: #bundle)
        }
        .confirmationDialog(
            String(localized: "Delete comment?", bundle: #bundle),
            isPresented: Binding(get: { commentToDelete != nil }, set: { if !$0 { commentToDelete = nil } }),
            titleVisibility: .visible,
            presenting: commentToDelete
        ) { comment in
            Button(String(localized: "Delete comment", bundle: #bundle), role: .destructive) { model.deleteComment(comment) }
            Button(String(localized: "Cancel", bundle: #bundle), role: .cancel) {}
        } message: { _ in
            Text("This comment will be removed for everyone.", bundle: #bundle)
        }
    }

    private var title: String {
        switch model.load {
        case let .ready(screenshot): screenshotGameTitle(screenshot)
        case .loading: ""
        default: String(localized: "Screenshots", bundle: #bundle)
        }
    }

    // MARK: Menu

    private func hasMenu(_ screenshot: Screenshot) -> Bool {
        screenshot.isMine || exportable(screenshot) || reportable(screenshot)
    }

    private func exportable(_ screenshot: Screenshot) -> Bool {
        screenshot.imageUrl != nil && (screenshot.isMine || screenshot.isApproved)
    }

    private func reportable(_ screenshot: Screenshot) -> Bool {
        !screenshot.isMine && account.signedIn && screenshot.isApproved
    }

    private func menu(_ screenshot: Screenshot) -> some View {
        Menu {
            if exportable(screenshot), let url = screenshot.imageUrl {
                ShareLink(item: ScreenshotImage(url: url, id: screenshot.id), preview: SharePreview(screenshotGameTitle(screenshot))) {
                    Label(String(localized: "Share", bundle: #bundle), hydraIcon: .share)
                }
                if ScreenshotExport.canSaveToPhotos {
                    Button { save(url) } label: { Label(String(localized: "Save to device", bundle: #bundle), hydraIcon: .download) }
                }
            }
            if screenshot.isMine {
                Button { sheet = .settings } label: { Label(String(localized: "Screenshot settings", bundle: #bundle), hydraIcon: .settings) }
                Button(role: .destructive) { confirmDelete = true } label: { Label(String(localized: "Delete screenshot", bundle: #bundle), hydraIcon: .trash) }
            } else if reportable(screenshot) {
                Button { sheet = .report } label: { Label(String(localized: "Report screenshot", bundle: #bundle), hydraIcon: .flag) }
            }
        } label: {
            Label(String(localized: "More options", bundle: #bundle), hydraIcon: .moreVertical).labelStyle(.iconOnly)
        }
    }

    private func save(_ url: String) {
        guard !exporting else { return }
        exporting = true
        Task {
            defer { exporting = false }
            do {
                try await ScreenshotExport.saveToPhotos(url: url)
                toast(Toast(String(localized: "Saved to Photos", bundle: #bundle), style: .success))
            } catch is CancellationError {
            } catch ScreenshotExport.Failure.notAllowed {
                // iOS only: Android's MediaStore needs no permission, so it has no copy for this.
                toast(Toast(String(localized: "Allow Hydra to add photos in Settings to save screenshots.", bundle: #bundle), style: .failure))
            } catch {
                toast(Toast(String(localized: "Couldn't get the image. Try again.", bundle: #bundle), style: .failure))
            }
        }
    }
}

// MARK: - Body

private struct ScreenshotBody: View {
    let screenshot: Screenshot
    let model: ScreenshotViewModel
    let previous: ScreenshotRef?
    let next: ScreenshotRef?
    let onBrowse: (ScreenshotRef) -> Void
    let onReportComment: (ScreenshotComment) -> Void
    let onDeleteComment: (ScreenshotComment) -> Void

    @Environment(\.account) private var account
    @Environment(\.navigate) private var navigate
    @Environment(\.signInSnackbar) private var promptSignIn
    @State private var spoilerShown = false
    @State private var fullscreen: FullscreenImage.ID?

    private var feed: CommentFeed { model.feed }
    private var viewerImages: [FullscreenImage] {
        screenshot.imageUrl.map {
            [FullscreenImage(url: $0, cacheKey: screenshotImageCacheKey($0), accessibilityLabel: screenshot.description)]
        } ?? []
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                BrowsableMedia(previous: previous.map { r in { onBrowse(r) } }, next: next.map { r in { onBrowse(r) } }) {
                    ScreenshotMedia(
                        screenshot: screenshot,
                        reveal: ScreenshotReveal(screenshot, spoilerShown: $spoilerShown),
                        onClick: { if let url = screenshot.imageUrl { fullscreen = FullscreenImage(url: url, cacheKey: screenshotImageCacheKey(url)).id } },
                        large: true
                    )
                }
                ScreenshotDetails(
                    screenshot: screenshot,
                    onProfile: { navigate(.profile(userId: screenshot.owner.id, displayName: screenshot.owner.displayName, avatarURL: screenshot.owner.avatarUrl.flatMap(URL.init(string:)), isCloudSubscriber: screenshot.owner.isCloudSubscriber)) },
                    onGame: { gameId in navigate(.game(gameId: gameId)) },
                    onLike: { if account.signedIn { model.toggleLike() } else { promptSignIn(String(localized: "Sign in to like screenshots", bundle: #bundle)) } }
                )
                if model.features.comments {
                    CommentsHeader(feed: feed, onSort: model.setCommentSort)
                    ForEach(feed.comments, id: \.id) { comment in
                        CommentRow(
                            comment: comment,
                            isScreenshotOwner: comment.author.id == screenshot.owner.id,
                            signedIn: account.signedIn,
                            onProfile: { navigate(.profile(userId: comment.author.id, displayName: comment.author.displayName, avatarURL: comment.author.avatarUrl.flatMap(URL.init(string:)), isCloudSubscriber: comment.author.isCloudSubscriber)) },
                            onVote: { vote in if account.signedIn { model.vote(comment, vote) } else { promptSignIn(String(localized: "Sign in to vote on comments", bundle: #bundle)) } },
                            onEdit: { model.startEditing(comment) },
                            onDelete: { onDeleteComment(comment) },
                            onReport: { onReportComment(comment) }
                        )
                        .padding(.top, comment.id == feed.comments.first?.id ? 0 : 8)
                    }
                    CommentsFooter(feed: feed, onRetry: model.retryComments, onMore: model.loadMoreComments)
                }
            }
            .padding(.bottom, 16)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollEdgeEffectStyle(.soft, for: .top)
        // A bar, not a plain inset, like the chat composer: the scroll edge effect sits under it,
        // so the edit header, the counter and the sign-in line don't print over the comments.
        .safeAreaBar(edge: .bottom, spacing: 0) {
            if model.features.comments {
                CommentBar(screenshot: screenshot, draft: model.draft, onTextChange: model.updateDraft, onCancelEdit: model.cancelEditing, onSubmit: model.submit)
                    .toastsRestAbove()
            }
        }
        .fullscreenImageViewer(images: viewerImages, selection: $fullscreen, closeLabel: String(localized: "Close", bundle: #bundle))
    }
}

private struct ScreenshotSkeleton: View {
    let previous: (() -> Void)?
    let next: (() -> Void)?
    private let block = HydraColors.surfaceLow

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BrowsableMedia(previous: previous, next: next) {
                RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous).fill(block).aspectRatio(16.0 / 9.0, contentMode: .fit)
            }
            VStack(alignment: .leading, spacing: 10) {
                bar(200, 22)
                bar(240, 20)
                bar(180, 16)
                RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous).fill(block).frame(width: 64, height: 36)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            Spacer(minLength: 0)
        }
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Loading", bundle: #bundle))
    }

    private func bar(_ width: CGFloat, _ height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous).fill(block).frame(width: width, height: height)
    }
}

/// The screenshot with previous/next arrows at its edges and a horizontal swipe to match.
private struct BrowsableMedia<Media: View>: View {
    let previous: (() -> Void)?
    let next: (() -> Void)?
    @ViewBuilder let media: Media

    var body: some View {
        media
            .overlay(alignment: .leading) { arrow(String(localized: "Previous", bundle: #bundle), icon: .chevronLeft, action: previous) }
            .overlay(alignment: .trailing) { arrow(String(localized: "Next", bundle: #bundle), icon: .chevronRight, action: next) }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .gesture(BrowseSwipe(hasPrevious: previous != nil, hasNext: next != nil) { step in
                (step < 0 ? previous : next)?()
            })
    }

    @ViewBuilder private func arrow(_ label: String, icon: HydraIcon, action: (() -> Void)?) -> some View {
        if let action {
            Button(action: action) { Label(label, hydraIcon: icon).labelStyle(.iconOnly) }
                .hydraIconButton(size: .regular)
                .padding(8)
        }
    }
}

// MARK: - Details

private struct ScreenshotDetails: View {
    let screenshot: Screenshot
    let onProfile: () -> Void
    let onGame: (String) -> Void
    let onLike: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let description = screenshot.description {
                Text(description).font(HydraFont.titleMedium.weight(.semibold)).foregroundStyle(HydraColors.muted)
            }
            if screenshot.isMine && screenshot.descriptionHiddenFromOthers {
                Text("Only you can see this description", bundle: #bundle).font(HydraFont.labelMedium).foregroundStyle(HydraColors.warning)
            }
            HStack(spacing: 8) {
                Button(action: onProfile) {
                    HStack(spacing: 8) {
                        UserAvatar(user: screenshot.owner, size: 20)
                        Text(screenshot.owner.displayName).font(HydraFont.body.weight(.medium)).foregroundStyle(HydraColors.muted).lineLimit(1)
                    }
                    .padding(.vertical, 12)
                    .contentShape(.rect)
                    .padding(.vertical, -12)
                }
                .buttonStyle(.plain)
                Text("·").foregroundStyle(HydraColors.secondary)
                gameLabel
            }
            HStack(spacing: 8) {
                Text("Taken on \(Date(timeIntervalSince1970: Double(screenshot.capturedAt) / 1000).formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: DeviceLocale.current)))", bundle: #bundle)
                    .font(HydraFont.labelMedium.weight(.regular))
                    .foregroundStyle(HydraColors.secondary)
                if screenshot.isMine, let visibility = screenshot.visibility { VisibilityTag(visibility: visibility) }
            }
            PillButton(
                icon: screenshot.likedByMe ? .heartFilled : .heart,
                text: screenshot.likes.formatted(),
                selected: screenshot.likedByMe,
                accessibilityLabel: screenshot.likedByMe ? String(localized: "Unlike", bundle: #bundle) : String(localized: "Like", bundle: #bundle),
                action: onLike
            )
            .disabled(!screenshot.isApproved)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    @ViewBuilder private var gameLabel: some View {
        let label = HStack(spacing: 8) {
            // Kotlin draws the icon on SurfaceLow, so a missing or loading one is still a tile.
            RemoteImage(screenshot.game.iconUrl)
                .frame(width: 18, height: 18)
                .background(HydraColors.surfaceLow)
                .clipShape(.rect(cornerRadius: HydraRadius.extraSmall))
            Text(screenshotGameTitle(screenshot)).font(HydraFont.body).foregroundStyle(HydraColors.body).lineLimit(1)
        }
        if let gameId = screenshot.game.gameId {
            Button { onGame(gameId) } label: { label.padding(.vertical, 12).contentShape(.rect).padding(.vertical, -12) }.buttonStyle(.plain)
        } else {
            label
        }
    }
}

private struct VisibilityTag: View {
    let visibility: ProfileVisibility

    var body: some View {
        let (icon, label): (HydraIcon, String) = switch visibility {
        case .private: (.lock, String(localized: "Only me", bundle: #bundle))
        case .friendsOnly: (.friends, String(localized: "Friends only", bundle: #bundle))
        case .public: (.globe, String(localized: "Everyone", bundle: #bundle))
        }
        HStack(spacing: 4) {
            HydraIconImage(icon).font(.caption2)
            Text(label).font(HydraFont.labelMedium)
        }
        .foregroundStyle(HydraColors.body)
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .background(HydraColors.indicator, in: RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous))
    }
}

/// A bordered like or vote button. Content, so not glass.
private struct PillButton: View {
    let icon: HydraIcon
    let text: String
    let selected: Bool
    let accessibilityLabel: String
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled
    private let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)

    var body: some View {
        Button {
            action()
        } label: {
            HStack(spacing: 6) {
                HydraIconImage(icon).font(.footnote)
                Text(text).font(HydraFont.labelLarge)
            }
            .foregroundStyle(!isEnabled ? HydraColors.disabled : selected ? HydraColors.muted : HydraColors.body)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(selected ? HydraColors.indicator : .clear, in: shape)
            .overlay(shape.strokeBorder(selected ? HydraColors.muted : HydraColors.border, lineWidth: 1))
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(text)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Comments

private struct CommentsHeader: View {
    let feed: CommentFeed
    let onSort: (ScreenshotCommentSort) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HydraDivider(color: HydraColors.border).padding(.top, 8)
            HStack(spacing: 8) {
                HydraIconImage(.message).font(.footnote).foregroundStyle(HydraColors.muted)
                Text(feed.total > 0 ? String(localized: "\(feed.total) comments", bundle: #bundle) : String(localized: "Comments", bundle: #bundle))
                    .font(HydraFont.titleSmall)
                    .foregroundStyle(HydraColors.muted)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if feed.total > 1 {
                    HydraChip(String(localized: "Recent", bundle: #bundle), isSelected: feed.sort == .newest) { onSort(.newest) }
                    HydraChip(String(localized: "Top", bundle: #bundle), isSelected: feed.sort == .top) { onSort(.top) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 8)
        }
    }
}

private struct CommentsFooter: View {
    let feed: CommentFeed
    let onRetry: () -> Void
    let onMore: () -> Void

    var body: some View {
        Group {
            if feed.loading {
                ProgressView().tint(HydraColors.muted)
            } else if feed.failed {
                HStack(spacing: 8) {
                    Text("Could not load comments", bundle: #bundle).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
                    Button(String(localized: "Try again", bundle: #bundle), action: onRetry).hydraButton(.text(color: HydraColors.muted), size: .regular)
                }
            } else if feed.loaded && feed.comments.isEmpty {
                Text("No comments yet", bundle: #bundle).font(HydraFont.body).foregroundStyle(HydraColors.secondary)
            } else if feed.nextCursor != nil {
                Button(String(localized: "Load more comments", bundle: #bundle), action: onMore).hydraButton(.outline, size: .regular)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(16)
    }
}

private struct CommentRow: View {
    let comment: ScreenshotComment
    let isScreenshotOwner: Bool
    let signedIn: Bool
    let onProfile: () -> Void
    let onVote: (Vote) -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onReport: () -> Void

    private let banner = LinearGradient(colors: [Color.black.opacity(0xBF / 255.0), Color.black.opacity(0x99 / 255.0)], startPoint: .leading, endPoint: .trailing)
    private let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)

    var body: some View {
        let detail = comment.authorBannerUrl == nil ? HydraColors.secondary : HydraColors.body
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Button(action: onProfile) {
                    UserAvatar(user: comment.author, size: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(comment.author.displayName)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Button(action: onProfile) {
                            Text(comment.author.displayName).font(HydraFont.labelLarge).foregroundStyle(HydraColors.muted).lineLimit(1)
                        }
                        .buttonStyle(.plain)
                        if isScreenshotOwner {
                            Text("Author", bundle: #bundle)
                                .font(HydraFont.labelSmall)
                                .foregroundStyle(HydraColors.muted)
                                .padding(.horizontal, 4)
                                .background(HydraColors.indicator, in: RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous))
                        }
                    }
                    let time = formatRelativeTime(comment.createdAt)
                    Text(comment.editedAt != nil ? String(localized: "\(time) · edited", bundle: #bundle) : time)
                        .font(HydraFont.labelMedium.weight(.regular))
                        .foregroundStyle(detail)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                menu(tint: detail)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { BannerBackground(comment.authorBannerUrl, scrim: banner) }
            .clipShape(shape)

            VStack(alignment: .leading, spacing: 0) {
                if comment.isHidden {
                    Text("Only you can see this comment", bundle: #bundle)
                        .font(HydraFont.labelMedium)
                        .foregroundStyle(HydraColors.warning)
                        .padding(.top, 8)
                }
                // Kotlin: bodyMedium with bodyLarge's line height, so the same size as other body text.
                Text(AttributedString.fromHtml(comment.bodyHtml).trimmingWhitespace())
                    .font(HydraFont.body)
                    .lineSpacing(2)
                    .foregroundStyle(HydraColors.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 8)
                HStack(spacing: 8) {
                    PillButton(
                        icon: comment.votes.myVote == .up ? .thumbsUpFilled : .thumbsUp,
                        text: comment.votes.upvotes.formatted(),
                        selected: comment.votes.myVote == .up,
                        accessibilityLabel: String(localized: "Upvote", bundle: #bundle)
                    ) { onVote(.up) }
                    PillButton(
                        icon: comment.votes.myVote == .down ? .thumbsDownFilled : .thumbsDown,
                        text: comment.votes.downvotes.formatted(),
                        selected: comment.votes.myVote == .down,
                        accessibilityLabel: String(localized: "Downvote", bundle: #bundle)
                    ) { onVote(.down) }
                }
                .padding(.top, 6)
            }
            .padding(.horizontal, 8)
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    @ViewBuilder private func menu(tint: Color) -> some View {
        let canReport = signedIn && !comment.isOwn
        if comment.isOwn || comment.canDelete || canReport {
            Menu {
                if comment.isOwn { Button(action: onEdit) { Label(String(localized: "Edit comment", bundle: #bundle), hydraIcon: .pencil) } }
                if canReport { Button(action: onReport) { Label(String(localized: "Report comment", bundle: #bundle), hydraIcon: .flag) } }
                if comment.canDelete { Button(role: .destructive, action: onDelete) { Label(String(localized: "Delete comment", bundle: #bundle), hydraIcon: .trash) } }
            } label: {
                Label(String(localized: "Comment options", bundle: #bundle), hydraIcon: .moreVertical)
                    .labelStyle(.iconOnly)
                    .foregroundStyle(tint)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
                    .padding(-2)
            }
        }
    }
}

/// The composer: glass floating over the comments, like the chat composer.
private struct CommentBar: View {
    let screenshot: Screenshot
    let draft: CommentDraft
    let onTextChange: (String) -> Void
    let onCancelEdit: () -> Void
    let onSubmit: () -> Void
    @Environment(\.account) private var account
    @FocusState private var focused: Bool

    private var notice: String? {
        guard account.signedIn else { return nil }
        if !screenshot.isApproved { return String(localized: "Comments are unavailable right now.", bundle: #bundle) }
        if !screenshot.commentsEnabled { return String(localized: "Comments are turned off for this screenshot.", bundle: #bundle) }
        if !screenshot.canComment { return String(localized: "The owner has limited who can comment on this screenshot.", bundle: #bundle) }
        return nil
    }

    var body: some View {
        VStack(spacing: 8) {
            if !account.signedIn {
                HStack {
                    Text("Sign in to join the conversation.", bundle: #bundle).font(HydraFont.body).foregroundStyle(HydraColors.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(String(localized: "Sign in", bundle: #bundle)) { account.requestSignIn() }.hydraButton(.text(color: HydraColors.muted), size: .regular)
                }
            } else if let notice {
                Text(notice).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 10)
            } else {
                composer
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    private var composer: some View {
        VStack(spacing: 6) {
            if draft.editing != nil {
                HStack(spacing: 6) {
                    HydraIconImage(.pencil).font(.caption).foregroundStyle(HydraColors.secondary)
                    Text("Editing your comment", bundle: #bundle).font(HydraFont.labelMedium.weight(.regular)).foregroundStyle(HydraColors.secondary)
                    Spacer()
                    Button(String(localized: "Cancel", bundle: #bundle), action: onCancelEdit).hydraButton(.text(color: HydraColors.muted), size: .small)
                }
                .padding(.horizontal, 8)
            }
            GlassEffectContainer(spacing: 8) {
                HStack(alignment: .bottom, spacing: 8) {
                    TextField(
                        text: Binding(get: { draft.text }, set: { onTextChange($0) }),
                        axis: .vertical
                    ) {
                        Text("Write a comment", bundle: #bundle).foregroundStyle(HydraColors.placeholder)
                    }
                    .lineLimit(1...5)
                    .font(HydraFont.body)
                    .foregroundStyle(HydraColors.muted)
                    .textInputAutocapitalization(.sentences)
                    .focused($focused)
                    .disabled(draft.submitting)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .contentShape(.rect)
                    // The glass goes behind the field, not over it: applied to the field itself it
                    // wraps the field in a layer that takes the hit test, so the field couldn't be
                    // found under a finger.
                    .background {
                        Color.clear
                            .hydraGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), interactive: false)
                            .allowsHitTesting(false)
                    }
                    .accessibilityIdentifier("screenshot.commentField")
                    Button {
                        focused = false
                        onSubmit()
                    } label: {
                        Label(draft.editing != nil ? String(localized: "Save comment", bundle: #bundle) : String(localized: "Comment", bundle: #bundle), hydraIcon: .send).labelStyle(.iconOnly)
                    }
                    .hydraIconButton()
                    .disabled(!draft.canSubmit)
                }
            }
            if !draft.text.isEmpty {
                Text(verbatim: "\(draft.text.kotlinLength)/\(commentMaxLength)")
                    .font(HydraFont.labelMedium)
                    .foregroundStyle(HydraColors.placeholder)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, 8)
            }
        }
    }
}

// MARK: - Previews

private func previewRepository(comments: Bool = true) -> FakeScreenshotsRepository {
    let list = [
        ScreenshotComment(
            id: "c-1", bodyHtml: "<p>That boss fight was <b>brutal</b>.</p>", createdAt: FakeData.now - 3_600_000, editedAt: nil,
            author: FakeData.ana, authorBannerUrl: nil, votes: VoteTally(upvotes: 3, downvotes: 0, myVote: .up), isHidden: false, isOwn: false, canDelete: false
        ),
        ScreenshotComment(
            id: "c-2", bodyHtml: "<p>Which build is this?</p>", createdAt: FakeData.now - 600_000, editedAt: FakeData.now,
            author: FakeData.me, authorBannerUrl: nil, votes: VoteTally(upvotes: 0, downvotes: 1, myVote: nil), isHidden: false, isOwn: true, canDelete: true
        ),
    ]
    return FakeScreenshotsRepository(
        features: ScreenshotFeatures(enabled: true, comments: comments),
        comments: [FakeData.me.id + "/s-1": list]
    )
}

#Preview("Mine") {
    NavigationStack {
        ScreenshotScreen(ownerId: FakeData.me.id, screenshotId: "s-1", browse: ["\(FakeData.me.id)/s-1", "\(FakeData.ana.id)/s-2"], repository: previewRepository())
    }
    .environment(\.account, AccountAccess(signedIn: true, requestSignIn: {}))
}

#Preview("Someone else's, signed out") {
    NavigationStack {
        ScreenshotScreen(ownerId: FakeData.ana.id, screenshotId: "s-2", browse: [], repository: previewRepository())
    }
}

#Preview("Not found") {
    NavigationStack {
        ScreenshotScreen(ownerId: "x", screenshotId: "missing", browse: [], repository: FakeScreenshotsRepository())
    }
}
