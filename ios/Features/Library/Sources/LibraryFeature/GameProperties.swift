import PhotosUI
import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// A library game's Properties: artwork (SteamGridDB picks, uploads, reset) and the danger zone.
/// Pushed onto the Library tab's stack; Android overlays it on the tab.
struct GamePropertiesPage: View {
    let gameId: String
    let model: LibraryViewModel
    @Bindable var nav: LibraryNav
    @State private var properties: GamePropertiesViewModel
    @Environment(\.toast) private var toast

    init(gameId: String, model: LibraryViewModel, nav: LibraryNav, dependencies: HydraDependencies) {
        self.gameId = gameId
        self.model = model
        self.nav = nav
        _properties = State(initialValue: GamePropertiesViewModel(library: dependencies.library, profile: dependencies.profile))
    }

    var body: some View {
        Group {
            if let game = model.gameFor(gameId) {
                PropertiesContent(game: game, model: properties, nav: nav)
                    .navigationTitle(String(localized: "Properties", bundle: #bundle))
                    .navigationSubtitle(game.game.title)
            } else {
                Color.clear
            }
        }
        .background(HydraColors.background)
        .navigationBarTitleDisplayMode(.inline)
        .libraryPresentations(model: model, nav: nav, active: nav.properties != nil)
        // Removed, or moved to Hidden games, from anywhere: the page has nothing left to show.
        .onChange(of: model.gameFor(gameId) == nil) { _, gone in
            if gone && nav.properties == gameId { nav.properties = nil }
        }
        .task { await properties.start() }
        .task { await model.start() }
        .onChange(of: properties.messages, initial: true) {
            for message in properties.takeMessages() { toast(Toast(message.text, style: message.style)) }
        }
    }
}

struct PropertiesContent: View {
    let game: LibraryGame
    let model: GamePropertiesViewModel
    let nav: LibraryNav

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SectionTitle(title: String(localized: "Artwork", bundle: #bundle))
                ArtworkSection(game: game, model: model)
                Color.clear.frame(height: 4)
                dangerZone
            }
            .padding(16)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
    }

    private var dangerZone: some View {
        let id = game.game.id
        return VStack(alignment: .leading, spacing: 16) {
            SectionTitle(title: String(localized: "Danger zone", bundle: #bundle), description: String(localized: "Actions that delete or change this game's data.", bundle: #bundle))
            VStack(spacing: 0) {
                DangerRow(
                    label: String(localized: "Playtime", bundle: #bundle),
                    description: String(localized: "You played for \(libraryPlaytime(game.playtimeMinutes, short: false)). Adjust it if it's wrong.", bundle: #bundle),
                    action: String(localized: "Change", bundle: #bundle), tone: HydraColors.warning, first: true
                ) { nav.sheet = .updatePlaytime(id) }
                DangerRow(
                    label: String(localized: "Reset playtime", bundle: #bundle), description: String(localized: "Sets Hydra's recorded playtime back to zero.", bundle: #bundle), action: String(localized: "library_danger_reset", defaultValue: "Reset", bundle: #bundle)
                ) { nav.sheet = .resetPlaytime(id) }
                DangerRow(
                    label: String(localized: "Achievements", bundle: #bundle), description: String(localized: "Removes the achievements unlocked in this game.", bundle: #bundle), action: String(localized: "library_danger_reset", defaultValue: "Reset", bundle: #bundle)
                ) { nav.sheet = .resetAchievements(id) }
                DangerRow(
                    label: String(localized: "Library", bundle: #bundle), description: String(localized: "Removes the game from your library.", bundle: #bundle), action: String(localized: "Remove", bundle: #bundle)
                ) { nav.alert = .removeGame(id) }
            }
        }
    }
}

private struct SectionTitle: View {
    let title: String
    var description: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(HydraFont.titleMedium).foregroundStyle(HydraColors.muted).accessibilityAddTraits(.isHeader)
            if let description {
                Text(description).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
            }
        }
    }
}

private struct DangerRow: View {
    let label: String
    let description: String
    let action: String
    var tone = HydraColors.errorText
    var first = false
    let onClick: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if !first { HydraDivider() }
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).font(HydraFont.titleSmall).foregroundStyle(HydraColors.muted)
                    Text(description).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button(action, action: onClick)
                    .hydraButton(tone == HydraColors.warning ? .outline(accent: tone) : .danger, size: .small)
            }
            .padding(.vertical, 12)
        }
    }
}

// MARK: - Artwork

extension ArtworkKind {
    var label: String {
        switch self {
        case .cover: String(localized: "Cover", bundle: #bundle)
        case .hero: String(localized: "Library Hero", bundle: #bundle)
        case .logo: String(localized: "Logo", bundle: #bundle)
        case .icon: String(localized: "Icon", bundle: #bundle)
        }
    }

    var resolution: String {
        switch self {
        case .cover: String(localized: "Recommended resolution: 600x900px", bundle: #bundle)
        case .hero: String(localized: "Recommended resolution: 1920x620px", bundle: #bundle)
        case .logo: String(localized: "Recommended resolution: 640x360px", bundle: #bundle)
        case .icon: String(localized: "Recommended resolution: 256x256px", bundle: #bundle)
        }
    }

    var gridColumns: Int {
        switch self {
        case .cover: 3
        case .hero, .logo: 2
        case .icon: 4
        }
    }

    var ratio: CGFloat {
        switch self {
        case .cover: 2.0 / 3.0
        case .hero: 1920.0 / 620.0
        case .logo: 16.0 / 9.0
        case .icon: 1
        }
    }
}

struct ArtworkPreview: View {
    static let slot = CGSize(width: 98, height: 147)
    private static let iconSide: CGFloat = 72

    let kind: ArtworkKind
    let url: String?
    let classicCover: Bool
    let busy: Bool

    var body: some View {
        ZStack {
            if kind == .cover && classicCover {
                GameCover(url: url ?? "", width: Self.slot.width, cornerRadius: HydraRadius.extraSmall, classic: true)
            } else {
                artwork
            }
            if busy { ProgressView().tint(HydraColors.muted) }
        }
        .accessibilityHidden(true)
    }

    private var artwork: some View {
        let shape = RoundedRectangle(cornerRadius: kind == .icon ? HydraRadius.large : HydraRadius.extraSmall, style: .continuous)
        let side = kind == .icon ? Self.iconSide : nil
        return RemoteImage(url, contentMode: kind == .logo ? .fit : .fill, placeholderColor: kind == .logo ? .clear : HydraColors.surfaceHigh)
            .aspectRatio(kind.ratio, contentMode: .fit)
            .frame(width: side, height: side)
            .clipShape(shape)
            .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
    }
}

@MainActor private struct ArtworkSection: View {
    let game: LibraryGame
    let model: GamePropertiesViewModel
    @State private var kind = ArtworkKind.cover
    @State private var showAll = false
    @State private var picked: PhotosPickerItem?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let custom = game.customArtwork[kind]
        let current = custom ?? game.defaultArtwork[kind]
        let canSave = model.canSaveArtwork
        let busy = model.isBusy
        let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        let preview = ArtworkPreview(kind: kind, url: current, classicCover: game.hasClassicCover, busy: busy)
        let slot = ArtworkPreview.slot

        VStack(alignment: .leading, spacing: 16) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ArtworkKind.allCases, id: \.self) { each in
                        HydraChip(each.label, isSelected: each == kind) {
                            kind = each
                            showAll = false
                        }
                    }
                }
            }
            .scrollClipDisabled()

            Group {
                if kind == .hero {
                    VStack(alignment: .leading, spacing: 14) {
                        preview
                        details(custom: custom != nil, canBrowse: canSave && !busy)
                    }
                } else if typeSize.isAccessibilitySize {
                    // The text beside a 98 pt slot breaks mid-word at these sizes; stack it.
                    VStack(alignment: .leading, spacing: 14) {
                        preview.frame(width: slot.width, height: slot.height)
                        details(custom: custom != nil, canBrowse: canSave && !busy)
                    }
                } else {
                    HStack(alignment: .top, spacing: 16) {
                        // Android's fixed 98 x 147 slot for every kind but the hero, so the card
                        // keeps its size as kinds switch and the text beside it never squeezes.
                        preview.frame(width: slot.width, height: slot.height)
                        details(custom: custom != nil, canBrowse: canSave && !busy)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HydraColors.surfaceLow, in: shape)
            .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))

            if !canSave {
                CloudNote(String(localized: "Saving custom artwork to your account needs Hydra Cloud.", bundle: #bundle))
            }

            steamGridDB(custom: custom, canSave: canSave && !busy)
        }
        .onChange(of: kind, initial: true) { model.load(gameId: game.game.id, kind: kind) }
        .onChange(of: picked) { upload() }
        #if DEBUG
        .task { if let debugKind = LibraryDebug.artworkKind { kind = debugKind } }
        #endif
    }

    private func details(custom: Bool, canBrowse: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(kind.label).font(HydraFont.titleSmall).foregroundStyle(HydraColors.muted)
                if custom {
                    StatusBadge(String(localized: "library_artwork_custom", defaultValue: "Custom", bundle: #bundle), tone: HydraColors.brandTeal)
                } else {
                    StatusBadge(String(localized: "Default", bundle: #bundle), tone: HydraColors.secondary)
                }
            }
            Text(kind.resolution).font(HydraFont.labelSmall).foregroundStyle(HydraColors.secondary).padding(.top, 4)
            Spacer(minLength: 12)
            VStack(spacing: 8) {
                PhotosPicker(selection: $picked, matching: .images) {
                    Label(String(localized: "Browse", bundle: #bundle), systemImage: "photo").frame(maxWidth: .infinity)
                }
                .hydraButton(.outline, size: .regular)
                .disabled(!canBrowse)
                Button { Task { await model.reset(gameId: game.game.id, kind: kind) } } label: {
                    Text("Use default", bundle: #bundle).frame(maxWidth: .infinity)
                }
                .hydraButton(.outline, size: .regular)
                .disabled(!(canBrowse && custom))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Uploads the picked image, typed by its own bytes (`artworkUpload`).
    private func upload() {
        guard let item = picked else { return }
        picked = nil
        let target = kind
        let gameId = game.game.id
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let body = await Task.detached(priority: .userInitiated, operation: { artworkUpload(data) }).value else {
                model.reportUploadFailed()
                return
            }
            await model.upload(gameId: gameId, kind: target, bytes: body.bytes, mimeType: body.mimeType)
        }
    }

    private func steamGridDB(custom: String?, canSave: Bool) -> some View {
        let state = model.options[kind]
        let columns = kind.gridColumns
        var loaded: [ArtworkOption] = []
        if case let .loaded(options)? = state { loaded = options }
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Overline(String(localized: "SteamGridDB", bundle: #bundle)).frame(maxWidth: .infinity, alignment: .leading)
                Button { model.load(gameId: game.game.id, kind: kind, refresh: true) } label: {
                    Label(String(localized: "Refresh", bundle: #bundle), hydraIcon: .sync).labelStyle(.iconOnly)
                }
                .hydraIconButton(.plain)
                if loaded.count > columns {
                    Button { showAll.toggle() } label: {
                        Label(showAll ? String(localized: "Show less", bundle: #bundle) : String(localized: "See all", bundle: #bundle), hydraIcon: showAll ? .chevronUp : .chevronRight)
                    }
                    .labelStyle(.trailingIcon)
                    .hydraButton(.text, size: .small)
                }
            }
            switch state {
            case let .loaded(options)? where options.isEmpty:
                Text("No SteamGridDB assets found for this game.", bundle: #bundle).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
            case let .loaded(options)?:
                ArtworkGrid(kind: kind, options: options, visible: showAll ? options.count : columns, selectedURL: custom, enabled: canSave) { option in
                    Task { await model.select(gameId: game.game.id, kind: kind, option: option) }
                }
            case .failed?:
                Text("Failed to load SteamGridDB assets", bundle: #bundle).font(HydraFont.bodySmall).foregroundStyle(HydraColors.errorText)
            case .loading?, nil:
                ProgressView().tint(HydraColors.body).frame(maxWidth: .infinity).padding(24)
            }
        }
    }
}

private struct ArtworkGrid: View {
    let kind: ArtworkKind
    let options: [ArtworkOption]
    let visible: Int
    let selectedURL: String?
    let enabled: Bool
    let onSelect: (ArtworkOption) -> Void

    var body: some View {
        let grid = Array(repeating: GridItem(.flexible(), spacing: 10), count: kind.gridColumns)
        LazyVGrid(columns: grid, spacing: 10) {
            ForEach(Array(options.prefix(visible).enumerated()), id: \.element.id) { index, option in
                cell(option, number: index + 1)
            }
        }
    }

    private func cell(_ option: ArtworkOption, number: Int) -> some View {
        let selected = option.url == selectedURL
        let shape = RoundedRectangle(cornerRadius: HydraRadius.small, style: .continuous)
        return Button { onSelect(option) } label: {
            Color.clear
                .aspectRatio(kind.ratio, contentMode: .fit)
                .background(kind == .logo ? HydraColors.surfaceHigh : HydraColors.surfaceLow)
                .overlay {
                    RemoteImage(option.thumbnailUrl, still: true, contentMode: kind == .logo ? .fit : .fill, placeholderColor: .clear)
                }
                .overlay(alignment: .topTrailing) {
                    if selected {
                        Image(systemName: HydraIcon.check.symbol)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(HydraColors.background)
                            .frame(width: 20, height: 20)
                            .background(HydraColors.muted, in: Circle())
                            .padding(5)
                    }
                }
                .clipShape(shape)
                .overlay(shape.strokeBorder(selected ? HydraColors.muted : HydraColors.border, lineWidth: 2))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(String(localized: "Artwork option \(number)", bundle: #bundle))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Previews


/// What a picked picture goes up as. The API takes PNG, JPEG, WebP or GIF; those go up as they
/// are, typed by their own first bytes. The picker's list of types can name a format the loaded
/// data isn't in (a RAW photo with a JPEG beside it loads as the RAW), so it isn't trusted.
/// Anything else (HEIC, RAW) is redrawn as a JPEG; nil when it can't be read at all.
func artworkUpload(_ data: Data) -> (bytes: Data, mimeType: String)? {
    let bytes = [UInt8](data.prefix(12))
    func starts(_ prefix: [UInt8]) -> Bool { bytes.starts(with: prefix) }
    if starts([0x89, 0x50, 0x4E, 0x47]) { return (data, "image/png") }
    if starts([0xFF, 0xD8, 0xFF]) { return (data, "image/jpeg") }
    if starts(Array("GIF8".utf8)) { return (data, "image/gif") }
    if starts(Array("RIFF".utf8)), bytes.count >= 12, Array(bytes[8..<12]) == Array("WEBP".utf8) { return (data, "image/webp") }
    guard let jpeg = UIImage(data: data)?.jpegData(compressionQuality: 0.92) else { return nil }
    return (jpeg, "image/jpeg")
}

#Preview("Properties") {
    let dependencies = HydraDependencies.fake()
    let model = LibraryViewModel(dependencies: dependencies)
    NavigationStack {
        GamePropertiesPage(gameId: FakeData.libraryGames[0].game.id, model: model, nav: LibraryNav(), dependencies: dependencies)
            .task { await model.start() }
    }
    .tint(HydraColors.muted)
    .preferredColorScheme(.dark)
}
