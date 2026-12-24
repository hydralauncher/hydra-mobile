import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// What the Gallery tab shows: everything, souvenirs only, or screenshots only.
enum GalleryFilter: CaseIterable, Sendable {
    case all, souvenirs, screenshots
}

private let galleryColumns = 3
private let galleryGap: CGFloat = 3

/// Souvenirs and screenshots in one capture-time order. A source that has more pages only
/// contributes down to its oldest loaded picture, so a later page can't land above what's shown.
func mergeGallery(souvenirs: [Souvenir], moreSouvenirs: Bool, screenshots: [Screenshot], moreScreenshots: Bool) -> [GalleryItem] {
    let cutoff = [
        moreSouvenirs ? souvenirs.map(\.capturedAt).min() ?? .max : nil,
        moreScreenshots ? screenshots.map(\.capturedAt).min() ?? .max : nil,
    ]
    .compactMap(\.self)
    .max() ?? .min
    return (souvenirs.map(GalleryItem.souvenir) + screenshots.map(GalleryItem.screenshot))
        .filter { $0.capturedAt >= cutoff }
        .sorted { $0.capturedAt != $1.capturedAt ? $0.capturedAt > $1.capturedAt : $0.key < $1.key }
}

/// The grid's pictures for `filter`.
func galleryItems(filter: GalleryFilter, souvenirs: ProfileSouvenirsState, screenshots: ProfileScreenshotsState, groupByGame: Bool) -> [GalleryItem] {
    switch filter {
    case .souvenirs:
        let list = groupByGame ? groupedByGame(souvenirs.souvenirs) : souvenirs.souvenirs
        return list.map(GalleryItem.souvenir)
    case .screenshots:
        return screenshots.screenshots.map(GalleryItem.screenshot)
    case .all:
        return mergeGallery(
            souvenirs: souvenirs.sort == .recent ? souvenirs.souvenirs : [],
            moreSouvenirs: souvenirs.sort == .recent && (souvenirs.nextSkip != nil || (souvenirs.loading && souvenirs.souvenirs.isEmpty)),
            screenshots: screenshots.screenshots,
            moreScreenshots: screenshots.nextCursor != nil || (screenshots.loading && screenshots.screenshots.isEmpty)
        )
    }
}

/// Souvenirs grouped by game, games in order of their first souvenir: Kotlin's `groupBy().values.flatten()`.
private func groupedByGame(_ souvenirs: [Souvenir]) -> [Souvenir] {
    var order: [String] = []
    var groups: [String: [Souvenir]] = [:]
    for souvenir in souvenirs {
        if groups[souvenir.game.id] == nil { order.append(souvenir.game.id) }
        groups[souvenir.game.id, default: []].append(souvenir)
    }
    return order.flatMap { groups[$0] ?? [] }
}

/// The Gallery tab: your souvenir notices, the filter chips, then the grid and its footer.
struct ProfileGalleryTab: View {
    let filter: GalleryFilter
    let showFilters: Bool
    let souvenirs: ProfileSouvenirsState
    let souvenirNotice: ProfileVisibility?
    let screenshots: ProfileScreenshotsState
    let items: [GalleryItem]
    let isSelf: Bool
    let isRemote: Bool
    let groupByGame: Bool
    let onFilter: @MainActor (GalleryFilter) -> Void
    let onSortClick: @MainActor () -> Void
    let onItemClick: @MainActor (GalleryItem) -> Void
    let onRetryScreenshots: @MainActor () -> Void
    let onDismissNotice: @MainActor () -> Void

    var body: some View {
        let showsSouvenirs = filter != .screenshots
        let showsScreenshots = filter != .souvenirs && showFilters
        let hidden = hiddenTitle(showsScreenshots: showsScreenshots)
        let canSort = filter != .all && hidden == nil
        if isSelf && showsSouvenirs {
            if souvenirs.limitReached {
                SouvenirNotice(
                    icon: .alertTriangle,
                    title: String(localized: "Souvenir limit reached", bundle: #bundle),
                    message: String(localized: "You have 1,000 souvenirs. Delete one to save new achievement moments.", bundle: #bundle)
                )
            }
            if let notice = souvenirNotice {
                let friends = notice == .friendsOnly
                SouvenirNotice(
                    icon: friends ? .friends : .lock,
                    title: friends ? String(localized: "Friends only", bundle: #bundle) : String(localized: "Private", bundle: #bundle),
                    message: friends ? String(localized: "Only you and your friends can see your souvenirs.", bundle: #bundle) : String(localized: "Only you can see your souvenirs.", bundle: #bundle),
                    onDismiss: onDismissNotice
                )
            }
        }
        if showFilters || canSort {
            HStack(spacing: 0) {
                if showFilters {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            HydraChip(String(localized: "profile_gallery_all", defaultValue: "All", bundle: #bundle), isSelected: filter == .all) { onFilter(.all) }
                            HydraChip(String(localized: "Souvenirs", bundle: #bundle), isSelected: filter == .souvenirs, count: souvenirs.total > 0 ? souvenirs.total : nil) { onFilter(.souvenirs) }
                            HydraChip(String(localized: "Screenshots", bundle: #bundle), isSelected: filter == .screenshots, count: (screenshots.total ?? 0) > 0 ? screenshots.total : nil) { onFilter(.screenshots) }
                        }
                        .padding(.horizontal, 16)
                    }
                    .scrollIndicators(.hidden)
                } else {
                    Spacer(minLength: 0)
                }
                if canSort {
                    SortFilterAction(active: filter == .screenshots && screenshots.game != nil, onClick: onSortClick)
                }
            }
            .frame(minHeight: 60)
            .padding(.trailing, 4)
            .padding(.top, 12)
        }
        if let hidden {
            EmptyState(
                icon: .lock,
                title: hidden,
                message: filter == .screenshots ? String(localized: "The owner chose who can see their screenshots.", bundle: #bundle) : String(localized: "The owner chose who can see their souvenirs.", bundle: #bundle)
            )
        } else {
            Color.clear.frame(height: 12)
            GalleryGrid(items: items, grouped: filter == .souvenirs && groupByGame, onItemClick: onItemClick)
            footer(showsSouvenirs: showsSouvenirs, showsScreenshots: showsScreenshots)
        }
    }

    /// Why the owner's pictures don't show, if they don't. Your own always show.
    private func hiddenTitle(showsScreenshots: Bool) -> String? {
        let souvenirsHidden = isSelf ? nil : souvenirs.hidden
        switch filter {
        case .souvenirs:
            return souvenirsHidden.map(souvenirsHiddenTitle)
        case .screenshots:
            return screenshots.hidden.map(screenshotsHiddenTitle)
        case .all:
            guard let souvenirsHidden, !showsScreenshots || screenshots.hidden != nil else { return nil }
            return souvenirsHiddenTitle(souvenirsHidden)
        }
    }

    @ViewBuilder
    private func footer(showsSouvenirs: Bool, showsScreenshots: Bool) -> some View {
        let loading = (showsSouvenirs && souvenirs.loading) || (showsScreenshots && screenshots.loading)
        let more = (showsSouvenirs && souvenirs.nextSkip != nil) || (showsScreenshots && screenshots.nextCursor != nil)
        if loading {
            ProgressView()
                .tint(HydraColors.muted)
                .frame(maxWidth: .infinity)
                .padding(24)
        } else if showsScreenshots && screenshots.failed {
            EmptyState(icon: .wifiOff, title: String(localized: "Could not load screenshots", bundle: #bundle), message: String(localized: "Check your connection and try again.", bundle: #bundle)) {
                Button(action: onRetryScreenshots) { Label(String(localized: "Retry", bundle: #bundle), hydraIcon: .sync) }
                    .hydraButton(.outline, size: .regular)
            }
        } else if items.isEmpty && !more, let empty = emptyCopy {
            EmptyState(icon: empty.icon, title: empty.title, message: empty.message)
        }
    }

    private var emptyCopy: (icon: HydraIcon, title: String, message: String)? {
        switch filter {
        case .souvenirs:
            guard souvenirs.sort == .recent else { return nil }
            if isSelf {
                return (.trophy, String(localized: "You don't have any souvenirs yet", bundle: #bundle), String(localized: "Play games and unlock achievements. Your souvenirs will appear here.", bundle: #bundle))
            }
            if isRemote {
                return (.trophy, String(localized: "No souvenirs to show", bundle: #bundle), String(localized: "Souvenirs are only visible to friends or when shared publicly.", bundle: #bundle))
            }
            return (.trophy, String(localized: "This user doesn't have any souvenirs yet", bundle: #bundle), String(localized: "Their souvenirs will appear here after they unlock achievements.", bundle: #bundle))
        case .screenshots:
            guard screenshots.loaded else { return nil }
            if screenshots.game != nil {
                return (.image, String(localized: "No screenshots for this game", bundle: #bundle), String(localized: "Pick another game or show all games.", bundle: #bundle))
            }
            return (
                .image,
                String(localized: "No screenshots yet", bundle: #bundle),
                isSelf ? String(localized: "Take screenshots while playing in Hydra on your PC. You can review each one before it's published.", bundle: #bundle) : String(localized: "This user hasn't shared any screenshots yet.", bundle: #bundle)
            )
        case .all:
            guard screenshots.loaded else { return nil }
            return (.image, String(localized: "Nothing in the gallery yet", bundle: #bundle), isSelf ? String(localized: "Your souvenirs and screenshots will show up here.", bundle: #bundle) : String(localized: "Their souvenirs and screenshots will show up here.", bundle: #bundle))
        }
    }
}

private func souvenirsHiddenTitle(_ hidden: SouvenirsHidden) -> String {
    hidden == .friendsOnly ? String(localized: "Only friends can see these souvenirs", bundle: #bundle) : String(localized: "These souvenirs are private", bundle: #bundle)
}

private func screenshotsHiddenTitle(_ hidden: ScreenshotsHidden) -> String {
    hidden == .friendsOnly ? String(localized: "Only friends can see these screenshots", bundle: #bundle) : String(localized: "These screenshots are private", bundle: #bundle)
}

/// Three square tiles a row, 3 pt apart; grouped by game under a small header when asked.
private struct GalleryGrid: View {
    let items: [GalleryItem]
    let grouped: Bool
    let onItemClick: @MainActor (GalleryItem) -> Void

    var body: some View {
        if grouped {
            ForEach(groups, id: \.gameId) { group in
                GroupHeader(souvenir: group.items.first?.souvenirValue, count: group.items.count)
                rows(group.items)
            }
        } else {
            rows(items)
        }
    }

    private func rows(_ items: [GalleryItem]) -> some View {
        ForEach(items.chunked(galleryColumns), id: \.first?.key) { row in
            HStack(spacing: galleryGap) {
                ForEach(row) { item in
                    GalleryTile(item: item) { onItemClick(item) }
                }
                ForEach(0..<(galleryColumns - row.count), id: \.self) { _ in
                    Color.clear.frame(maxWidth: .infinity)
                }
            }
            .padding(.bottom, galleryGap)
        }
    }

    private var groups: [(gameId: String, items: [GalleryItem])] {
        var order: [String] = []
        var byGame: [String: [GalleryItem]] = [:]
        for item in items {
            let id = item.souvenirValue?.game.id ?? ""
            if byGame[id] == nil { order.append(id) }
            byGame[id, default: []].append(item)
        }
        return order.map { ($0, byGame[$0] ?? []) }
    }
}

private struct GroupHeader: View {
    let souvenir: Souvenir?
    let count: Int

    var body: some View {
        HStack(spacing: 8) {
            RemoteImage(souvenir?.gameIconUrl ?? souvenir?.game.coverUrl)
                .frame(width: 20, height: 20)
                .clipShape(.rect(cornerRadius: HydraRadius.extraSmall))
                .accessibilityHidden(true)
            Text(souvenir?.game.title ?? "")
                .font(HydraFont.titleSmall)
                .foregroundStyle(HydraColors.muted)
                .lineLimit(1)
            CountBadge(count, fill: HydraColors.indicator, ink: HydraColors.body)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }
}

/// A square thumbnail: a souvenir's tier border and trophy, a screenshot's visibility badge, and
/// the mature or spoiler cover.
private struct GalleryTile: View {
    let item: GalleryItem
    let onClick: @MainActor () -> Void
    @Environment(\.displayPreferences) private var display

    var body: some View {
        let souvenir = item.souvenirValue
        let screenshot = item.screenshotValue
        let covered = (souvenir?.isAdultOnly == true && !display.disableMatureContentAlert) || screenshot?.isSpoiler == true
        let label = souvenir?.achievementName ?? screenshot.map(screenshotGameTitle) ?? ""
        Button(action: onClick) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    RemoteImage(item.thumbnailUrl, placeholderColor: HydraColors.surfaceLow)
                        .matureCover(covered, radius: 12, dim: 0.45)
                }
                .clipped()
                .overlay {
                    if let tier = souvenir.flatMap(tierColors) {
                        Rectangle().strokeBorder(tier.border, lineWidth: 2)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if let souvenir { TrophyPill(color: tierColors(souvenir)?.ink ?? HydraColors.muted) }
                }
                .overlay(alignment: .topTrailing) {
                    if let screenshot { ScreenshotVisibilityBadge(screenshot: screenshot).padding(6) }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityLabel(label)
    }

    private func tierColors(_ souvenir: Souvenir) -> (border: Color, ink: Color)? {
        if souvenir.isPlatinum { return (HydraColors.platinumBorder, HydraColors.platinum) }
        if souvenir.isRare { return (HydraColors.rareBorder, HydraColors.rare) }
        return nil
    }
}

private struct TrophyPill: View {
    let color: Color

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.small, style: .continuous)
        HydraIconImage(.trophy, size: 12)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 5)
            .frame(height: 22)
            .background(HydraColors.overlayPill, in: shape)
            .overlay(shape.strokeBorder(HydraColors.borderStrong, lineWidth: 1))
            .padding(6)
            .accessibilityHidden(true)
    }
}

/// A notice over your own souvenirs: the limit, or who can see them (dismissable).
private struct SouvenirNotice: View {
    let icon: HydraIcon
    let title: String
    let message: String
    var onDismiss: (@MainActor () -> Void)?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        HStack(alignment: .top, spacing: 12) {
            HydraIconImage(icon, size: 18)
                .foregroundStyle(HydraColors.muted)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(HydraFont.titleSmall).foregroundStyle(HydraColors.muted)
                Text(message).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let onDismiss {
                Button(action: onDismiss) { Label(String(localized: "Dismiss privacy notice", bundle: #bundle), hydraIcon: .close) }
                    .labelStyle(.iconOnly)
                    .hydraIconButton(.plain, tint: HydraColors.secondary)
                    .offset(y: -10)
            }
        }
        .padding(.leading, 12)
        .padding(.vertical, 12)
        .padding(.trailing, onDismiss == nil ? 12 : 0)
        .background(HydraColors.surfaceLow, in: shape)
        .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.top, 16)
    }
}

extension GalleryItem {
    var souvenirValue: Souvenir? {
        if case let .souvenir(souvenir) = self { souvenir } else { nil }
    }

    var screenshotValue: Screenshot? {
        if case let .screenshot(screenshot) = self { screenshot } else { nil }
    }
}

#Preview("Gallery") {
    let souvenirs = ProfileSouvenirsState(souvenirs: [FakeProfileRepository.sampleSouvenir], total: 1)
    let screenshots = ProfileScreenshotsState(screenshots: FakeData.screenshots, total: FakeData.screenshots.count, loaded: true)
    ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
            ProfileGalleryTab(
                filter: .all,
                showFilters: true,
                souvenirs: souvenirs,
                souvenirNotice: .friendsOnly,
                screenshots: screenshots,
                items: galleryItems(filter: .all, souvenirs: souvenirs, screenshots: screenshots, groupByGame: false),
                isSelf: true,
                isRemote: false,
                groupByGame: false,
                onFilter: { _ in },
                onSortClick: {},
                onItemClick: { _ in },
                onRetryScreenshots: {},
                onDismissNotice: {}
            )
        }
    }
    .background(HydraColors.background)
    .preferredColorScheme(.dark)
}
