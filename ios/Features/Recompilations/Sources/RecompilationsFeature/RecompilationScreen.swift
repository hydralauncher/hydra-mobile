import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
///
/// `-HydraOpen` states (Debug, with `-HydraRoute recompilation`): `recompilation.loading`,
/// `.failed`, `.notFound`, `.noReadme`, `.releasesFailed`, `.releasesEmpty` shape the data;
/// `.readme`, `.pinned`, `.collapse`, `.longCollapse`, `.releases`, `.notes` and `.longNotesCollapse` drive the screen (see
/// `DebugStates.swift`).
public struct RecompilationScreen: View {
    @State private var model: RecompilationViewModel

    public init(objectId: String, slug: String, dependencies: HydraDependencies) {
        var repository = dependencies.recompilations
        #if DEBUG
        repository = DebugRecompilationState.wrap(repository)
        #endif
        _model = State(initialValue: RecompilationViewModel(
            objectId: objectId,
            slug: slug,
            repository: repository,
            library: dependencies.library
        ))
    }

    public var body: some View {
        RecompilationContent(model: model)
            .task { await model.start() }
    }
}

/// Android's `navigateToRecompilationReviews` and the match behind `navigateBackToGame`.
enum RecompilationRoutes {
    /// The Reviews page for a recompilation: the game id carries the classics prefix, and the slug
    /// and name ride along for the title and the port's reviews.
    static func reviews(_ summary: RecompilationSummary) -> AppRoute {
        .reviews(
            gameId: Game.id(shop: LibraryGame.classicsShop, objectId: summary.objectId),
            recompilationSlug: summary.slug,
            recompilationName: summary.name
        )
    }

    /// True for the game page of `gameId`: the previous entry that `back(to:orPush:)` pops to.
    static func isGame(_ gameId: String) -> @MainActor (AppRoute) -> Bool {
        { route in
            if case let .game(id, _) = route { id == gameId } else { false }
        }
    }
}

#if DEBUG
@MainActor
private func waitForTheEndOfTheLongText() async {
    let settleTime = Duration.seconds(1)
    let pauseBetweenLooks = Duration.milliseconds(100)
    while !DebugOpen.scrolledThroughToEnd, !Task.isCancelled { try? await Task.sleep(for: pauseBetweenLooks) }
    try? await Task.sleep(for: settleTime)
}
#endif

private enum Layout {
    static let readmePreview: CGFloat = 260
    static let notesPreview: CGFloat = 140
}

struct RecompilationContent: View {
    let model: RecompilationViewModel
    @Environment(\.navigate) private var navigate
    @Environment(\.stack) private var stack
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var readmeExpandedChoice = false
    @State private var topInset: CGFloat = 0
    @State private var readmeStart: CGFloat = 0
    @State private var readmeTextStart: CGFloat = 0
    @State private var readmeTextEnd: CGFloat = 0
    @State private var scrolledPastReadmeStart = false
    @State private var insideReadmeText = false
    @State private var scroll = ScrollPosition()

    var body: some View {
        let state = model.uiState
        let details = state.details.value
        let readmeExpanded = readmeExpandedChoice && (state.readme.value ?? nil) != nil
        let showsReadmeBar = readmeExpanded && insideReadmeText && state.tab == .overview
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Hero(details: details, libraryEntry: model.libraryEntry, topInset: topInset)
                switch state.details {
                case .notFound:
                    EmptyState(
                        icon: .monitor,
                        title: String(localized: "Project not found", bundle: #bundle),
                        message: String(localized: "This PC version isn't available right now.", bundle: #bundle)
                    )
                case .failed:
                    EmptyState(
                        icon: .monitor,
                        title: String(localized: "Couldn't load this project", bundle: #bundle),
                        message: String(localized: "Check your connection and try again.", bundle: #bundle)
                    ) {
                        Button(String(localized: "Try again", bundle: #bundle)) { model.load() }.hydraButton(.outline, size: .regular)
                    }
                case .loading:
                    VStack(spacing: 12) {
                        ForEach(0..<3, id: \.self) { _ in Skeleton(height: 120) }
                    }
                    .padding(16)
                case let .ready(details):
                    tabs(state)
                    switch state.tab {
                    case .overview:
                        overview(details, state: state, readmeExpanded: readmeExpanded)
                    case .releases:
                        releases(state.releases)
                    }
                }
            }
            .coordinateSpace(.named("content"))
            .padding(.bottom, 24)
        }
        .scrollPosition($scroll)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > readmeStart } action: { scrolledPastReadmeStart = $1 }
        .onScrollGeometryChange(for: Bool.self) {
            let top = $0.contentOffset.y + $0.contentInsets.top
            return top > readmeTextStart && top < readmeTextEnd
        } action: { insideReadmeText = $1 }
        .coordinateSpace(.named("scroll"))
        #if DEBUG
        .task(id: state.details.value != nil && state.readme.value != nil) { await debugOpen() }
        #endif
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
        .background(HydraColors.background)
        .scrollEdgeEffectStyle(showsReadmeBar ? .hard : .soft, for: .top)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle(showsReadmeBar ? String(localized: "README", bundle: #bundle) : "")
        .navigationSubtitle(showsReadmeBar ? details.flatMap(repositoryCredit) ?? "" : "")
        .toolbar {
            if showsReadmeBar, let details { readmeBarItems(details) }
        }
    }

    private func repositoryCredit(_ details: RecompilationDetails) -> String? {
        guard !details.repositoryName.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return String(localized: "From \(details.repositoryName)", bundle: #bundle)
    }

    @ToolbarContentBuilder
    private func readmeBarItems(_ details: RecompilationDetails) -> some ToolbarContent {
        if let url = details.repositoryUrl.flatMap(URL.init(string:)) {
            ToolbarItem(placement: .topBarTrailing) {
                Button(String(localized: "GitHub", bundle: #bundle)) { openURL(url) }
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button(action: collapseReadme) {
                Label(String(localized: "Show less", bundle: #bundle), hydraIcon: .chevronUp)
            }
        }
    }

    private func tabs(_ state: RecompilationUiState) -> some View {
        HydraTabRow(
            tabs: [
                HydraTab(String(localized: "Overview", bundle: #bundle)),
                HydraTab(String(localized: "Releases", bundle: #bundle), count: state.releases.value.map(\.count).flatMap { $0 > 0 ? $0 : nil }),
            ],
            selectedIndex: state.tab.rawValue,
            scrollable: true,
            onSelect: { model.selectTab(RecompilationTab(rawValue: $0) ?? .overview) }
        )
    }

    // MARK: Overview

    @ViewBuilder
    private func overview(_ details: RecompilationDetails, state: RecompilationUiState, readmeExpanded: Bool) -> some View {
        TestedCard(tested: details.summary.tested)
            .padding(.horizontal, 16)
            .padding(.top, 20)
        ReviewsCard(details: details) {
            navigate(RecompilationRoutes.reviews(details.summary))
        }
        .padding(.horizontal, 16)
        .padding(.top, 24)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("content")).maxY } action: { readmeStart = $0 }
        readmeHeader(details, expanded: readmeExpanded, collapse: collapseReadme)
        readmeBody(state.readme, expanded: readmeExpanded, collapse: collapseReadme)
            .onGeometryChange(for: ClosedRange<CGFloat>.self) {
                let frame = $0.frame(in: .named("content"))
                return frame.minY...frame.maxY
            } action: {
                readmeTextStart = $0.lowerBound
                readmeTextEnd = $0.upperBound
            }
        AboutCard(details: details, onGameClick: openGame)
            .padding(.horizontal, 16)
            .padding(.top, 24)
    }

    /// Android's `navigateBackToGame`: back to the game page when this was opened from it, else a
    /// new one.
    private func openGame(_ id: String) {
        stack.back(to: RecompilationRoutes.isGame(id), orPush: .game(gameId: id))
    }

    private func readmeHeader(_ details: RecompilationDetails, expanded: Bool, collapse: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                SectionTitle(String(localized: "README", bundle: #bundle))
                if let credit = repositoryCredit(details) {
                    Text(credit)
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let url = details.repositoryUrl.flatMap(URL.init(string:)) {
                Button(String(localized: "GitHub", bundle: #bundle)) { openURL(url) }.hydraButton(.outline, size: .regular)
            }
            if expanded {
                Button(action: collapse) {
                    Label { Text("Show less", bundle: #bundle) } icon: { HydraIconImage(.chevronUp, size: 18) }
                }
                .labelStyle(.iconOnly)
                .hydraIconButton()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 24)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private func readmeBody(_ readme: RecompLoad<MarkdownDocument?>, expanded: Bool, collapse: @escaping () -> Void) -> some View {
        Group {
            switch readme {
            case .loading:
                Skeleton(height: 160)
            case let .ready(.some(document)):
                CollapsibleMarkdown(
                    document: document,
                    previewHeight: Layout.readmePreview,
                    expandLabel: String(localized: "Show full README", bundle: #bundle),
                    collapseLabel: String(localized: "Show less", bundle: #bundle),
                    expanded: expanded,
                    fadeColor: HydraColors.background
                ) { wantsExpanded in
                    if wantsExpanded { readmeExpandedChoice = true } else { collapse() }
                }
            case .ready(.none), .failed, .notFound:
                Text("README unavailable.", bundle: #bundle)
                    .font(HydraFont.body)
                    .foregroundStyle(HydraColors.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Android's `keepInView`: a collapsed README that was scrolled past brings its header back.
    private func collapseReadme() {
        guard scrolledPastReadmeStart else {
            withAnimation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion)) {
                readmeExpandedChoice = false
            }
            return
        }
        // Scrolled past: the README shrinks at once and the header comes back to the top, as
        // Android's `scrollToItem`. Animating the collapse would move the header mid-scroll.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            readmeExpandedChoice = false
            scroll.scrollTo(y: readmeStart)
        }
    }

    #if DEBUG
    private func debugOpen() async {
        guard model.uiState.details.value != nil, model.uiState.readme.value != nil,
              let state = DebugRecompilationState.requested else { return }
        switch state {
        case .releases, .notes, .longNotesCollapse, .releasesFailed, .releasesEmpty:
            model.selectTab(.releases)
        case .readme, .pinned, .collapse, .longCollapse:
            readmeExpandedChoice = true
            guard state != .readme else { return }
            if state == .longCollapse {
                await waitForTheEndOfTheLongText()
                return collapseReadme()
            }
            try? await Task.sleep(for: .milliseconds(600))
            scroll.scrollTo(edge: .bottom)
            guard state == .collapse else { return }
            try? await Task.sleep(for: .seconds(1.5))
            collapseReadme()
        default:
            break
        }
    }
    #endif

    // MARK: Releases

    @ViewBuilder
    private func releases(_ releases: RecompLoad<[ReleaseEntry]>) -> some View {
        switch releases {
        case .loading:
            Skeleton(height: 120).padding(16)
        case .failed, .notFound:
            EmptyState(
                icon: .download,
                title: String(localized: "Couldn't load this project", bundle: #bundle),
                message: String(localized: "Check your connection and try again.", bundle: #bundle)
            ) {
                Button(String(localized: "Try again", bundle: #bundle)) { model.loadReleases() }.hydraButton(.outline, size: .regular)
            }
        case let .ready(entries):
            if entries.isEmpty {
                EmptyState(
                    icon: .download,
                    title: String(localized: "No releases yet", bundle: #bundle),
                    message: String(localized: "This project hasn't published a release.", bundle: #bundle)
                )
            } else {
                ForEach(entries, id: \.release.tag) { entry in
                    ReleaseCard(entry: entry, topInset: topInset) { scroll.scrollTo(y: $0) }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                }
            }
        }
    }
}

// MARK: - Pieces

private struct Skeleton: View {
    let height: CGFloat

    var body: some View {
        HydraColors.surfaceLow
            .frame(height: height)
            .clipShape(.hydraRounded(HydraRadius.medium))
            .accessibilityHidden(true)
    }
}

private struct SectionTitle: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(HydraFont.titleMedium)
            .foregroundStyle(HydraColors.muted)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct Hero: View {
    let details: RecompilationDetails?
    let libraryEntry: LibraryGame?
    /// The bars' height: the banner runs up under them to the top of the screen, as Android's
    /// edge-to-edge hero does.
    let topInset: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let details {
                HStack(spacing: 16) {
                    RemoteImage(details.summary.iconUrl, placeholderColor: HydraColors.surfaceHighest)
                        .frame(width: 72, height: 72)
                        .clipShape(.hydraRounded(HydraRadius.card))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(details.summary.name)
                            .font(HydraFont.titleLarge)
                            .foregroundStyle(HydraColors.muted)
                            .accessibilityAddTraits(.isHeader)
                        Text("by \(details.summary.author)", bundle: #bundle)
                            .font(HydraFont.bodySmall)
                            .foregroundStyle(HydraColors.body)
                        if let libraryEntry {
                            HStack(spacing: 6) {
                                HydraIconImage(.clock, size: 14)
                                Text(libraryEntry.playtimeMinutes <= 0
                                    ? String(localized: "You haven't played \(details.gameTitle) yet", bundle: #bundle)
                                    : String(localized: "Played for \(formatPlaytime(libraryEntry.playtimeMinutes))", bundle: #bundle))
                                    .font(HydraFont.bodySmall)
                            }
                            .foregroundStyle(HydraColors.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text("A PC version of this game. Install and play it from Hydra on your PC.", bundle: #bundle)
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .top) {
            BannerBackground(
                details?.heroUrl,
                scrim: LinearGradient(
                    colors: [HydraColors.background.opacity(0.4), HydraColors.background.opacity(0.9), HydraColors.background],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                imageOpacity: 0.7
            )
            .padding(.top, -topInset)
        }
    }
}

private struct ReviewsCard: View {
    let details: RecompilationDetails
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(String(localized: "Reviews", bundle: #bundle))
            HydraCard(padding: 16, action: action) {
                HStack(spacing: 12) {
                    HydraIconImage(.starFilled, size: 18).foregroundStyle(HydraColors.muted)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(details.averageScore.map(formatRating) ?? String(localized: "No rating yet", bundle: #bundle))
                            .font(HydraFont.titleSmall)
                            .foregroundStyle(HydraColors.muted)
                        Text("\(details.reviewCount) reviews", bundle: #bundle)
                            .font(HydraFont.bodySmall)
                            .foregroundStyle(HydraColors.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    HydraIconImage(.chevronRight, size: 18).foregroundStyle(HydraColors.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct TestedCard: View {
    let tested: RecompilationTested

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(String(localized: "Tested on Hydra", bundle: #bundle))
            HydraCard(padding: 16) {
                HStack(spacing: 12) {
                    TestedMedal(level: tested.level, size: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(testedLevelLabel(tested.level))
                            .font(HydraFont.bodyLarge.weight(.semibold))
                            .foregroundStyle(HydraColors.muted)
                        Text("\(tested.workingCount) of \(tested.features.count) features work", bundle: #bundle)
                            .font(HydraFont.bodySmall)
                            .foregroundStyle(HydraColors.body)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                if !tested.features.isEmpty {
                    HydraDivider().padding(.vertical, 14)
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(tested.features, id: \.feature) { entry in
                            FeatureRow(feature: entry.feature, status: entry.status)
                        }
                    }
                }
            }
        }
    }
}

private struct FeatureRow: View {
    let feature: TestedFeature
    let status: TestedFeatureStatus

    var body: some View {
        let works = status == .works
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(works ? HydraColors.muted : HydraColors.border)
                HydraIconImage(icon, size: 12).foregroundStyle(works ? HydraColors.background : HydraColors.secondary)
            }
            .frame(width: 20, height: 20)
            .accessibilityHidden(true)
            Text(label)
                .font(HydraFont.body)
                .foregroundStyle(works ? HydraColors.muted : HydraColors.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if status == .testing {
                Text("Testing", bundle: #bundle).font(HydraFont.labelSmall).foregroundStyle(HydraColors.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(works ? String(localized: "Works", bundle: #bundle) : status == .testing ? String(localized: "Testing", bundle: #bundle) : String(localized: "Unsupported", bundle: #bundle))
    }

    private var icon: HydraIcon {
        switch status {
        case .works: .check
        case .testing: .clock
        case .unsupported: .close
        }
    }

    private var label: String {
        switch feature {
        case .launch: String(localized: "Launches from Hydra", bundle: #bundle)
        case .playtime: String(localized: "Tracks playtime", bundle: #bundle)
        case .cloudSaves: String(localized: "Cloud saves", bundle: #bundle)
        case .controller: String(localized: "Controller", bundle: #bundle)
        }
    }
}

private struct AboutCard: View {
    let details: RecompilationDetails
    let onGameClick: (String) -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(String(localized: "About the project", bundle: #bundle))
            HydraCard(padding: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    AboutRow(icon: .gamepad, label: String(localized: "Game", bundle: #bundle), value: details.gameTitle) {
                        onGameClick(Game.id(shop: LibraryGame.classicsShop, objectId: details.summary.objectId))
                    }
                    if let version = details.versionName {
                        let released = details.releasedAt.map { Date(epochMillis: $0).formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: DeviceLocale.current)) }
                        AboutRow(icon: .sync, label: String(localized: "Version", bundle: #bundle), value: [version, released].compactMap { $0 }.joined(separator: " · "))
                    }
                    if !details.systems.isEmpty {
                        AboutRow(icon: .monitor, label: String(localized: "Systems", bundle: #bundle), value: details.systems.map(systemName).joined(separator: ", "))
                    }
                    if let license = details.license {
                        AboutRow(icon: .info, label: String(localized: "License", bundle: #bundle), value: license)
                    }
                    if let rom = details.romRequirement {
                        AboutRow(icon: .folder, label: String(localized: "Requires", bundle: #bundle), value: rom)
                    }
                    if let url = details.repositoryUrl.flatMap(URL.init(string:)) {
                        HydraDivider()
                        AboutRow(icon: .externalLink, label: String(localized: "GitHub repository", bundle: #bundle), value: details.repositoryName) { openURL(url) }
                    }
                }
            }
            if details.romRequirement != nil {
                Text("You need your own legally obtained copy of the original game. Hydra doesn't provide game files.", bundle: #bundle)
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
            }
        }
    }

    private func systemName(_ system: String) -> String {
        switch system {
        case "windows": String(localized: "Windows", bundle: #bundle)
        case "linux": String(localized: "Linux", bundle: #bundle)
        case "macos": String(localized: "macOS", bundle: #bundle)
        default: system
        }
    }
}

private struct AboutRow: View {
    let icon: HydraIcon
    let label: String
    let value: String
    var action: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var labelText: some View {
        Text(label)
            .font(HydraFont.bodySmall.weight(.semibold))
            .foregroundStyle(HydraColors.muted)
    }

    private var valueText: some View {
        Text(value)
            .font(HydraFont.bodySmall)
            .foregroundStyle(action != nil ? HydraColors.muted : HydraColors.body)
    }

    var body: some View {
        if let action {
            Button(action: action) { row }
                .buttonStyle(.plain)
        } else {
            row
        }
    }

    private var row: some View {
        HStack(alignment: .top, spacing: 10) {
            HydraIconImage(icon, size: 16).foregroundStyle(HydraColors.body).padding(.top, 1)
            // At accessibility sizes the value goes under its label instead of splitting both
            // into hyphenated scraps beside each other.
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    labelText
                    valueText.lineLimit(3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                labelText
                valueText
                    .multilineTextAlignment(.trailing)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .frame(minHeight: action != nil ? 32 : nil)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct ReleaseCard: View {
    let entry: ReleaseEntry
    let topInset: CGFloat
    /// Brings the card's top back into view (Android's `keepInView`).
    let scrollToTop: (CGFloat) -> Void
    @State private var expanded = false
    @State private var start: CGFloat = 0
    @State private var top: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let release = entry.release
        HydraCard(padding: 16) {
            HStack(spacing: 8) {
                Text(release.title)
                    .font(HydraFont.bodyLarge.weight(.semibold))
                    .foregroundStyle(HydraColors.muted)
                if release.isLatest {
                    // Android's `weight(1f, fill = false)` title: a long title wraps, the pill stays whole.
                    Text("Latest", bundle: #bundle)
                        .font(HydraFont.labelSmall)
                        .foregroundStyle(HydraColors.muted)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(HydraColors.border, in: .capsule)
                        .fixedSize()
                }
            }
            // HydraCard hugs its content; Android's card is `fillMaxWidth`, notes or not.
            .frame(maxWidth: .infinity, alignment: .leading)
            if let publishedAt = release.publishedAt {
                Text(Date(epochMillis: publishedAt).formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: DeviceLocale.current)))
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                    .padding(.top, 4)
            }
            Group {
                if let notes = entry.notes {
                    CollapsibleMarkdown(
                        document: notes,
                        previewHeight: Layout.notesPreview,
                        expandLabel: String(localized: "Show more", bundle: #bundle),
                        collapseLabel: String(localized: "Show less", bundle: #bundle),
                        expanded: expanded,
                        fadeColor: HydraColors.surfaceLow
                    ) { setExpanded($0) }
                } else {
                    Text("No release notes.", bundle: #bundle).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
                }
            }
            .padding(.top, 12)
        }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("scroll")).minY } action: { top = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("content")).minY } action: { start = $0 }
        #if DEBUG
        .task { await debugOpen() }
        #endif
    }

    private func setExpanded(_ wantsExpanded: Bool) {
        // Collapsing a card whose top scrolled under the bars: shrink it at once
        // and bring its top back, as the README does.
        if !wantsExpanded, top <= topInset + 1 {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                expanded = false
                scrollToTop(start)
            }
        } else {
            withAnimation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion)) {
                expanded = wantsExpanded
            }
        }
    }

    #if DEBUG
    private func debugOpen() async {
        guard entry.release.isLatest else { return }
        if DebugOpen.take("recompilation.notes") { expanded = true }
        if DebugOpen.take("recompilation.longNotesCollapse") {
            expanded = true
            await waitForTheEndOfTheLongText()
            setExpanded(false)
        }
    }
    #endif
}

/// Android's `CollapsibleMarkdown`: a preview that fades out where it's cut, with a button to
/// open all of it. Short texts show whole and get no button.
private struct CollapsibleMarkdown: View {
    let document: MarkdownDocument
    let previewHeight: CGFloat
    let expandLabel: String
    let collapseLabel: String
    let expanded: Bool
    let fadeColor: Color
    let onExpandedChange: (Bool) -> Void
    @State private var tallerThanPreview = false

    var body: some View {
        let overflows = tallerThanPreview || document.isTruncated
        let collapsed = overflows && !expanded
        VStack(spacing: 8) {
            MarkdownView(blocks: expanded ? document.blocks : document.previewBlocks)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: Bool.self) { $0.size.height > previewHeight } action: { if $0 { tallerThanPreview = true } }
                .frame(maxHeight: collapsed ? previewHeight : nil, alignment: .top)
                .clipped()
                .overlay(alignment: .bottom) {
                    if collapsed {
                        LinearGradient(colors: [fadeColor.opacity(0), fadeColor], startPoint: .top, endPoint: .bottom)
                            .frame(height: 64)
                            .allowsHitTesting(false)
                    }
                }
            if overflows {
                Button(expanded ? collapseLabel : expandLabel) { onExpandedChange(!expanded) }
                    .hydraButton(.outline, size: .regular)
                    .padding(.top, 0)
            }
        }
    }
}

// MARK: - Previews

private func previewDependencies() -> HydraDependencies { .fake() }

#Preview("Overview") {
    NavigationStack {
        RecompilationScreen(objectId: "292030", slug: "witcher3-native", dependencies: previewDependencies())
    }
    .preferredColorScheme(.dark)
}

#Preview("Not found") {
    NavigationStack {
        RecompilationScreen(objectId: "nope", slug: "missing", dependencies: previewDependencies())
    }
    .preferredColorScheme(.dark)
}
