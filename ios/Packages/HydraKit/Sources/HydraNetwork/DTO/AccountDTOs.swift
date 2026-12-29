import Foundation

// Wire models for the signed-in user's endpoints (`/profile/…`), the same ones the desktop
// launcher syncs with. Ids are Hydra's 8-character encoded ids; a user's id is also their
// friend code.

public struct MeDTO: Codable, Sendable {
    public let id: String
    public let username: String?
    public let email: String?
    public let displayName: String
    public let profileImageUrl: String?
    public let backgroundImageUrl: String?
    public let bio: String?
    public let profileVisibility: String?
    public let language: String?
    public let subscription: SubscriptionDTO?
    public let souvenirsVisibility: String?
    public let screenshotsVisibility: String?
    public let screenshotCommentsPolicy: String?
    public let allowCloudGifts: Bool?
    public let showAdultGames: Bool?

    public init(
        id: String,
        username: String? = nil,
        email: String? = nil,
        displayName: String,
        profileImageUrl: String? = nil,
        backgroundImageUrl: String? = nil,
        bio: String? = nil,
        profileVisibility: String? = nil,
        language: String? = nil,
        subscription: SubscriptionDTO? = nil,
        souvenirsVisibility: String? = nil,
        screenshotsVisibility: String? = nil,
        screenshotCommentsPolicy: String? = nil,
        allowCloudGifts: Bool? = nil,
        showAdultGames: Bool? = nil
    ) {
        self.id = id
        self.username = username
        self.email = email
        self.displayName = displayName
        self.profileImageUrl = profileImageUrl
        self.backgroundImageUrl = backgroundImageUrl
        self.bio = bio
        self.profileVisibility = profileVisibility
        self.language = language
        self.subscription = subscription
        self.souvenirsVisibility = souvenirsVisibility
        self.screenshotsVisibility = screenshotsVisibility
        self.screenshotCommentsPolicy = screenshotCommentsPolicy
        self.allowCloudGifts = allowCloudGifts
        self.showAdultGames = showAdultGames
    }
}

public struct SubscriptionDTO: Codable, Sendable {
    public let status: String?
    /// ISO instant; the plan is active while it's in the future.
    public let expiresAt: String?
    public let plan: PlanDTO?

    public init(status: String? = nil, expiresAt: String? = nil, plan: PlanDTO? = nil) {
        self.status = status
        self.expiresAt = expiresAt
        self.plan = plan
    }
}

public struct PlanDTO: Codable, Sendable {
    public let type: String?

    public init(type: String? = nil) {
        self.type = type
    }
}

/// Only the given fields change; nulls are left out of the request.
public struct UpdateProfileRequestDTO: Codable, Sendable {
    public let profileVisibility: String?
    public let souvenirsVisibility: String?
    public let screenshotsVisibility: String?
    public let screenshotCommentsPolicy: String?
    public let allowCloudGifts: Bool?
    public let displayName: String?
    public let bio: String?
    public let profileImageUrl: String?
    public let backgroundImageUrl: String?
    public let language: String?

    public init(
        profileVisibility: String? = nil,
        souvenirsVisibility: String? = nil,
        screenshotsVisibility: String? = nil,
        screenshotCommentsPolicy: String? = nil,
        allowCloudGifts: Bool? = nil,
        displayName: String? = nil,
        bio: String? = nil,
        profileImageUrl: String? = nil,
        backgroundImageUrl: String? = nil,
        language: String? = nil
    ) {
        self.profileVisibility = profileVisibility
        self.souvenirsVisibility = souvenirsVisibility
        self.screenshotsVisibility = screenshotsVisibility
        self.screenshotCommentsPolicy = screenshotCommentsPolicy
        self.allowCloudGifts = allowCloudGifts
        self.displayName = displayName
        self.bio = bio
        self.profileImageUrl = profileImageUrl
        self.backgroundImageUrl = backgroundImageUrl
        self.language = language
    }
}

public struct BlocksPageDTO: Codable, Sendable {
    public let totalBlocks: Int?
    public let blocks: [BlockedUserDTO]?

    public init(totalBlocks: Int? = nil, blocks: [BlockedUserDTO]? = nil) {
        self.totalBlocks = totalBlocks
        self.blocks = blocks
    }
}

public struct BlockedUserDTO: Codable, Sendable {
    public let id: String
    public let displayName: String
    public let profileImageUrl: String?
    public let createdAt: String?

    public init(id: String, displayName: String, profileImageUrl: String? = nil, createdAt: String? = nil) {
        self.id = id
        self.displayName = displayName
        self.profileImageUrl = profileImageUrl
        self.createdAt = createdAt
    }
}

/// An entry of `GET /profile/games`, which answers with a bare array.
public struct LibraryGameDTO: Codable, Sendable {
    /// The library entry's own id; `DELETE profile/games/achievements/{id}` takes it.
    public let id: String?
    public let objectId: String
    public let shop: String
    public let title: String?
    /// `hydra` for games played through the launcher, `steam` or `epic` for imported ones.
    public let source: String?
    public let iconUrl: String?
    public let libraryHeroImageUrl: String?
    public let libraryImageUrl: String?
    public let logoImageUrl: String?
    public let coverImageUrl: String?
    public let customLibraryImageUrl: String?
    public let customLibraryHeroImageUrl: String?
    public let customLogoImageUrl: String?
    public let customIconUrl: String?
    public let playTimeInSeconds: Int64?
    /// Seconds split by where they were played; when present it replaces `playTimeInSeconds`.
    public let runtimeByPlatform: RuntimeByPlatformDTO?
    public let hasManuallyUpdatedPlaytime: Bool?
    public let lastTimePlayed: String?
    public let achievementCount: Int?
    public let unlockedAchievementCount: Int?
    public let isFavorite: Bool?
    public let isPinned: Bool?
    public let isHiddenFromOthers: Bool?
    public let collectionIds: [String]?
    public let collectionPositions: [String: Int]?
    /// LaunchBox console name for classics, e.g. `Sony Playstation 2`.
    public let platform: String?
    public let hasActiveSteamImport: Bool?
    /// In the Epic library linked to the profile, played or not.
    public let hasActiveEpicImport: Bool?
    /// Shared by the Steam and Epic copies of one game, which the desktop shows as one card.
    public let canonicalId: String?
    /// The store page this copy stands for: Steam's when an Epic copy has a confirmed Steam equivalent.
    public let catalogueGame: CatalogueGameDTO?

    public init(
        id: String? = nil,
        objectId: String,
        shop: String,
        title: String? = nil,
        source: String? = nil,
        iconUrl: String? = nil,
        libraryHeroImageUrl: String? = nil,
        libraryImageUrl: String? = nil,
        logoImageUrl: String? = nil,
        coverImageUrl: String? = nil,
        customLibraryImageUrl: String? = nil,
        customLibraryHeroImageUrl: String? = nil,
        customLogoImageUrl: String? = nil,
        customIconUrl: String? = nil,
        playTimeInSeconds: Int64? = nil,
        runtimeByPlatform: RuntimeByPlatformDTO? = nil,
        hasManuallyUpdatedPlaytime: Bool? = nil,
        lastTimePlayed: String? = nil,
        achievementCount: Int? = nil,
        unlockedAchievementCount: Int? = nil,
        isFavorite: Bool? = nil,
        isPinned: Bool? = nil,
        isHiddenFromOthers: Bool? = nil,
        collectionIds: [String]? = nil,
        collectionPositions: [String: Int]? = nil,
        platform: String? = nil,
        hasActiveSteamImport: Bool? = nil,
        hasActiveEpicImport: Bool? = nil,
        canonicalId: String? = nil,
        catalogueGame: CatalogueGameDTO? = nil
    ) {
        self.id = id
        self.objectId = objectId
        self.shop = shop
        self.title = title
        self.source = source
        self.iconUrl = iconUrl
        self.libraryHeroImageUrl = libraryHeroImageUrl
        self.libraryImageUrl = libraryImageUrl
        self.logoImageUrl = logoImageUrl
        self.coverImageUrl = coverImageUrl
        self.customLibraryImageUrl = customLibraryImageUrl
        self.customLibraryHeroImageUrl = customLibraryHeroImageUrl
        self.customLogoImageUrl = customLogoImageUrl
        self.customIconUrl = customIconUrl
        self.playTimeInSeconds = playTimeInSeconds
        self.runtimeByPlatform = runtimeByPlatform
        self.hasManuallyUpdatedPlaytime = hasManuallyUpdatedPlaytime
        self.lastTimePlayed = lastTimePlayed
        self.achievementCount = achievementCount
        self.unlockedAchievementCount = unlockedAchievementCount
        self.isFavorite = isFavorite
        self.isPinned = isPinned
        self.isHiddenFromOthers = isHiddenFromOthers
        self.collectionIds = collectionIds
        self.collectionPositions = collectionPositions
        self.platform = platform
        self.hasActiveSteamImport = hasActiveSteamImport
        self.hasActiveEpicImport = hasActiveEpicImport
        self.canonicalId = canonicalId
        self.catalogueGame = catalogueGame
    }
}

public struct LibraryChangesDTO: Codable, Sendable {
    public let games: [LibraryGameDTO]
    public let removed: [RemovedLibraryGameDTO]
    public let total: Int
    public let syncedAt: String
    public let nextCursor: String?
    public let hiddenAdultGames: Int?
}

public struct RemovedLibraryGameDTO: Codable, Sendable {
    public let shop: String
    public let objectId: String
}

public struct CatalogueGameDTO: Codable, Sendable {
    public let shop: String
    public let objectId: String

    public init(shop: String, objectId: String) {
        self.shop = shop
        self.objectId = objectId
    }
}

public struct RuntimeByPlatformDTO: Codable, Sendable {
    public let hydra: Int64?
    public let steam: Int64?
    public let epic: Int64?

    public init(hydra: Int64? = nil, steam: Int64? = nil, epic: Int64? = nil) {
        self.hydra = hydra
        self.steam = steam
        self.epic = epic
    }
}

public struct CollectionDTO: Codable, Sendable {
    public let id: String
    public let name: String
    public let gamesCount: Int?

    public init(id: String, name: String, gamesCount: Int? = nil) {
        self.id = id
        self.name = name
        self.gamesCount = gamesCount
    }
}

/// Creates a collection (POST) or renames one (PUT).
public struct CreateCollectionRequestDTO: Codable, Sendable {
    public let name: String

    public init(name: String) {
        self.name = name
    }
}

/// Replaces the game's whole set of collections; empty clears it.
public struct SetCollectionsRequestDTO: Codable, Sendable {
    public let collectionIds: [String]

    public init(collectionIds: [String]) {
        self.collectionIds = collectionIds
    }
}

public struct CollectionOrderRequestDTO: Codable, Sendable {
    public let games: [CollectionOrderGameDTO]

    public init(games: [CollectionOrderGameDTO]) {
        self.games = games
    }
}

public struct CollectionOrderGameDTO: Codable, Sendable {
    public let shop: String
    public let objectId: String

    public init(shop: String, objectId: String) {
        self.shop = shop
        self.objectId = objectId
    }
}

/// Hydra playtime only; Steam's share stays as Steam reports it.
public struct UpdatePlaytimeRequestDTO: Codable, Sendable {
    public let playTimeInSeconds: Int64

    public init(playTimeInSeconds: Int64) {
        self.playTimeInSeconds = playTimeInSeconds
    }
}

/// `GET games/{shop}/{objectId}/artwork/{kind}`: SteamGridDB images for one kind.
public struct ArtworkListDTO: Codable, Sendable {
    public let success: Bool?
    public let data: [ArtworkItemDTO]?

    public init(success: Bool? = nil, data: [ArtworkItemDTO]? = nil) {
        self.success = success
        self.data = data
    }
}

public struct ArtworkItemDTO: Codable, Sendable {
    public let id: Int64
    public let url: String
    public let thumb: String?

    public init(id: Int64, url: String, thumb: String? = nil) {
        self.id = id
        self.url = url
        self.thumb = thumb
    }
}

/// `source` is `steamgriddb` for a picked image, `upload` for your own.
public struct SetArtworkRequestDTO: Codable, Sendable {
    public let source: String
    public let url: String

    public init(source: String, url: String) {
        self.source = source
        self.url = url
    }
}

/// `imageExt` is png, jpg, webp or gif.
public struct ArtworkUploadRequestDTO: Codable, Sendable {
    public let imageExt: String
    public let imageLength: Int64

    public init(imageExt: String, imageLength: Int64) {
        self.imageExt = imageExt
        self.imageLength = imageLength
    }
}

/// PUT the image bytes to `presignedUrl`, then save `imageUrl` as the artwork.
public struct ArtworkUploadUrlDTO: Codable, Sendable {
    public let presignedUrl: String
    public let imageUrl: String

    public init(presignedUrl: String, imageUrl: String) {
        self.presignedUrl = presignedUrl
        self.imageUrl = imageUrl
    }
}

/// `id` is the other user's id, not the request's.
public struct FriendRequestDTO: Codable, Sendable {
    public let id: String
    public let displayName: String
    public let profileImageUrl: String?
    public let createdAt: String?
    /// `SENT` or `RECEIVED`.
    public let type: String

    public init(
        id: String,
        displayName: String,
        profileImageUrl: String? = nil,
        createdAt: String? = nil,
        type: String
    ) {
        self.id = id
        self.displayName = displayName
        self.profileImageUrl = profileImageUrl
        self.createdAt = createdAt
        self.type = type
    }
}

public struct SendFriendRequestDTO: Codable, Sendable {
    public let friendCode: String

    public init(friendCode: String) {
        self.friendCode = friendCode
    }
}

/// `ACCEPTED` or `REFUSED`; only valid for requests you received.
public struct AnswerFriendRequestDTO: Codable, Sendable {
    public let requestState: String

    public init(requestState: String) {
        self.requestState = requestState
    }
}

/// `score` is 1–5 stars, like the desktop's review form.
public struct CreateReviewRequestDTO: Codable, Sendable {
    public let reviewHtml: String
    public let score: Int
    public let recompilationSlug: String?

    public init(reviewHtml: String, score: Int, recompilationSlug: String? = nil) {
        self.reviewHtml = reviewHtml
        self.score = score
        self.recompilationSlug = recompilationSlug
    }
}

public struct ReviewCheckDTO: Codable, Sendable {
    public let hasReviewed: Bool?

    public init(hasReviewed: Bool? = nil) {
        self.hasReviewed = hasReviewed
    }
}

/// One of your unlocked achievements (`GET /users/{id}/games/achievements`).
public struct UnlockedAchievementDTO: Codable, Sendable {
    public let name: String
    /// Epoch millis.
    public let unlockTime: Int64?
    public let imageUrl: String?

    public init(name: String, unlockTime: Int64? = nil, imageUrl: String? = nil) {
        self.name = name
        self.unlockTime = unlockTime
        self.imageUrl = imageUrl
    }
}
