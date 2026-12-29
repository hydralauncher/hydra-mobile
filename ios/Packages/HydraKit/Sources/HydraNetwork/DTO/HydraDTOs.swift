import Foundation

// Wire models for the public Hydra API (same endpoints the desktop launcher calls
// without a session). Only fields the app uses are declared; unknown keys are ignored.

public struct ShopAssetsDTO: Codable, Sendable {
    public let objectId: String
    public let shop: String
    public let title: String
    public let iconUrl: String?
    public let libraryHeroImageUrl: String?
    public let libraryImageUrl: String?
    public let logoImageUrl: String?
    public let coverImageUrl: String?
    public let genres: [String]?
    public let description: String?
    public let shortUrl: String?

    public init(
        objectId: String,
        shop: String,
        title: String,
        iconUrl: String? = nil,
        libraryHeroImageUrl: String? = nil,
        libraryImageUrl: String? = nil,
        logoImageUrl: String? = nil,
        coverImageUrl: String? = nil,
        genres: [String]? = nil,
        description: String? = nil,
        shortUrl: String? = nil
    ) {
        self.objectId = objectId
        self.shop = shop
        self.title = title
        self.iconUrl = iconUrl
        self.libraryHeroImageUrl = libraryHeroImageUrl
        self.libraryImageUrl = libraryImageUrl
        self.logoImageUrl = logoImageUrl
        self.coverImageUrl = coverImageUrl
        self.genres = genres
        self.description = description
        self.shortUrl = shortUrl
    }
}

public struct CatalogueSearchRequestDTO: Codable, Sendable {
    public let title: String
    public let sortBy: String
    public let sortOrder: String
    public let tags: [Int]
    public let publishers: [String]
    public let genres: [String]
    public let developers: [String]
    public let protondbSupportBadges: [String]
    public let deckCompatibility: [String]
    /// `["launchbox"]` searches classics, like the desktop catalogue's Classics mode; null searches PC games.
    public let shops: [String]?
    /// Classics only: platform keys from `CatalogueFiltersDTO.platforms`, e.g. `n64`.
    public let platforms: [String]?
    /// 5 or more.
    public let take: Int
    public let skip: Int
    public let releaseYear: ReleaseYearRangeDTO?
    public let recompilation: String?

    public init(
        title: String,
        sortBy: String = "popularity",
        sortOrder: String = "desc",
        tags: [Int] = [],
        publishers: [String] = [],
        genres: [String] = [],
        developers: [String] = [],
        protondbSupportBadges: [String] = [],
        deckCompatibility: [String] = [],
        shops: [String]? = nil,
        platforms: [String]? = nil,
        take: Int,
        skip: Int,
        releaseYear: ReleaseYearRangeDTO? = nil,
        recompilation: String? = nil
    ) {
        self.title = title
        self.sortBy = sortBy
        self.sortOrder = sortOrder
        self.tags = tags
        self.publishers = publishers
        self.genres = genres
        self.developers = developers
        self.protondbSupportBadges = protondbSupportBadges
        self.deckCompatibility = deckCompatibility
        self.shops = shops
        self.platforms = platforms
        self.take = take
        self.skip = skip
        self.releaseYear = releaseYear
        self.recompilation = recompilation
    }
}

public struct ReleaseYearRangeDTO: Codable, Sendable {
    public let gte: Int?
    public let lte: Int?

    public init(gte: Int? = nil, lte: Int? = nil) {
        self.gte = gte
        self.lte = lte
    }
}

public struct ProtonDbDTO: Codable, Sendable {
    public let tier: String?
    public let score: Double?
    public let total: Int?
    public let deckCompatibility: String?

    public init(
        tier: String? = nil,
        score: Double? = nil,
        total: Int? = nil,
        deckCompatibility: String? = nil
    ) {
        self.tier = tier
        self.score = score
        self.total = total
        self.deckCompatibility = deckCompatibility
    }
}

/// `GET catalogue/filters?shop=launchbox`: the classics' filter lists. Platforms are
/// `{"key","name"}` objects; older servers sent plain names, which the desktop also accepts.
public struct CatalogueFiltersDTO: Codable, Sendable {
    public let platforms: [JSONValue]?
    public let genres: [String]?
    public let developers: [String]?
    public let publishers: [String]?

    public init(
        platforms: [JSONValue]? = nil,
        genres: [String]? = nil,
        developers: [String]? = nil,
        publishers: [String]? = nil
    ) {
        self.platforms = platforms
        self.genres = genres
        self.developers = developers
        self.publishers = publishers
    }
}

public struct CatalogueSearchResponseDTO: Codable, Sendable {
    public let edges: [CatalogueSearchResultDTO]?
    public let count: Int?

    public init(edges: [CatalogueSearchResultDTO]? = nil, count: Int? = nil) {
        self.edges = edges
        self.count = count
    }
}

public struct CatalogueSearchResultDTO: Codable, Sendable {
    public let objectId: String
    public let shop: String
    public let title: String
    public let genres: [String]?
    public let releaseYear: Int?
    public let libraryImageUrl: String?
    public let developers: [String]?
    public let publishers: [String]?
    /// LaunchBox console for classics, e.g. `Sony Playstation 2`.
    public let platform: String?
    public let recompilations: [SearchRecompilationDTO]?

    public init(
        objectId: String,
        shop: String,
        title: String,
        genres: [String]? = nil,
        releaseYear: Int? = nil,
        libraryImageUrl: String? = nil,
        developers: [String]? = nil,
        publishers: [String]? = nil,
        platform: String? = nil,
        recompilations: [SearchRecompilationDTO]? = nil
    ) {
        self.objectId = objectId
        self.shop = shop
        self.title = title
        self.genres = genres
        self.releaseYear = releaseYear
        self.libraryImageUrl = libraryImageUrl
        self.developers = developers
        self.publishers = publishers
        self.platform = platform
        self.recompilations = recompilations
    }
}

public struct ShopDetailsBatchRequestDTO: Codable, Sendable {
    public let shop: String
    public let objectIds: [String]
    public let language: String

    public init(shop: String, objectIds: [String], language: String) {
        self.shop = shop
        self.objectIds = objectIds
        self.language = language
    }
}

public struct ShopDetailsBatchItemDTO: Codable, Sendable {
    public let objectId: String
    public let skus: [String]?

    public init(objectId: String, skus: [String]? = nil) {
        self.objectId = objectId
        self.skus = skus
    }
}

public struct SearchRecompilationDTO: Codable, Sendable {
    public let slug: String
    public let name: String?

    public init(slug: String, name: String? = nil) {
        self.slug = slug
        self.name = name
    }
}

/// `games/launchbox/{objectId}/shop-details`: LaunchBox store text and screenshots for a classic,
/// what the desktop's game page reads in place of Steam's app details.
public struct ShopDetailsDTO: Codable, Sendable {
    public let title: String?
    public let platform: String?
    /// Plain text, in the requested language when translated, else English.
    public let description: String?
    /// `2005-10-18`.
    public let releaseDate: String?
    public let developers: [String]?
    public let publishers: [String]?
    public let genres: [String]?
    public let screenshots: [String]?

    public init(
        title: String? = nil,
        platform: String? = nil,
        description: String? = nil,
        releaseDate: String? = nil,
        developers: [String]? = nil,
        publishers: [String]? = nil,
        genres: [String]? = nil,
        screenshots: [String]? = nil
    ) {
        self.title = title
        self.platform = platform
        self.description = description
        self.releaseDate = releaseDate
        self.developers = developers
        self.publishers = publishers
        self.genres = genres
        self.screenshots = screenshots
    }
}

/// `games/epic/{objectId}/shop-details`: the Epic store page Hydra keeps for an Epic game, what
/// the desktop's game page falls back to when Epic's own store can't be reached.
public struct EpicShopDetailsDTO: Codable, Sendable {
    public let title: String?
    /// Sanitized HTML, in the requested language when translated, else English.
    public let description: String?
    /// Plain text.
    public let shortDescription: String?
    public let developer: String?
    public let publisher: String?
    public let genres: [String]?
    /// ISO date-time, e.g. `2023-10-27T00:00:00.000Z`.
    public let releaseDate: String?
    public let releaseYear: Int?
    public let screenshots: [String]?
    public let videos: [EpicVideoDTO]?

    public init(
        title: String? = nil,
        description: String? = nil,
        shortDescription: String? = nil,
        developer: String? = nil,
        publisher: String? = nil,
        genres: [String]? = nil,
        releaseDate: String? = nil,
        releaseYear: Int? = nil,
        screenshots: [String]? = nil,
        videos: [EpicVideoDTO]? = nil
    ) {
        self.title = title
        self.description = description
        self.shortDescription = shortDescription
        self.developer = developer
        self.publisher = publisher
        self.genres = genres
        self.releaseDate = releaseDate
        self.releaseYear = releaseYear
        self.screenshots = screenshots
        self.videos = videos
    }
}

public struct EpicVideoDTO: Codable, Sendable {
    public let url: String
    public let title: String?
    public let thumbnailUrl: String?
    /// `application/x-mpegURL` for HLS, `video/mp4` or `video/webm` otherwise.
    public let contentType: String?

    public init(url: String, title: String? = nil, thumbnailUrl: String? = nil, contentType: String? = nil) {
        self.url = url
        self.title = title
        self.thumbnailUrl = thumbnailUrl
        self.contentType = contentType
    }
}

public struct SearchSuggestionDTO: Codable, Sendable {
    public let objectId: String
    public let shop: String
    public let title: String
    public let iconUrl: String?

    public init(objectId: String, shop: String, title: String, iconUrl: String? = nil) {
        self.objectId = objectId
        self.shop = shop
        self.title = title
        self.iconUrl = iconUrl
    }
}

public struct GameStatsDTO: Codable, Sendable {
    public let playerCount: Int64?
    public let averageScore: Double?
    public let reviewCount: Int?
    /// Reviews per star score, keyed 1..5; absent from stats the API cached before it sent them.
    public let scoreDistribution: [Int: Int]?

    public init(
        playerCount: Int64? = nil,
        averageScore: Double? = nil,
        reviewCount: Int? = nil,
        scoreDistribution: [Int: Int]? = nil
    ) {
        self.playerCount = playerCount
        self.averageScore = averageScore
        self.reviewCount = reviewCount
        self.scoreDistribution = scoreDistribution
    }

    private enum CodingKeys: String, CodingKey {
        case playerCount, averageScore, reviewCount, scoreDistribution
    }

    /// JSON object keys are always strings, which Swift only decodes as `[String: Int]`; this
    /// reads the star scores back as ints like kotlinx.serialization's `Map<Int, Int>`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        playerCount = try container.decodeIfPresent(Int64.self, forKey: .playerCount)
        averageScore = try container.decodeIfPresent(Double.self, forKey: .averageScore)
        reviewCount = try container.decodeIfPresent(Int.self, forKey: .reviewCount)
        if let raw = try container.decodeIfPresent([String: Int].self, forKey: .scoreDistribution) {
            var distribution: [Int: Int] = [:]
            for (key, count) in raw {
                guard let score = Int(key) else {
                    throw DecodingError.dataCorruptedError(
                        forKey: .scoreDistribution,
                        in: container,
                        debugDescription: "Score key \(key) isn't an integer"
                    )
                }
                distribution[score] = count
            }
            scoreDistribution = distribution
        } else {
            scoreDistribution = nil
        }
    }

    /// The inverse of `init(from:)`: star scores go back out as string keys, because a Swift
    /// `[Int: Int]` would otherwise encode as a flat key/value array.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(playerCount, forKey: .playerCount)
        try container.encodeIfPresent(averageScore, forKey: .averageScore)
        try container.encodeIfPresent(reviewCount, forKey: .reviewCount)
        if let scoreDistribution {
            let raw = Dictionary(uniqueKeysWithValues: scoreDistribution.map { (String($0.key), $0.value) })
            try container.encode(raw, forKey: .scoreDistribution)
        }
    }
}

public struct HowLongToBeatDTO: Codable, Sendable {
    public let title: String
    public let duration: String
    public let accuracy: String?

    public init(title: String, duration: String, accuracy: String? = nil) {
        self.title = title
        self.duration = duration
        self.accuracy = accuracy
    }
}

public struct AchievementDTO: Codable, Sendable {
    public let name: String
    public let displayName: String
    public let description: String?
    public let icon: String?
    public let icongray: String?
    public let hidden: Bool?
    public let points: Int?
    public let globalUnlockPercentage: Double?
    public let set: AchievementSetDTO?

    public init(
        name: String,
        displayName: String,
        description: String? = nil,
        icon: String? = nil,
        icongray: String? = nil,
        hidden: Bool? = nil,
        points: Int? = nil,
        globalUnlockPercentage: Double? = nil,
        set: AchievementSetDTO? = nil
    ) {
        self.name = name
        self.displayName = displayName
        self.description = description
        self.icon = icon
        self.icongray = icongray
        self.hidden = hidden
        self.points = points
        self.globalUnlockPercentage = globalUnlockPercentage
        self.set = set
    }
}

public struct ComparedAchievementsDTO: Codable, Sendable {
    public let achievementsPointsTotal: Int?
    public let owner: ComparedOwnerDTO?
    public let target: ComparedTargetDTO?
    public let achievements: [ComparedAchievementDTO]?

    public init(
        achievementsPointsTotal: Int? = nil,
        owner: ComparedOwnerDTO? = nil,
        target: ComparedTargetDTO? = nil,
        achievements: [ComparedAchievementDTO]? = nil
    ) {
        self.achievementsPointsTotal = achievementsPointsTotal
        self.owner = owner
        self.target = target
        self.achievements = achievements
    }
}

public struct ComparedOwnerDTO: Codable, Sendable {
    public let totalAchievementCount: Int?
    public let unlockedAchievementCount: Int?
    public let achievementsPointsEarnedSum: Int?

    public init(
        totalAchievementCount: Int? = nil,
        unlockedAchievementCount: Int? = nil,
        achievementsPointsEarnedSum: Int? = nil
    ) {
        self.totalAchievementCount = totalAchievementCount
        self.unlockedAchievementCount = unlockedAchievementCount
        self.achievementsPointsEarnedSum = achievementsPointsEarnedSum
    }
}

public struct ComparedTargetDTO: Codable, Sendable {
    public let displayName: String?
    public let profileImageUrl: String?
    public let totalAchievementCount: Int?
    public let unlockedAchievementCount: Int?
    public let achievementsPointsEarnedSum: Int?

    public init(
        displayName: String? = nil,
        profileImageUrl: String? = nil,
        totalAchievementCount: Int? = nil,
        unlockedAchievementCount: Int? = nil,
        achievementsPointsEarnedSum: Int? = nil
    ) {
        self.displayName = displayName
        self.profileImageUrl = profileImageUrl
        self.totalAchievementCount = totalAchievementCount
        self.unlockedAchievementCount = unlockedAchievementCount
        self.achievementsPointsEarnedSum = achievementsPointsEarnedSum
    }
}

public struct ComparedAchievementDTO: Codable, Sendable {
    public let hidden: Bool?
    public let icon: String?
    public let displayName: String?
    public let description: String?
    public let points: Int?
    public let globalUnlockPercentage: Double?
    public let set: AchievementSetDTO?
    public let ownerStat: ComparedStatDTO?
    public let targetStat: ComparedStatDTO?

    public init(
        hidden: Bool? = nil,
        icon: String? = nil,
        displayName: String? = nil,
        description: String? = nil,
        points: Int? = nil,
        globalUnlockPercentage: Double? = nil,
        set: AchievementSetDTO? = nil,
        ownerStat: ComparedStatDTO? = nil,
        targetStat: ComparedStatDTO? = nil
    ) {
        self.hidden = hidden
        self.icon = icon
        self.displayName = displayName
        self.description = description
        self.points = points
        self.globalUnlockPercentage = globalUnlockPercentage
        self.set = set
        self.ownerStat = ownerStat
        self.targetStat = targetStat
    }
}

public struct ComparedStatDTO: Codable, Sendable {
    public let unlocked: Bool?
    public let unlockTime: Int64?
    public let hardcoreUnlockTime: Int64?

    public init(unlocked: Bool? = nil, unlockTime: Int64? = nil, hardcoreUnlockTime: Int64? = nil) {
        self.unlocked = unlocked
        self.unlockTime = unlockTime
        self.hardcoreUnlockTime = hardcoreUnlockTime
    }
}

public struct AchievementSetDTO: Codable, Sendable {
    public let id: Int64
    public let name: String?
    public let order: Int?

    public init(id: Int64, name: String? = nil, order: Int? = nil) {
        self.id = id
        self.name = name
        self.order = order
    }
}

public struct CombinedAchievementsDTO: Codable, Sendable {
    public let canonicalId: String?
    public let achievements: [CombinedAchievementDTO]?

    public init(canonicalId: String? = nil, achievements: [CombinedAchievementDTO]? = nil) {
        self.canonicalId = canonicalId
        self.achievements = achievements
    }
}

public struct CombinedAchievementDTO: Codable, Sendable {
    public let variants: [CombinedAchievementVariantDTO]?

    public init(variants: [CombinedAchievementVariantDTO]? = nil) {
        self.variants = variants
    }
}

public struct CombinedAchievementVariantDTO: Codable, Sendable {
    public let shop: String
    public let objectId: String
    public let name: String
    public let unlockTime: Int64?
    public let imageUrl: String?

    public init(
        shop: String,
        objectId: String,
        name: String,
        unlockTime: Int64? = nil,
        imageUrl: String? = nil
    ) {
        self.shop = shop
        self.objectId = objectId
        self.name = name
        self.unlockTime = unlockTime
        self.imageUrl = imageUrl
    }
}

public struct ReviewsResponseDTO: Codable, Sendable {
    public let reviews: [GameReviewDTO]?
    public let totalCount: Int?

    public init(reviews: [GameReviewDTO]? = nil, totalCount: Int? = nil) {
        self.reviews = reviews
        self.totalCount = totalCount
    }
}

public struct ReviewUserDTO: Codable, Sendable {
    public let id: String
    public let displayName: String
    public let profileImageUrl: String?
    public let backgroundImageUrl: String?

    public init(
        id: String,
        displayName: String,
        profileImageUrl: String? = nil,
        backgroundImageUrl: String? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.profileImageUrl = profileImageUrl
        self.backgroundImageUrl = backgroundImageUrl
    }
}

public struct ReviewGameDTO: Codable, Sendable {
    public let objectId: String
    public let shop: String
    public let title: String
    public let iconUrl: String?

    public init(objectId: String, shop: String, title: String, iconUrl: String? = nil) {
        self.objectId = objectId
        self.shop = shop
        self.title = title
        self.iconUrl = iconUrl
    }
}

public struct GameReviewDTO: Codable, Sendable {
    public let id: String
    public let reviewHtml: String?
    public let score: Int
    public let playTimeInSeconds: Int64?
    public let upvotes: Int?
    public let downvotes: Int?
    public let answerCount: Int?
    public let createdAt: String
    public let user: ReviewUserDTO
    public let game: ReviewGameDTO?
    public let translations: [String: String]?
    public let detectedLanguage: String?
    public let isBlocked: Bool?
    public let hasUpvoted: Bool?
    public let hasDownvoted: Bool?
    public let recompilation: ReviewRecompilationDTO?

    public init(
        id: String,
        reviewHtml: String? = nil,
        score: Int,
        playTimeInSeconds: Int64? = nil,
        upvotes: Int? = nil,
        downvotes: Int? = nil,
        answerCount: Int? = nil,
        createdAt: String,
        user: ReviewUserDTO,
        game: ReviewGameDTO? = nil,
        translations: [String: String]? = nil,
        detectedLanguage: String? = nil,
        isBlocked: Bool? = nil,
        hasUpvoted: Bool? = nil,
        hasDownvoted: Bool? = nil,
        recompilation: ReviewRecompilationDTO? = nil
    ) {
        self.id = id
        self.reviewHtml = reviewHtml
        self.score = score
        self.playTimeInSeconds = playTimeInSeconds
        self.upvotes = upvotes
        self.downvotes = downvotes
        self.answerCount = answerCount
        self.createdAt = createdAt
        self.user = user
        self.game = game
        self.translations = translations
        self.detectedLanguage = detectedLanguage
        self.isBlocked = isBlocked
        self.hasUpvoted = hasUpvoted
        self.hasDownvoted = hasDownvoted
        self.recompilation = recompilation
    }
}

public struct ReviewRecompilationDTO: Codable, Sendable {
    public let slug: String
    public let name: String
    public let iconUrl: String?
    public let isPublished: Bool?

    public init(slug: String, name: String, iconUrl: String? = nil, isPublished: Bool? = nil) {
        self.slug = slug
        self.name = name
        self.iconUrl = iconUrl
        self.isPublished = isPublished
    }
}

/// A reply to a review; the API calls them answers.
public struct ReviewAnswerDTO: Codable, Sendable {
    public let id: String
    public let answerHtml: String?
    public let upvotes: Int?
    public let downvotes: Int?
    public let createdAt: String
    public let user: ReviewUserDTO
    public let translations: [String: String]?
    /// Blank when undetected.
    public let detectedLanguage: String?
    public let isBlocked: Bool?
    public let hasUpvoted: Bool?
    public let hasDownvoted: Bool?

    public init(
        id: String,
        answerHtml: String? = nil,
        upvotes: Int? = nil,
        downvotes: Int? = nil,
        createdAt: String,
        user: ReviewUserDTO,
        translations: [String: String]? = nil,
        detectedLanguage: String? = nil,
        isBlocked: Bool? = nil,
        hasUpvoted: Bool? = nil,
        hasDownvoted: Bool? = nil
    ) {
        self.id = id
        self.answerHtml = answerHtml
        self.upvotes = upvotes
        self.downvotes = downvotes
        self.createdAt = createdAt
        self.user = user
        self.translations = translations
        self.detectedLanguage = detectedLanguage
        self.isBlocked = isBlocked
        self.hasUpvoted = hasUpvoted
        self.hasDownvoted = hasDownvoted
    }
}

public struct ReviewAnswersResponseDTO: Codable, Sendable {
    public let answers: [ReviewAnswerDTO]?
    public let totalCount: Int?

    public init(answers: [ReviewAnswerDTO]? = nil, totalCount: Int? = nil) {
        self.answers = answers
        self.totalCount = totalCount
    }
}

public struct CreateReviewAnswerRequestDTO: Codable, Sendable {
    public let answerHtml: String

    public init(answerHtml: String) {
        self.answerHtml = answerHtml
    }
}

/// Counts after a vote on a review or reply.
public struct VoteCountsDTO: Codable, Sendable {
    public let upvotes: Int?
    public let downvotes: Int?

    public init(upvotes: Int? = nil, downvotes: Int? = nil) {
        self.upvotes = upvotes
        self.downvotes = downvotes
    }
}

public struct UserReviewsResponseDTO: Codable, Sendable {
    public let reviews: [GameReviewDTO]?
    public let totalCount: Int?

    public init(reviews: [GameReviewDTO]? = nil, totalCount: Int? = nil) {
        self.reviews = reviews
        self.totalCount = totalCount
    }
}

public struct CurrentGameDTO: Codable, Sendable {
    public let objectId: String
    public let shop: String
    public let title: String
    public let iconUrl: String?
    public let coverImageUrl: String?
    public let libraryImageUrl: String?
    public let sessionDurationInSeconds: Int64?

    public init(
        objectId: String,
        shop: String,
        title: String,
        iconUrl: String? = nil,
        coverImageUrl: String? = nil,
        libraryImageUrl: String? = nil,
        sessionDurationInSeconds: Int64? = nil
    ) {
        self.objectId = objectId
        self.shop = shop
        self.title = title
        self.iconUrl = iconUrl
        self.coverImageUrl = coverImageUrl
        self.libraryImageUrl = libraryImageUrl
        self.sessionDurationInSeconds = sessionDurationInSeconds
    }
}

public struct UserFriendDTO: Codable, Sendable {
    public let id: String
    public let displayName: String
    public let profileImageUrl: String?
    /// Only sent for Hydra Cloud subscribers.
    public let backgroundImageUrl: String?
    public let currentGame: CurrentGameDTO?
    public let isOnline: Bool?

    public init(
        id: String,
        displayName: String,
        profileImageUrl: String? = nil,
        backgroundImageUrl: String? = nil,
        currentGame: CurrentGameDTO? = nil,
        isOnline: Bool? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.profileImageUrl = profileImageUrl
        self.backgroundImageUrl = backgroundImageUrl
        self.currentGame = currentGame
        self.isOnline = isOnline
    }
}

public struct UserGameDTO: Codable, Sendable {
    public let objectId: String
    public let shop: String
    public let title: String
    public let iconUrl: String?
    public let coverImageUrl: String?
    public let headerImageUrl: String?
    public let libraryImageUrl: String?
    public let libraryHeroImageUrl: String?
    public let logoImageUrl: String?
    public let customLibraryImageUrl: String?
    public let playTimeInSeconds: Int64?
    public let lastTimePlayed: String?
    public let unlockedAchievementCount: Int?
    public let achievementCount: Int?
    public let isFavorite: Bool?
    public let isPinned: Bool?
    public let hasManuallyUpdatedPlaytime: Bool?
    /// Imported from the Steam library linked to the profile.
    public let hasActiveSteamImport: Bool?
    /// Imported from the Epic library linked to the profile.
    public let hasActiveEpicImport: Bool?

    public init(
        objectId: String,
        shop: String,
        title: String,
        iconUrl: String? = nil,
        coverImageUrl: String? = nil,
        headerImageUrl: String? = nil,
        libraryImageUrl: String? = nil,
        libraryHeroImageUrl: String? = nil,
        logoImageUrl: String? = nil,
        customLibraryImageUrl: String? = nil,
        playTimeInSeconds: Int64? = nil,
        lastTimePlayed: String? = nil,
        unlockedAchievementCount: Int? = nil,
        achievementCount: Int? = nil,
        isFavorite: Bool? = nil,
        isPinned: Bool? = nil,
        hasManuallyUpdatedPlaytime: Bool? = nil,
        hasActiveSteamImport: Bool? = nil,
        hasActiveEpicImport: Bool? = nil
    ) {
        self.objectId = objectId
        self.shop = shop
        self.title = title
        self.iconUrl = iconUrl
        self.coverImageUrl = coverImageUrl
        self.headerImageUrl = headerImageUrl
        self.libraryImageUrl = libraryImageUrl
        self.libraryHeroImageUrl = libraryHeroImageUrl
        self.logoImageUrl = logoImageUrl
        self.customLibraryImageUrl = customLibraryImageUrl
        self.playTimeInSeconds = playTimeInSeconds
        self.lastTimePlayed = lastTimePlayed
        self.unlockedAchievementCount = unlockedAchievementCount
        self.achievementCount = achievementCount
        self.isFavorite = isFavorite
        self.isPinned = isPinned
        self.hasManuallyUpdatedPlaytime = hasManuallyUpdatedPlaytime
        self.hasActiveSteamImport = hasActiveSteamImport
        self.hasActiveEpicImport = hasActiveEpicImport
    }
}

public struct UserRelationDTO: Codable, Sendable {
    public let AId: String
    public let BId: String
    public let status: String

    public init(AId: String, BId: String, status: String) {
        self.AId = AId
        self.BId = BId
        self.status = status
    }
}

public struct UserProfileDTO: Codable, Sendable {
    public let id: String
    public let displayName: String
    public let profileImageUrl: String?
    public let backgroundImageUrl: String?
    public let bio: String?
    public let profileVisibility: String?
    public let souvenirsVisibility: String?
    public let recentGames: [UserGameDTO]?
    public let friends: [UserFriendDTO]?
    public let totalFriends: Int?
    public let relation: UserRelationDTO?
    public let currentGame: CurrentGameDTO?
    public let hasActiveSubscription: Bool?
    public let karma: Int?
    /// Badge names, unordered; titles and art come from the `GET /badges` catalogue.
    public let badges: [String]?
    public let badgesDetails: [UserBadgeDTO]?

    public init(
        id: String,
        displayName: String,
        profileImageUrl: String? = nil,
        backgroundImageUrl: String? = nil,
        bio: String? = nil,
        profileVisibility: String? = nil,
        souvenirsVisibility: String? = nil,
        recentGames: [UserGameDTO]? = nil,
        friends: [UserFriendDTO]? = nil,
        totalFriends: Int? = nil,
        relation: UserRelationDTO? = nil,
        currentGame: CurrentGameDTO? = nil,
        hasActiveSubscription: Bool? = nil,
        karma: Int? = nil,
        badges: [String]? = nil,
        badgesDetails: [UserBadgeDTO]? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.profileImageUrl = profileImageUrl
        self.backgroundImageUrl = backgroundImageUrl
        self.bio = bio
        self.profileVisibility = profileVisibility
        self.souvenirsVisibility = souvenirsVisibility
        self.recentGames = recentGames
        self.friends = friends
        self.totalFriends = totalFriends
        self.relation = relation
        self.currentGame = currentGame
        self.hasActiveSubscription = hasActiveSubscription
        self.karma = karma
        self.badges = badges
        self.badgesDetails = badgesDetails
    }
}

public struct UserBadgeDTO: Codable, Sendable {
    public let badge: String
    public let unlockedAt: String?

    public init(badge: String, unlockedAt: String? = nil) {
        self.badge = badge
        self.unlockedAt = unlockedAt
    }
}

/// One entry of the localized badge catalogue (`GET /badges`).
public struct BadgeDTO: Codable, Sendable {
    public let name: String
    public let title: String?
    public let description: String?
    public let badge: BadgeImageDTO?

    public init(name: String, title: String? = nil, description: String? = nil, badge: BadgeImageDTO? = nil) {
        self.name = name
        self.title = title
        self.description = description
        self.badge = badge
    }
}

public struct BadgeImageDTO: Codable, Sendable {
    public let url: String

    public init(url: String) {
        self.url = url
    }
}

public struct StatValueDTO: Codable, Sendable {
    public let value: Int64?
    public let topPercentile: Double?

    public init(value: Int64? = nil, topPercentile: Double? = nil) {
        self.value = value
        self.topPercentile = topPercentile
    }
}

public struct UserStatsDTO: Codable, Sendable {
    public let libraryCount: Int?
    public let friendsCount: Int?
    public let totalPlayTimeInSeconds: StatValueDTO?
    /// Only sent when the owner subscribes to Hydra Cloud.
    public let unlockedAchievementSum: Int?
    public let achievementsPointsEarnedSum: StatValueDTO?

    public init(
        libraryCount: Int? = nil,
        friendsCount: Int? = nil,
        totalPlayTimeInSeconds: StatValueDTO? = nil,
        unlockedAchievementSum: Int? = nil,
        achievementsPointsEarnedSum: StatValueDTO? = nil
    ) {
        self.libraryCount = libraryCount
        self.friendsCount = friendsCount
        self.totalPlayTimeInSeconds = totalPlayTimeInSeconds
        self.unlockedAchievementSum = unlockedAchievementSum
        self.achievementsPointsEarnedSum = achievementsPointsEarnedSum
    }
}

public struct UserLibraryDTO: Codable, Sendable {
    public let library: [UserGameDTO]?
    public let pinnedGames: [UserGameDTO]?
    public let totalCount: Int?

    public init(library: [UserGameDTO]? = nil, pinnedGames: [UserGameDTO]? = nil, totalCount: Int? = nil) {
        self.library = library
        self.pinnedGames = pinnedGames
        self.totalCount = totalCount
    }
}

public struct UserFriendsDTO: Codable, Sendable {
    public let totalFriends: Int?
    public let friends: [UserFriendDTO]?

    public init(totalFriends: Int? = nil, friends: [UserFriendDTO]? = nil) {
        self.totalFriends = totalFriends
        self.friends = friends
    }
}

public struct SouvenirsResponseDTO: Codable, Sendable {
    public let items: [SouvenirDTO]?
    public let total: Int?
    public let hiddenReason: String?
    public let hasReachedLimit: Bool?

    public init(
        items: [SouvenirDTO]? = nil,
        total: Int? = nil,
        hiddenReason: String? = nil,
        hasReachedLimit: Bool? = nil
    ) {
        self.items = items
        self.total = total
        self.hiddenReason = hiddenReason
        self.hasReachedLimit = hasReachedLimit
    }
}

public struct SouvenirAchievementDTO: Codable, Sendable {
    public let name: String
    public let displayName: String
    public let description: String?
    public let achievementIcon: String?
    public let unlockTime: Int64?
    public let isRare: Bool?
    public let isPlatinum: Bool?

    public init(
        name: String,
        displayName: String,
        description: String? = nil,
        achievementIcon: String? = nil,
        unlockTime: Int64? = nil,
        isRare: Bool? = nil,
        isPlatinum: Bool? = nil
    ) {
        self.name = name
        self.displayName = displayName
        self.description = description
        self.achievementIcon = achievementIcon
        self.unlockTime = unlockTime
        self.isRare = isRare
        self.isPlatinum = isPlatinum
    }
}

public struct SouvenirDTO: Codable, Sendable {
    public let id: String?
    public let imageUrl: String?
    public let capturedAt: Int64?
    public let primaryAchievementName: String?
    public let achievements: [SouvenirAchievementDTO]?
    public let objectId: String?
    public let shop: String?
    public let gameTitle: String?
    public let gameIconUrl: String?
    public let likeCount: Int?
    public let likedByMe: Bool?
    public let visibility: String?

    public init(
        id: String? = nil,
        imageUrl: String? = nil,
        capturedAt: Int64? = nil,
        primaryAchievementName: String? = nil,
        achievements: [SouvenirAchievementDTO]? = nil,
        objectId: String? = nil,
        shop: String? = nil,
        gameTitle: String? = nil,
        gameIconUrl: String? = nil,
        likeCount: Int? = nil,
        likedByMe: Bool? = nil,
        visibility: String? = nil
    ) {
        self.id = id
        self.imageUrl = imageUrl
        self.capturedAt = capturedAt
        self.primaryAchievementName = primaryAchievementName
        self.achievements = achievements
        self.objectId = objectId
        self.shop = shop
        self.gameTitle = gameTitle
        self.gameIconUrl = gameIconUrl
        self.likeCount = likeCount
        self.likedByMe = likedByMe
        self.visibility = visibility
    }
}

public struct SouvenirVisibilityRequestDTO: Codable, Sendable {
    public let visibility: String

    public init(visibility: String) {
        self.visibility = visibility
    }
}

public struct ImageUploadRequestDTO: Codable, Sendable {
    public let imageExt: String
    public let imageLength: Int64

    public init(imageExt: String, imageLength: Int64) {
        self.imageExt = imageExt
        self.imageLength = imageLength
    }
}

public struct ProfileImageUploadDTO: Codable, Sendable {
    public let presignedUrl: String
    public let profileImageUrl: String

    public init(presignedUrl: String, profileImageUrl: String) {
        self.presignedUrl = presignedUrl
        self.profileImageUrl = profileImageUrl
    }
}

public struct BackgroundImageUploadDTO: Codable, Sendable {
    public let presignedUrl: String
    public let backgroundImageUrl: String

    public init(presignedUrl: String, backgroundImageUrl: String) {
        self.presignedUrl = presignedUrl
        self.backgroundImageUrl = backgroundImageUrl
    }
}

/// Body of a profile or souvenir report; `reason` is hate, sexual_content, violence, spam or other.
public struct ReportRequestDTO: Codable, Sendable {
    public let reason: String
    public let description: String?

    public init(reason: String, description: String? = nil) {
        self.reason = reason
        self.description = description
    }
}
