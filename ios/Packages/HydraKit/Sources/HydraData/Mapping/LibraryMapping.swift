import Foundation
import HydraModel
import HydraNetwork

// The signed-in user's library and the library-shaped games of other profiles.
// Port of the matching parts of Android's `Mappers.kt`.

extension UserGameDTO {
    func toRecentGame(playingNowId: String?) -> RecentGame {
        RecentGame(
            game: GameSummary(
                id: Game.id(shop: shop, objectId: objectId),
                title: title,
                coverUrl: customLibraryImageUrl ?? coverImageUrl ?? headerImageUrl
                    ?? fallbackCover(shop: shop, objectId: objectId, libraryImageUrl, iconUrl)
            ),
            playtimeMinutes: Int((playTimeInSeconds ?? 0) / 60),
            lastPlayedAt: lastTimePlayed.map(parseInstant) ?? 0,
            achievementsUnlocked: unlockedAchievementCount ?? 0,
            achievementsTotal: achievementCount ?? 0,
            isPlayingNow: playingNowId == Game.id(shop: shop, objectId: objectId),
            hasCustomCover: customLibraryImageUrl != nil
        )
    }

    /// A game in someone's profile library, shaped like your own so it shares the library card.
    func toLibraryGame() -> LibraryGame {
        LibraryGame(
            game: Game(
                id: Game.id(shop: shop, objectId: objectId),
                title: title,
                coverUrl: customLibraryImageUrl ?? coverImageUrl
                    ?? fallbackCover(shop: shop, objectId: objectId, libraryImageUrl, iconUrl),
                heroUrl: libraryHeroImageUrl,
                logoUrl: logoImageUrl,
                iconUrl: iconUrl
            ),
            playtimeMinutes: Int((playTimeInSeconds ?? 0) / 60),
            lastPlayedAt: lastTimePlayed.map(parseInstant),
            achievementsUnlocked: unlockedAchievementCount ?? 0,
            achievementsTotal: achievementCount ?? 0,
            isFavorite: isFavorite ?? false,
            collectionIds: [],
            isPinned: isPinned ?? false,
            hasSteamImport: hasActiveSteamImport ?? false,
            hasEpicImport: hasActiveEpicImport ?? false,
            hasManuallyUpdatedPlaytime: hasManuallyUpdatedPlaytime ?? false,
            customArtwork: LibraryArtwork(cover: customLibraryImageUrl)
        )
    }
}

extension LibraryGameDTO {
    func toLibraryGame() -> LibraryGame {
        let defaults = LibraryArtwork(
            cover: coverImageUrl ?? fallbackCover(shop: shop, objectId: objectId, libraryImageUrl, iconUrl),
            hero: libraryHeroImageUrl ?? libraryImageUrl,
            logo: logoImageUrl,
            icon: iconUrl
        )
        let custom = LibraryArtwork(
            cover: customLibraryImageUrl,
            hero: customLibraryHeroImageUrl,
            logo: customLogoImageUrl,
            icon: customIconUrl
        )
        // Like the desktop: the per-platform split wins when sent, otherwise it's all Hydra time.
        let split = runtimeByPlatform.flatMap { $0.hydra != nil || $0.steam != nil || $0.epic != nil ? $0 : nil }
        let hydraSeconds = max(split.map { $0.hydra ?? 0 } ?? (playTimeInSeconds ?? 0), 0)
        let steamSeconds = max(split?.steam ?? 0, 0)
        let epicSeconds = max(split?.epic ?? 0, 0)
        let gameId = Game.id(shop: shop, objectId: objectId)
        let ids = Set(collectionIds ?? [])
        return LibraryGame(
            game: Game(id: gameId, title: title ?? "", coverUrl: "").withArtwork(defaults: defaults, custom: custom),
            playtimeMinutes: Int((hydraSeconds + steamSeconds + epicSeconds) / 60),
            lastPlayedAt: lastTimePlayed.map(parseInstant).flatMap { $0 > 0 ? $0 : nil },
            achievementsUnlocked: unlockedAchievementCount ?? 0,
            achievementsTotal: achievementCount ?? 0,
            isFavorite: isFavorite ?? false,
            collectionIds: ids,
            collectionPositions: collectionPositions ?? [:],
            copyCollections: [gameId: ids],
            isPinned: isPinned ?? false,
            isHiddenFromOthers: isHiddenFromOthers ?? false,
            platform: platform.nonBlank,
            hasSteamImport: hasActiveSteamImport ?? false,
            hasEpicImport: hasActiveEpicImport ?? false,
            steamPlaytimeMinutes: Int(steamSeconds / 60),
            epicPlaytimeMinutes: Int(epicSeconds / 60),
            hasManuallyUpdatedPlaytime: hasManuallyUpdatedPlaytime ?? false,
            remoteId: id,
            defaultArtwork: defaults,
            customArtwork: custom
        )
    }

    fileprivate var isStoreCopy: Bool { shop == "steam" || shop == LibraryGame.epicShop }

    /// The store page this copy stands for; the copy itself when the API doesn't say.
    fileprivate var storePage: String {
        catalogueGame.map { Game.id(shop: $0.shop, objectId: $0.objectId) } ?? Game.id(shop: shop, objectId: objectId)
    }
}

extension Array where Element == LibraryGameDTO {
    /// The library as the desktop shows it (shared/library-catalogue.ts): the Steam and Epic copies
    /// of one game, which share a `canonicalId`, become one card. Everything else maps one to one.
    func toLibraryGames() -> [LibraryGame] {
        // A copy sent without a canonicalId still joins when it is another copy's store page.
        var canonicalIdsByPage: [String: Set<String>] = [:]
        for dto in self where dto.isStoreCopy {
            guard let canonicalId = dto.canonicalId else { continue }
            canonicalIdsByPage[dto.storePage, default: []].insert(canonicalId)
        }
        var keys: [String] = []
        var groups: [String: [LibraryGameDTO]] = [:]
        var seen = Set<String>()
        for dto in self {
            let id = Game.id(shop: dto.shop, objectId: dto.objectId)
            guard seen.insert(id).inserted else { continue }
            let pageIds = canonicalIdsByPage[id]
            let canonicalId = dto.canonicalId ?? (pageIds?.count == 1 ? pageIds?.first : nil)
            let key = dto.isStoreCopy && canonicalId != nil ? "catalogue:\(canonicalId!)" : id
            if groups[key] == nil { keys.append(key) }
            groups[key, default: []].append(dto)
        }
        return keys.map { key in
            let copies = groups[key]!
            return copies.count == 1 ? copies[0].toLibraryGame() : copies.toMergedGame()
        }
    }

    /// One card for several copies, as the desktop's projectGroup builds it: the Steam copy runs it
    /// (its id, achievements and Hydra playtime edits), the copy matching the store page lends title
    /// and artwork, playtime adds up, and favorite, pin and collections come from any copy.
    fileprivate func toMergedGame() -> LibraryGame {
        let copies = map { (dto: $0, model: $0.toLibraryGame()) }
        // `minWith(compareBy({ it.first.shop != "steam" }, { it.second.game.id }))`: the first minimum wins.
        var best = copies[0]
        for copy in copies.dropFirst() {
            let copyNotSteam = copy.dto.shop != "steam"
            let bestNotSteam = best.dto.shop != "steam"
            if copyNotSteam != bestNotSteam {
                if !copyNotSteam { best = copy }
            } else if copy.model.game.id.kotlinLess(than: best.model.game.id) {
                best = copy
            }
        }
        let main = best.model
        let pages = map(\.storePage)
        let page = pages.first { $0.hasPrefix("steam:") } ?? pages[0]
        let presentation = copies.first { $0.model.game.id == page }?.model
            ?? copies.first { $0.dto.storePage == page }?.model
            ?? main
        let candidates = [main, presentation] + copies.map(\.model)
        let custom = LibraryArtwork(
            cover: candidates.lazy.compactMap(\.customArtwork.cover).first,
            hero: candidates.lazy.compactMap(\.customArtwork.hero).first,
            logo: candidates.lazy.compactMap(\.customArtwork.logo).first,
            icon: candidates.lazy.compactMap(\.customArtwork.icon).first
        )
        let all = copies.map(\.model)
        var positions: [String: Int] = [:]
        for position in all.flatMap(\.collectionPositions) {
            positions[position.key] = Swift.min(positions[position.key] ?? position.value, position.value)
        }
        var copyCollections: [String: Set<String>] = [:]
        for copy in all { copyCollections.merge(copy.copyCollections) { _, new in new } }
        var merged = main
        merged.game = Game(id: main.game.id, title: presentation.game.title, coverUrl: "")
            .withArtwork(defaults: presentation.defaultArtwork, custom: custom)
        merged.playtimeMinutes = all.reduce(0) { $0 + $1.playtimeMinutes }
        merged.steamPlaytimeMinutes = all.reduce(0) { $0 + $1.steamPlaytimeMinutes }
        merged.epicPlaytimeMinutes = all.reduce(0) { $0 + $1.epicPlaytimeMinutes }
        merged.lastPlayedAt = all.compactMap(\.lastPlayedAt).max()
        merged.isFavorite = all.contains(where: \.isFavorite)
        merged.isPinned = all.contains(where: \.isPinned)
        merged.isHiddenFromOthers = all.contains(where: \.isHiddenFromOthers)
        merged.collectionIds = all.reduce(into: Set<String>()) { $0.formUnion($1.collectionIds) }
        merged.collectionPositions = positions
        merged.copyCollections = copyCollections
        merged.hasSteamImport = all.contains(where: \.hasSteamImport)
        merged.hasEpicImport = all.contains(where: \.hasEpicImport)
        merged.defaultArtwork = presentation.defaultArtwork
        merged.customArtwork = custom
        merged.memberIds = [main.game.id] + all.map(\.game.id).filter { $0 != main.game.id }
        return merged
    }
}

extension Game {
    /// The game with each artwork url taken from `custom` where set, else `defaults`.
    func withArtwork(defaults: LibraryArtwork, custom: LibraryArtwork) -> Game {
        var copy = self
        copy.coverUrl = custom.cover ?? defaults.cover ?? ""
        copy.heroUrl = custom.hero ?? defaults.hero
        copy.logoUrl = custom.logo ?? defaults.logo
        copy.iconUrl = custom.icon ?? defaults.icon
        return copy
    }
}
