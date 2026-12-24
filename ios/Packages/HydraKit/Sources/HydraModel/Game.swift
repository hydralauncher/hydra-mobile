import Foundation

/// A game as known by the Hydra catalogue. `id` is `"<shop>:<objectId>"`, e.g. `"steam:1030300"`.
/// Catalogue lists only carry title, genres and artwork; details fill the rest.
public struct Game: Sendable, Hashable {
    public var id: String
    public var title: String
    public var coverUrl: String
    public var heroUrl: String?
    public var logoUrl: String?
    public var iconUrl: String?
    public var genres: [String]
    public var developer: String?
    public var publisher: String?
    public var releaseDate: String?
    public var releaseYear: Int?
    public var description: String?
    /// Europe's age rating; nil when the store lists none.
    public var pegi: PegiRating?
    /// LaunchBox console for classics, e.g. "Sony Playstation 2"; nil for PC games or when unknown.
    public var platform: String?
    public var hasRecompilation: Bool
    public var isAdultOnly: Bool

    public init(
        id: String,
        title: String,
        coverUrl: String,
        heroUrl: String? = nil,
        logoUrl: String? = nil,
        iconUrl: String? = nil,
        genres: [String] = [],
        developer: String? = nil,
        publisher: String? = nil,
        releaseDate: String? = nil,
        releaseYear: Int? = nil,
        description: String? = nil,
        pegi: PegiRating? = nil,
        platform: String? = nil,
        hasRecompilation: Bool = false,
        isAdultOnly: Bool = false
    ) {
        self.id = id
        self.title = title
        self.coverUrl = coverUrl
        self.heroUrl = heroUrl
        self.logoUrl = logoUrl
        self.iconUrl = iconUrl
        self.genres = genres
        self.developer = developer
        self.publisher = publisher
        self.releaseDate = releaseDate
        self.releaseYear = releaseYear
        self.description = description
        self.pegi = pegi
        self.platform = platform
        self.hasRecompilation = hasRecompilation
        self.isAdultOnly = isAdultOnly
    }

    /// Everything before the first `:`, or the whole id when there is none (Kotlin's `substringBefore`).
    public var shop: String {
        guard let colon = id.firstIndex(of: ":") else { return id }
        return String(id[..<colon])
    }

    /// Everything after the first `:`, or the whole id when there is none (Kotlin's `substringAfter`).
    public var objectId: String {
        guard let colon = id.firstIndex(of: ":") else { return id }
        return String(id[id.index(after: colon)...])
    }

    public var isClassic: Bool { Self.isClassic(id: id) }

    public static func isClassic(id: String) -> Bool {
        id.prefix { $0 != ":" } == LibraryGame.classicsShop
    }

    /// "Team Cherry · 2025", skipping whatever is unknown.
    public var byline: String {
        [developer, releaseYear.map(String.init)].compactMap { $0 }.joined(separator: " · ")
    }

    public static func id(shop: String, objectId: String) -> String { "\(shop):\(objectId)" }
}

/// A PEGI label, e.g. 16 with "Violence" and "In-Game Purchases".
public struct PegiRating: Sendable, Hashable {
    /// 3, 7, 12, 16 or 18.
    public var age: Int
    /// Content descriptors as the store lists them.
    public var descriptors: [String]

    public init(age: Int, descriptors: [String] = []) {
        self.age = age
        self.descriptors = descriptors
    }
}

public struct LibraryGame: Sendable, Hashable {
    public var game: Game
    /// Hydra, Steam and Epic playtime together, as the desktop shows it.
    public var playtimeMinutes: Int
    public var lastPlayedAt: Int64?
    public var achievementsUnlocked: Int
    public var achievementsTotal: Int
    public var isFavorite: Bool
    public var collectionIds: Set<String>
    public var collectionPositions: [String: Int]
    public var copyCollections: [String: Set<String>]
    public var isPinned: Bool
    public var isHiddenFromOthers: Bool
    /// LaunchBox console name for classics, e.g. "Sony Playstation 2"; nil for PC games.
    public var platform: String?
    /// Imported from the Steam library linked to the profile.
    public var hasSteamImport: Bool
    /// Imported from the Epic library linked to the profile.
    public var hasEpicImport: Bool
    /// The part of `playtimeMinutes` Steam reports; Hydra's own edits never touch it.
    public var steamPlaytimeMinutes: Int
    /// The part of `playtimeMinutes` Epic reports; Hydra's own edits never touch it.
    public var epicPlaytimeMinutes: Int
    public var hasManuallyUpdatedPlaytime: Bool
    /// The library entry's own id on Hydra's API; resetting achievements needs it.
    public var remoteId: String?
    /// Store artwork, shown when no custom artwork is set.
    public var defaultArtwork: LibraryArtwork
    public var customArtwork: LibraryArtwork
    /// Ids of every store copy this card stands for, `game`'s first. The Steam and Epic copies of
    /// one game share a card, as on desktop; edits that belong to the whole game reach them all.
    public var memberIds: [String]

    /// `memberIds` defaults to `[game.id]` when left nil (Kotlin's default refers to another parameter).
    public init(
        game: Game,
        playtimeMinutes: Int,
        lastPlayedAt: Int64?,
        achievementsUnlocked: Int,
        achievementsTotal: Int,
        isFavorite: Bool,
        collectionIds: Set<String>,
        collectionPositions: [String: Int] = [:],
        copyCollections: [String: Set<String>] = [:],
        isPinned: Bool = false,
        isHiddenFromOthers: Bool = false,
        platform: String? = nil,
        hasSteamImport: Bool = false,
        hasEpicImport: Bool = false,
        steamPlaytimeMinutes: Int = 0,
        epicPlaytimeMinutes: Int = 0,
        hasManuallyUpdatedPlaytime: Bool = false,
        remoteId: String? = nil,
        defaultArtwork: LibraryArtwork = LibraryArtwork(),
        customArtwork: LibraryArtwork = LibraryArtwork(),
        memberIds: [String]? = nil
    ) {
        self.game = game
        self.playtimeMinutes = playtimeMinutes
        self.lastPlayedAt = lastPlayedAt
        self.achievementsUnlocked = achievementsUnlocked
        self.achievementsTotal = achievementsTotal
        self.isFavorite = isFavorite
        self.collectionIds = collectionIds
        self.collectionPositions = collectionPositions
        self.copyCollections = copyCollections
        self.isPinned = isPinned
        self.isHiddenFromOthers = isHiddenFromOthers
        self.platform = platform
        self.hasSteamImport = hasSteamImport
        self.hasEpicImport = hasEpicImport
        self.steamPlaytimeMinutes = steamPlaytimeMinutes
        self.epicPlaytimeMinutes = epicPlaytimeMinutes
        self.hasManuallyUpdatedPlaytime = hasManuallyUpdatedPlaytime
        self.remoteId = remoteId
        self.defaultArtwork = defaultArtwork
        self.customArtwork = customArtwork
        self.memberIds = memberIds ?? [game.id]
    }

    public var achievementProgress: Double {
        achievementsTotal == 0 ? 0 : Double(achievementsUnlocked) / Double(achievementsTotal)
    }

    /// LaunchBox ROMs, the desktop's "Classics".
    public var isClassic: Bool { game.isClassic }

    /// Classics on PlayStation 3/4 earn trophies, not RetroAchievements.
    public var usesRetroAchievements: Bool {
        guard isClassic else { return false }
        guard let platform else { return true }
        return !platform.lowercased().contains(/playstation\s*[34]|\bps[34]\b/)
    }

    public var hydraPlaytimeMinutes: Int {
        max(playtimeMinutes - steamPlaytimeMinutes - epicPlaytimeMinutes, 0)
    }

    /// Playtime a store reports, which Hydra's own edits never change.
    public var importedPlaytimeMinutes: Int { steamPlaytimeMinutes + epicPlaytimeMinutes }

    /// True when `gameId` is this card or one of the store copies merged into it.
    public func includes(gameId: String) -> Bool {
        game.id == gameId || memberIds.contains(gameId)
    }

    public static let classicsShop = "launchbox"
    public static let epicShop = "epic"
}

/// Library artwork urls by kind; nil where none is set.
public struct LibraryArtwork: Sendable, Hashable {
    public var cover: String?
    public var hero: String?
    public var logo: String?
    public var icon: String?

    public init(cover: String? = nil, hero: String? = nil, logo: String? = nil, icon: String? = nil) {
        self.cover = cover
        self.hero = hero
        self.logo = logo
        self.icon = icon
    }

    public subscript(kind: ArtworkKind) -> String? {
        switch kind {
        case .cover: cover
        case .hero: hero
        case .logo: logo
        case .icon: icon
        }
    }

    public func with(kind: ArtworkKind, url: String?) -> LibraryArtwork {
        var copy = self
        switch kind {
        case .cover: copy.cover = url
        case .hero: copy.hero = url
        case .logo: copy.logo = url
        case .icon: copy.icon = url
        }
        return copy
    }
}

/// The artwork a library game can customize, in the desktop's order.
public enum ArtworkKind: String, Sendable, CaseIterable { case cover, hero, logo, icon }

/// A SteamGridDB image offered for an `ArtworkKind`.
public struct ArtworkOption: Sendable, Hashable {
    public var id: Int64
    public var url: String
    public var thumbnailUrl: String

    public init(id: Int64, url: String, thumbnailUrl: String) {
        self.id = id
        self.url = url
        self.thumbnailUrl = thumbnailUrl
    }
}

public struct GameCollection: Sendable, Hashable {
    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// How creating or renaming a collection went.
public enum CollectionResult: Sendable, Hashable {
    case saved(collection: GameCollection)
    case nameInUse
    case limitReached
    case failed
}

/// Library sort orders, in the desktop's order.
public enum LibrarySort: String, Sendable, CaseIterable {
    case titleAsc, recentlyPlayed, mostPlayed, achievements, titleDesc, custom
}

public enum CatalogueCategory: String, Sendable, CaseIterable {
    case hotNow, topOfTheWeek, gamesToBeat

    public var label: String {
        switch self {
        case .hotNow: String(localized: "Hot now", bundle: #bundle)
        case .topOfTheWeek: String(localized: "Top of the week", bundle: #bundle)
        case .gamesToBeat: String(localized: "Games to beat", bundle: #bundle)
        }
    }
}

/// The desktop catalogue's two modes: PC games, or LaunchBox classics.
public enum CatalogueMode: String, Sendable, CaseIterable { case modern, classics }

/// A catalogue row: a game plus whether the signed-in user already owns it.
public struct CatalogueEntry: Sendable, Hashable {
    public var game: Game
    public var inLibrary: Bool

    public init(game: Game, inLibrary: Bool) {
        self.game = game
        self.inLibrary = inLibrary
    }
}

/// The desktop catalogue's filter sections. Tags are Steam's; platforms are the classics' consoles.
public enum CatalogueFilter: String, Sendable, CaseIterable {
    case platforms, genres, tags, developers, publishers

    /// The sections `mode` offers, in the desktop sidebar's order.
    public static func of(mode: CatalogueMode) -> [CatalogueFilter] {
        switch mode {
        case .modern: [.genres, .tags, .developers, .publishers]
        case .classics: [.platforms, .genres, .developers, .publishers]
        }
    }
}

/// One choice in a filter: `value` is what the API filters on, `label` what the user reads.
public struct CatalogueFilterOption: Sendable, Hashable {
    public var value: String
    public var label: String

    public init(value: String, label: String) {
        self.value = value
        self.label = label
    }
}

/// The values picked in each filter, as `CatalogueFilterOption.value`s.
public struct CatalogueFilters: Sendable, Hashable {
    private var picked: [CatalogueFilter: Set<String>]
    /// Inclusive, like Kotlin's `IntRange`.
    public var releaseYears: ClosedRange<Int>?
    public var sort: CatalogueSort
    public var onlyRecompilations: Bool

    public init(
        picked: [CatalogueFilter: Set<String>] = [:],
        releaseYears: ClosedRange<Int>? = nil,
        sort: CatalogueSort = .popularity,
        onlyRecompilations: Bool = false
    ) {
        self.picked = picked
        self.releaseYears = releaseYears
        self.sort = sort
        self.onlyRecompilations = onlyRecompilations
    }

    public subscript(filter: CatalogueFilter) -> Set<String> { picked[filter] ?? [] }

    public var count: Int {
        picked.values.reduce(0) { $0 + $1.count } + (releaseYears != nil ? 1 : 0) + (onlyRecompilations ? 1 : 0)
    }

    public var isEmpty: Bool { count == 0 && sort == .popularity }

    public func with(filter: CatalogueFilter, values: Set<String>) -> CatalogueFilters {
        var copy = self
        if values.isEmpty {
            copy.picked[filter] = nil
        } else {
            copy.picked[filter] = values
        }
        return copy
    }

    public func toggle(filter: CatalogueFilter, value: String) -> CatalogueFilters {
        var values = self[filter]
        if values.contains(value) { values.remove(value) } else { values.insert(value) }
        return with(filter: filter, values: values)
    }

    public func withReleaseYears(years: ClosedRange<Int>?) -> CatalogueFilters {
        var copy = self
        copy.releaseYears = years
        return copy
    }

    public func withSort(sort: CatalogueSort) -> CatalogueFilters {
        var copy = self
        copy.sort = sort
        return copy
    }

    public func withOnlyRecompilations(only: Bool) -> CatalogueFilters {
        var copy = self
        copy.onlyRecompilations = only
        return copy
    }

    public static let minReleaseYear = 1970
}

public enum CatalogueSort: String, Sendable, CaseIterable {
    case popularity, newest, oldest, titleAscending, titleDescending, highestRated, lowestRated

    public var apiValue: String {
        switch self {
        case .popularity: "popularity"
        case .newest, .oldest: "releaseDate"
        case .titleAscending, .titleDescending: "alphabetical"
        case .highestRated, .lowestRated: "hydraScore"
        }
    }

    public var ascending: Bool {
        switch self {
        case .oldest, .titleAscending, .lowestRated: true
        case .popularity, .newest, .titleDescending, .highestRated: false
        }
    }
}

/// One page of catalogue search results, and how many games match in all.
public struct CatalogueSearchPage: Sendable, Hashable {
    public var games: [Game]
    public var total: Int

    public init(games: [Game], total: Int) {
        self.games = games
        self.total = total
    }
}
