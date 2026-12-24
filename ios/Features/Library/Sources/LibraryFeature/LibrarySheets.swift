import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

private let chevron = Image(systemName: HydraIcon.chevronRight.symbol)

/// The desktop's game context menu, minus what only works on the PC it runs on (play, shortcuts,
/// folders, files): Collection, Pin, Hide, Customize and Properties, Remove from library.
struct GameActionsSheet: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let game: LibraryGame
    let collections: [GameCollection]
    let dismiss: SheetDismiss
    let onOpenGame: (() -> Void)?
    let onCollection: () -> Void
    let onTogglePin: () -> Void
    let onToggleHiddenFromOthers: () -> Void
    let onMoveToHidden: () -> Void
    let onProperties: () -> Void
    let onRemove: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            HydraDivider(color: HydraColors.border).padding(.bottom, 6)
            if game.hasSteamImport && game.hasEpicImport {
                StoreCopies(game: game)
                HydraDivider(color: HydraColors.border).padding(.vertical, 6)
            }
            // At accessibility sizes the membership summary would squeeze "Collection" into
            // hyphenated pieces; it moves to VoiceOver's value there.
            let membership = membershipSummary
            let showsMembership = !membership.isEmpty && !typeSize.isAccessibilitySize
            SheetActionItem(String(localized: "Collection", bundle: #bundle), systemImage: HydraIcon.folder.symbol, action: { dismiss(onCollection) }) {
                HStack(spacing: 6) {
                    if showsMembership {
                        Text(membership).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary).lineLimit(1)
                    }
                    chevron.font(.footnote).foregroundStyle(HydraColors.secondary)
                }
                .frame(maxWidth: showsMembership ? 160 : nil, alignment: .trailing)
            }
            .accessibilityValue(showsMembership ? "" : membership)
            SheetActionItem(game.isPinned ? String(localized: "Unpin game", bundle: #bundle) : String(localized: "Pin game", bundle: #bundle), systemImage: HydraIcon.pin.symbol) { dismiss(onTogglePin) }
            SheetActionItem(
                game.isHiddenFromOthers ? String(localized: "Show to others", bundle: #bundle) : String(localized: "Hide from others", bundle: #bundle),
                systemImage: (game.isHiddenFromOthers ? HydraIcon.eye : HydraIcon.eyeOff).symbol
            ) { dismiss(onToggleHiddenFromOthers) }
            SheetActionItem(String(localized: "Move to Hidden games", bundle: #bundle), systemImage: HydraIcon.lock.symbol) { dismiss(onMoveToHidden) }
            // Customize and Properties open the same page, as on Android.
            SheetActionItem(String(localized: "Customize", bundle: #bundle), systemImage: HydraIcon.palette.symbol) { dismiss(onProperties) }
            SheetActionItem(String(localized: "Properties", bundle: #bundle), systemImage: HydraIcon.pencil.symbol, action: { dismiss(onProperties) }) {
                chevron.font(.footnote).foregroundStyle(HydraColors.secondary)
            }
            HydraDivider(color: HydraColors.border).padding(.vertical, 6)
            SheetActionItem(String(localized: "Remove from library", bundle: #bundle), systemImage: HydraIcon.trash.symbol, destructive: true) { dismiss(onRemove) }
        }
        .padding(.bottom, 16)
        .fittedSheet()
    }

    @ViewBuilder
    private var header: some View {
        if let onOpenGame {
            Button { dismiss(onOpenGame) } label: { headerRow }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(String(localized: "Open game page for \(game.game.title)", bundle: #bundle))
        } else {
            headerRow
        }
    }

    private var headerRow: some View {
        HStack(spacing: 14) {
            GameCover(url: game.game.coverUrl, width: 44, classic: game.hasClassicCover)
            VStack(alignment: .leading, spacing: 2) {
                Text(game.game.title)
                    .font(.system(.headline, weight: .semibold))
                    .foregroundStyle(HydraColors.muted)
                    .lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
                    .multilineTextAlignment(.leading)
                Text(gameMeta(game)).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if onOpenGame != nil { chevron.foregroundStyle(HydraColors.secondary) }
        }
        .padding(.leading, 24)
        .padding(.trailing, 20)
        .padding(.bottom, 16)
        .contentShape(.rect)
    }

    /// "Favorites, Road trip": what the game already belongs to.
    private var membershipSummary: String {
        var names: [String] = []
        if game.isFavorite { names.append(String(localized: "Favorites", bundle: #bundle)) }
        names += collections.filter { game.collectionIds.contains($0.id) }.map(\.name)
        return names.joined(separator: ", ")
    }
}

/// The game is in both your Steam and Epic libraries: one card, and the time each store reports.
private struct StoreCopies: View {
    let game: LibraryGame

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Overline(String(localized: "In your stores", bundle: #bundle))
            HStack(spacing: 8) {
                tile(.steamLibrary, String(localized: "Steam", bundle: #bundle), game.steamPlaytimeMinutes)
                tile(.epicLogo, String(localized: "Epic", bundle: #bundle), game.epicPlaytimeMinutes)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
    }

    private func tile(_ icon: HydraIcon, _ store: String, _ minutes: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return HStack(spacing: 10) {
            HydraIconImage(icon, size: 18).foregroundStyle(HydraColors.muted)
            VStack(alignment: .leading) {
                Text(store).font(HydraFont.labelLarge).foregroundStyle(HydraColors.muted)
                Text(formatPlaytime(minutes)).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(HydraColors.surfaceHigh, in: shape)
        .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

func gameMeta(_ game: LibraryGame) -> String {
    guard !(game.playtimeMinutes == 0 && game.lastPlayedAt == nil) else { return String(localized: "Not played yet", bundle: #bundle) }
    let played = String(localized: "\(formatPlaytime(game.playtimeMinutes)) played", bundle: #bundle)
    guard let lastPlayed = game.lastPlayedAt else { return played }
    let last = String(localized: "Last played \(formatRelativeTime(lastPlayed, inSentence: true))", bundle: #bundle)
    return "\(played) · \(last)"
}

/// The desktop's Collection submenu: Favorites first, then each collection. Toggling keeps the
/// sheet open; Create collection adds the game to the new one.
struct GameCollectionSheet: View {
    let game: LibraryGame
    let collections: [GameCollection]
    let dismiss: SheetDismiss
    let onToggleFavorite: () -> Void
    let onToggleCollection: (String) -> Void
    let onCreate: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            MembershipRow(
                icon: game.isFavorite ? .heartFilled : .heart,
                tint: game.isFavorite ? HydraColors.favorite : HydraColors.secondary,
                label: String(localized: "Favorites", bundle: #bundle),
                checked: game.isFavorite,
                onToggle: onToggleFavorite
            )
            ForEach(collections, id: \.id) { collection in
                let member = game.collectionIds.contains(collection.id)
                MembershipRow(
                    icon: member ? .folderFilled : .folder,
                    tint: member ? HydraColors.muted : HydraColors.secondary,
                    label: collection.name,
                    checked: member,
                    onToggle: { onToggleCollection(collection.id) }
                )
            }
        }
        .fittedSheet {
            SheetTitle(String(localized: "Collection", bundle: #bundle), subtitle: game.game.title)
        } footer: {
            VStack(spacing: 0) {
                HydraDivider(color: HydraColors.border).padding(.vertical, 6)
                SheetActionItem(String(localized: "Create collection", bundle: #bundle), systemImage: HydraIcon.plus.symbol) { dismiss(onCreate) }
                Button { dismiss {} } label: { Text("Done", bundle: #bundle).frame(maxWidth: .infinity) }
                    .hydraButton(.primary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
            }
            .padding(.bottom, 8)
        }
    }
}

private struct MembershipRow: View {
    let icon: HydraIcon
    let tint: Color
    let label: String
    let checked: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 14) {
                HydraIconImage(icon, size: 20).foregroundStyle(tint)
                Text(label).font(HydraFont.body).foregroundStyle(HydraColors.body).frame(maxWidth: .infinity, alignment: .leading)
                if checked {
                    Image(systemName: HydraIcon.check.symbol).font(.body.weight(.semibold)).foregroundStyle(HydraColors.muted)
                }
            }
            .padding(.horizontal, 24)
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(checked ? [.isSelected, .isToggle] : [.isToggle])
    }
}

/// Sort, view, collection and console filters in one sheet. Every pick applies at once, so the
/// grid behind and the Show button's count follow along; long-press a collection to rename or
/// delete it.
struct SortFilterSheet: View {
    let state: LibraryUiState
    let model: LibraryViewModel
    let dismiss: SheetDismiss
    let onCollectionOptions: (GameCollection) -> Void
    let onCreateCollection: () -> Void
    let onHiddenGames: () -> Void
    let onReorder: () -> Void

    var body: some View {
        let canReset = state.sort != .titleAsc || !state.favoritesFirst || state.sheetFiltersActive
        VStack(alignment: .leading, spacing: 16) {
            sortSection
            viewModeSection
            collectionsSection
            if state.showSources { sourcesSection }
            if state.showConsoles { consolesSection }
        }
        .padding(.horizontal, 24)
        .fittedSheet {
            SheetTitle(String(localized: "Sort & filter", bundle: #bundle)) {
                if canReset { Button(String(localized: "Reset", bundle: #bundle), action: model.resetSortAndFilters).hydraButton(.text) }
            }
        } footer: {
            VStack(spacing: 0) {
                HydraDivider(color: HydraColors.border).padding(.top, 12)
                let count = state.games.count
                Button { dismiss {} } label: {
                    Text("Show \(count) games", bundle: #bundle).frame(maxWidth: .infinity)
                }
                .hydraButton(.primary)
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 8)
            }
        }
    }

    private var sortSection: some View {
        let customCollection = state.collectionFilter.customID != nil
        return SheetSection(String(localized: "Sort by", bundle: #bundle)) {
            ForEach(LibrarySort.allCases.filter { $0 != .custom || customCollection }, id: \.self) { sort in
                SheetChip(sort.label, selected: sort == state.sort) { model.onSortSelect(sort) }
            }
            if customCollection {
                SheetChip(String(localized: "Reorder games", bundle: #bundle), selected: false, onClick: { dismiss(onReorder) }, icon: .gripVertical)
            }
        } footer: {
            if state.sort != .custom {
                HydraSwitch(String(localized: "Favorites first", bundle: #bundle), isOn: Binding(
                    get: { state.favoritesFirst },
                    set: { _ in model.onFavoritesFirstToggle() }
                ))
                .frame(minHeight: 48)
            }
        }
    }

    private var viewModeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Overline(String(localized: "View mode", bundle: #bundle))
            HydraSegmented(
                LibraryViewMode.allCases,
                selection: Binding(get: { state.viewMode }, set: model.onViewModeSelect),
                label: \.label,
                systemImage: { mode in
                    switch mode {
                    case .compact: HydraIcon.square.symbol
                    case .grid: HydraIcon.grid.symbol
                    case .large: HydraIcon.rows.symbol
                    }
                }
            )
        }
    }

    private var collectionsSection: some View {
        let selected = state.collectionFilter
        return SheetSection(String(localized: "Collections", bundle: #bundle)) {
            SheetChip(String(localized: "All games", bundle: #bundle), selected: selected == .all) { model.onCollectionSelect(.all) }
            SheetChip(
                String(localized: "Favorites", bundle: #bundle),
                selected: selected == .favorites,
                onClick: { model.onCollectionSelect(.favorites) },
                icon: selected == .favorites ? .heartFilled : .heart
            )
            ForEach(state.collections, id: \.id) { collection in
                let filter = CollectionFilter.custom(id: collection.id, name: collection.name)
                let isSelected = selected == filter
                SheetChip(
                    collection.name,
                    selected: isSelected,
                    onClick: { model.onCollectionSelect(filter) },
                    icon: isSelected ? .folderFilled : .folder,
                    onLongClick: { dismiss { onCollectionOptions(collection) } },
                    onLongClickLabel: String(localized: "Options for \(collection.name)", bundle: #bundle)
                )
            }
            SheetChip(String(localized: "Hidden games", bundle: #bundle), selected: false, onClick: { dismiss(onHiddenGames) }, icon: .lock)
        } action: {
            Button { dismiss(onCreateCollection) } label: { Label(String(localized: "New", bundle: #bundle), hydraIcon: .plus) }
                .hydraButton(.text, size: .small)
                .accessibilityLabel(String(localized: "New collection", bundle: #bundle))
        }
    }

    private var sourcesSection: some View {
        SheetSection(String(localized: "Libraries", bundle: #bundle)) {
            SheetChip(String(localized: "All Libraries", bundle: #bundle), selected: state.sources.isEmpty, onClick: { model.onSourcesChange([]) }, icon: .layers, role: .checkbox)
            ForEach(LibrarySource.allCases, id: \.self) { source in
                SheetChip(
                    source.label,
                    selected: state.sources.contains(source),
                    onClick: {
                        var sources = state.sources
                        if sources.contains(source) { sources.remove(source) } else { sources.insert(source) }
                        model.onSourcesChange(sources)
                    },
                    icon: source == .steam ? .steamLibrary : .epicLogo,
                    role: .checkbox
                )
            }
        }
    }

    /// The desktop's multi-select: unticking the last console means all of them.
    private var consolesSection: some View {
        SheetSection(String(localized: "Consoles", bundle: #bundle)) {
            SheetChip(String(localized: "All Consoles", bundle: #bundle), selected: state.consoles.isEmpty, onClick: { model.onConsolesChange([]) }, role: .checkbox)
            ForEach(state.availableConsoles, id: \.self) { console in
                SheetChip(
                    classicsBadgeLabel(platform: console) ?? console,
                    selected: state.consoles.contains(console),
                    onClick: {
                        var consoles = state.consoles
                        if consoles.contains(console) { consoles.remove(console) } else { consoles.insert(console) }
                        model.onConsolesChange(consoles)
                    },
                    spokenLabel: console,
                    role: .checkbox
                )
            }
        }
    }
}

/// Right-click on a desktop collection: Rename, Reorder, Reset custom order, Delete.
struct CollectionOptionsSheet: View {
    let collection: GameCollection
    let gameCount: Int
    let hasCustomOrder: Bool
    let dismiss: SheetDismiss
    let onRename: () -> Void
    let onReorder: () -> Void
    let onResetOrder: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                HydraIconImage(.folderFilled, size: 22)
                    .foregroundStyle(HydraColors.muted)
                    .frame(width: 48, height: 48)
                    .background(HydraColors.surfaceHigh, in: .hydraRounded(HydraRadius.medium))
                VStack(alignment: .leading) {
                    Text(collection.name).font(.system(.headline, weight: .semibold)).foregroundStyle(HydraColors.muted).lineLimit(2)
                    Text("\(gameCount) games", bundle: #bundle).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            HydraDivider(color: HydraColors.border).padding(.bottom, 6)
            SheetActionItem(String(localized: "Rename collection", bundle: #bundle), systemImage: HydraIcon.pencil.symbol) { dismiss(onRename) }
            if gameCount > 1 {
                SheetActionItem(String(localized: "Reorder games", bundle: #bundle), systemImage: HydraIcon.gripVertical.symbol) { dismiss(onReorder) }
            }
            if hasCustomOrder {
                SheetActionItem(String(localized: "Reset custom order", bundle: #bundle), systemImage: HydraIcon.sync.symbol) { dismiss(onResetOrder) }
            }
            SheetActionItem(String(localized: "Delete collection", bundle: #bundle), systemImage: HydraIcon.trash.symbol, destructive: true) { dismiss(onDelete) }
        }
        .padding(.bottom, 16)
        .fittedSheet()
    }
}

// MARK: - Previews

@MainActor private func previewGame(_ game: LibraryGame) -> some View {
    GameActionsSheet(
        game: game, collections: FakeData.collections, dismiss: { $0() },
        onOpenGame: {}, onCollection: {}, onTogglePin: {}, onToggleHiddenFromOthers: {},
        onMoveToHidden: {}, onProperties: {}, onRemove: {}
    )
    .background(HydraColors.background)
    .preferredColorScheme(.dark)
}

#Preview("Game actions") {
    previewGame(FakeData.libraryGames[0])
}

#Preview("Game actions, both stores") {
    var game = FakeData.libraryGames[0]
    game.hasSteamImport = true
    game.hasEpicImport = true
    game.steamPlaytimeMinutes = 3_000
    game.epicPlaytimeMinutes = 600
    return previewGame(game)
}

#Preview("Collection") {
    GameCollectionSheet(
        game: FakeData.libraryGames[0], collections: FakeData.collections, dismiss: { $0() },
        onToggleFavorite: {}, onToggleCollection: { _ in }, onCreate: {}
    )
    .background(HydraColors.background)
    .preferredColorScheme(.dark)
}

#Preview("Collection options") {
    CollectionOptionsSheet(
        collection: FakeData.collections[0], gameCount: 2, hasCustomOrder: true, dismiss: { $0() },
        onRename: {}, onReorder: {}, onResetOrder: {}, onDelete: {}
    )
    .background(HydraColors.background)
    .preferredColorScheme(.dark)
}
