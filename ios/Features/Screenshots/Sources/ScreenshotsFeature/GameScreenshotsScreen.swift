import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
/// A game's screenshots: the community's, or your own grouped by the day you took them.
///
/// Debug `-HydraOpen` states (see `ScreenshotsDebug`), with `-HydraRoute gameScreenshots`:
/// `screenshots.mine` (My Screenshots, with day headers), `screenshots.open` (opens the first card,
/// with neighbours to browse). The community feed is the fake's: a first page of only spoilers,
/// paged four at a time.
public struct GameScreenshotsScreen: View {
    @State private var model: GameScreenshotsViewModel

    public init(gameId: String, title: String, mine: Bool, dependencies: HydraDependencies) {
        _model = State(initialValue: GameScreenshotsViewModel(gameId: gameId, title: title, mine: mine, repository: dependencies.screenshots))
    }

    public var body: some View {
        GameScreenshotsContent(model: model)
            .task { await model.start() }
    }
}

struct GameScreenshotsContent: View {
    let model: GameScreenshotsViewModel
    @Environment(\.account) private var account
    @Environment(\.displayPreferences) private var preferences
    @Environment(\.toast) private var toast
    @Environment(\.navigate) private var navigate
    @Environment(\.signInSnackbar) private var promptSignIn
    @State private var confirmDeleteAll = false
    @State private var showCommunityAnyway = false

    private var state: GameScreenshotsUiState { model.state }
    private var feed: ScreenshotFeed { state.tab == .community ? state.community : state.mine }
    private var communityHidden: Bool { state.tab == .community && preferences.hideCommunityScreenshots && !showCommunityAnyway }
    private var shown: [Screenshot] {
        state.tab == .community && state.hideSpoilers ? feed.screenshots.filter { !$0.isSpoiler } : feed.screenshots
    }

    var body: some View {
        VStack(spacing: 0) {
            if state.adultContentHidden {
                AdultContentHiddenState()
                    .frame(maxHeight: .infinity)
            } else {
                HydraTabRow(
                    tabs: [HydraTab(String(localized: "My Screenshots", bundle: #bundle)), HydraTab(String(localized: "Community Screenshots", bundle: #bundle))],
                    selectedIndex: state.tab == .mine ? 0 : 1
                ) { model.selectTab($0 == 0 ? .mine : .community) }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) { content }
                        .padding(.horizontal, 16)
                        .padding(.top, 16)
                        .padding(.bottom, 24)
                }
                .refreshable { await model.pullToRefresh() }
                .scrollEdgeEffectStyle(.soft, for: .top)
            }
        }
        .background(HydraColors.background)
        .navigationTitle(String(localized: "Screenshots", bundle: #bundle))
        .navigationSubtitle(state.adultContentHidden ? "" : state.title)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(String(localized: "Delete published screenshots?", bundle: #bundle), isPresented: $confirmDeleteAll, titleVisibility: .visible) {
            Button(String(localized: "Delete", bundle: #bundle), role: .destructive) { model.deleteAllMine() }
            Button(String(localized: "Cancel", bundle: #bundle), role: .cancel) {}
        } message: {
            Text("Your published screenshots of this game, with their likes and comments, will be deleted. This can't be undone.", bundle: #bundle)
        }
        #if DEBUG
        .task { await openDebugState() }
        #endif
        .task {
            for await event in model.events.stream() {
                switch event {
                case .likeFailed: toast(Toast(String(localized: "Could not update your like", bundle: #bundle), style: .failure))
                case let .mineDeleted(result): toast(Toast(Self.message(for: result), style: result.isDeleted ? .success : .failure))
                }
            }
        }
    }

    @ViewBuilder private var content: some View {
        if state.tab == .community && !communityHidden { toolbar }
        if state.tab == .mine && !account.signedIn {
            SignInPrompt(icon: .image, title: String(localized: "Sign in to see your screenshots", bundle: #bundle), message: String(localized: "Screenshots you publish from Hydra on your PC show up here.", bundle: #bundle))
                .frame(maxWidth: .infinity)
        } else if communityHidden {
            EmptyState(icon: .eyeOff, title: String(localized: "Community screenshots are hidden", bundle: #bundle), message: String(localized: "You have disabled community screenshots in settings.", bundle: #bundle)) {
                Button(String(localized: "Proceed anyway", bundle: #bundle)) { showCommunityAnyway = true }.hydraButton(.outline, size: .regular)
            }
            .frame(maxWidth: .infinity)
        } else {
            list
        }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            HydraChip(String(localized: "Recent", bundle: #bundle), isSelected: state.sort == .recent, systemImage: "clock.arrow.circlepath") { model.setSort(.recent) }
            HydraChip(String(localized: "Top", bundle: #bundle), isSelected: state.sort == .top, systemImage: "star.fill") { model.setSort(.top) }
            Spacer(minLength: 8)
            Button { model.setHideSpoilers(!state.hideSpoilers) } label: {
                HStack(spacing: 6) {
                    Image(systemName: state.hideSpoilers ? "checkmark.square.fill" : "square")
                        .font(.title3)
                        .foregroundStyle(state.hideSpoilers ? HydraColors.muted : HydraColors.secondary)
                    Text("Hide spoilers", bundle: #bundle).font(HydraFont.bodySmall).foregroundStyle(HydraColors.body)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isToggle)
            .accessibilityValue(state.hideSpoilers ? String(localized: "On", bundle: #bundle) : String(localized: "Off", bundle: #bundle))
        }
    }

    @ViewBuilder private var list: some View {
        let days: [(day: Date?, screenshots: [Screenshot])] = state.tab == .mine
            ? CaptureDays.group(shown).map { ($0.day, $0.screenshots) }
            : [(nil, shown)]
        let ordered = days.flatMap(\.screenshots).map(\.ref)
        ForEach(days.indices, id: \.self) { index in
            let group = days[index]
            if let day = group.day {
                Text(CaptureDays.label(for: day))
                    .font(HydraFont.titleSmall)
                    .foregroundStyle(HydraColors.muted)
                    .padding(.top, 4)
                    .accessibilityAddTraits(.isHeader)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 16, alignment: .top)], spacing: 16) {
                ForEach(group.screenshots, id: \.id) { screenshot in
                    ScreenshotCard(
                        screenshot: screenshot,
                        onClick: { navigate(ScreenshotBrowse.route(screenshot.ref, browse: ordered)) },
                        showComments: model.features.comments,
                        onLike: { if account.signedIn { model.toggleLike(screenshot) } else { promptSignIn(String(localized: "Sign in to like screenshots", bundle: #bundle)) } },
                        showAuthor: state.tab == .community
                    )
                    .onAppear { if ordered.suffix(3).contains(screenshot.ref) { loadMoreIfIdle() } }
                }
            }
        }
        if state.tab == .mine && model.features.enabled && feed.loaded && !feed.screenshots.isEmpty && !feed.loading {
            Button { confirmDeleteAll = true } label: {
                Label(String(localized: "Delete all published screenshots", bundle: #bundle), hydraIcon: .trash).frame(maxWidth: .infinity)
            }
            .hydraButton(.danger, size: .regular)
            .disabled(state.deletingMine)
        }
        footer
        // Android asks for the next page whenever the end of the list is in view and the feed
        // changes, not only when a card appears: with every card so far a hidden spoiler (or a
        // page that adds none), cards alone would never ask again.
        Color.clear
            .frame(height: 1)
            .accessibilityHidden(true)
            .task(id: PagingTrigger(tab: state.tab, cursor: feed.nextCursor, loading: feed.loading, failed: feed.failed, hidden: communityHidden)) {
                loadMoreIfIdle()
            }
    }

    #if DEBUG
    private func openDebugState() async {
        switch ScreenshotsDebug.state {
        case "screenshots.mine": model.selectTab(.mine)
        case "screenshots.open":
            // The fake's first page is all spoilers, hidden here: wait for paging to bring a card.
            for _ in 0..<200 where shown.isEmpty { try? await Task.sleep(for: .milliseconds(50)) }
            guard let first = shown.first else { return }
            navigate(ScreenshotBrowse.route(first.ref, browse: shown.map(\.ref)))
        default: break
        }
    }
    #endif

    private struct PagingTrigger: Equatable {
        let tab: GameScreenshotsTab
        let cursor: String?
        let loading: Bool
        let failed: Bool
        let hidden: Bool
    }

    private func loadMoreIfIdle() {
        if !feed.loading && !feed.failed && !communityHidden { model.loadMore() }
    }

    @ViewBuilder private var footer: some View {
        Group {
            if feed.loading {
                ProgressView().tint(HydraColors.muted).padding(.vertical, 16)
            } else if feed.failed {
                EmptyState(icon: .wifiOff, title: String(localized: "Could not load screenshots", bundle: #bundle), message: String(localized: "Check your connection and try again.", bundle: #bundle)) {
                    Button(String(localized: "Try again", bundle: #bundle)) { model.retry() }.hydraButton(.outline, size: .regular)
                }
            } else if feed.loaded && feed.screenshots.isEmpty {
                EmptyState(
                    icon: .image,
                    title: state.tab == .mine ? String(localized: "No screenshots for this game yet", bundle: #bundle) : String(localized: "No community screenshots yet", bundle: #bundle),
                    message: state.tab == .mine
                        ? String(localized: "Take screenshots while playing in Hydra on your PC and publish them to see them here.", bundle: #bundle)
                        : String(localized: "No one has shared screenshots of this game yet.", bundle: #bundle)
                )
            } else if feed.loaded && shown.isEmpty {
                Text("Every screenshot loaded so far is marked as a spoiler", bundle: #bundle)
                    .font(HydraFont.body)
                    .foregroundStyle(HydraColors.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    static func message(for result: ScreenshotBulkDeleteResult) -> String {
        switch result {
        case let .deleted(count): String(localized: "Deleted \(count) screenshots", bundle: #bundle)
        case .rateLimited: String(localized: "You've deleted screenshots too often, so nothing was deleted. Try again in a few minutes.", bundle: #bundle)
        case .failed: String(localized: "Your published screenshots weren't removed, so nothing was deleted. Try again.", bundle: #bundle)
        }
    }
}

extension ScreenshotBulkDeleteResult {
    var isDeleted: Bool {
        if case .deleted = self { true } else { false }
    }
}

#Preview("Community") {
    NavigationStack {
        GameScreenshotsScreen(gameId: FakeData.witcher.id, title: FakeData.witcher.title, mine: false, dependencies: .fake())
    }
    .environment(\.account, AccountAccess(signedIn: true, requestSignIn: {}))
}

#Preview("Mine") {
    NavigationStack {
        GameScreenshotsScreen(gameId: FakeData.witcher.id, title: FakeData.witcher.title, mine: true, dependencies: .fake())
    }
    .environment(\.account, AccountAccess(signedIn: true, requestSignIn: {}))
}

#Preview("Mine, signed out") {
    NavigationStack {
        GameScreenshotsScreen(gameId: FakeData.witcher.id, title: FakeData.witcher.title, mine: true, dependencies: .fake())
    }
}
