import Foundation

public struct GameDetails: Sendable, Hashable {
    public var game: Game
    public var inLibrary: Bool
    public var isFavorite: Bool
    public var media: [GameMedia]
    public var stats: GameStats?
    public var howLongToBeat: [HowLongToBeatEntry]
    /// Every achievement in the game's order, hidden ones included.
    public var achievements: [Achievement]
    public var achievementsTotal: Int
    public var reviewSummary: ReviewSummary
    public var reviews: [Review]
    public var similar: [Game]
    public var controllerSupport: ControllerSupport?
    public var languages: [GameLanguage]
    public var protonDb: ProtonDbRating?
    public var playtimeMinutes: Int
    public var lastPlayedAt: Int64?
    public var manualPlaytime: Bool
    public var requirements: SystemRequirements?
    public var regions: [GameRegion]

    public init(
        game: Game,
        inLibrary: Bool,
        isFavorite: Bool,
        media: [GameMedia],
        stats: GameStats?,
        howLongToBeat: [HowLongToBeatEntry],
        achievements: [Achievement],
        achievementsTotal: Int,
        reviewSummary: ReviewSummary,
        reviews: [Review],
        similar: [Game] = [],
        controllerSupport: ControllerSupport? = nil,
        languages: [GameLanguage] = [],
        protonDb: ProtonDbRating? = nil,
        playtimeMinutes: Int = 0,
        lastPlayedAt: Int64? = nil,
        manualPlaytime: Bool = false,
        requirements: SystemRequirements? = nil,
        regions: [GameRegion] = []
    ) {
        self.game = game
        self.inLibrary = inLibrary
        self.isFavorite = isFavorite
        self.media = media
        self.stats = stats
        self.howLongToBeat = howLongToBeat
        self.achievements = achievements
        self.achievementsTotal = achievementsTotal
        self.reviewSummary = reviewSummary
        self.reviews = reviews
        self.similar = similar
        self.controllerSupport = controllerSupport
        self.languages = languages
        self.protonDb = protonDb
        self.playtimeMinutes = playtimeMinutes
        self.lastPlayedAt = lastPlayedAt
        self.manualPlaytime = manualPlaytime
        self.requirements = requirements
        self.regions = regions
    }
}

public struct SystemRequirements: Sendable, Hashable {
    public var minimumHtml: String?
    public var recommendedHtml: String?

    public init(minimumHtml: String?, recommendedHtml: String?) {
        self.minimumHtml = minimumHtml
        self.recommendedHtml = recommendedHtml
    }
}

public enum GameRegion: String, Sendable, CaseIterable { case usa, europe, japan, korea, asia }

public struct AchievementSet: Sendable, Hashable {
    public var id: Int64
    public var name: String?
    public var order: Int

    public init(id: Int64, name: String?, order: Int) {
        self.id = id
        self.name = name
        self.order = order
    }
}

public enum ControllerSupport: String, Sendable, CaseIterable { case full, partial }

public struct GameLanguage: Sendable, Hashable {
    public var name: String
    public var fullAudio: Bool

    public init(name: String, fullAudio: Bool) {
        self.name = name
        self.fullAudio = fullAudio
    }
}

public enum ProtonTier: String, Sendable, CaseIterable { case borked, bronze, silver, gold, platinum }

public enum DeckCompatibility: String, Sendable, CaseIterable { case verified, playable, unsupported, unknown }

public struct ProtonDbRating: Sendable, Hashable {
    public var tier: ProtonTier?
    public var scorePercent: Int?
    public var reports: Int?
    public var deck: DeckCompatibility

    public init(tier: ProtonTier?, scorePercent: Int?, reports: Int?, deck: DeckCompatibility) {
        self.tier = tier
        self.scorePercent = scorePercent
        self.reports = reports
        self.deck = deck
    }
}

public struct GameMedia: Sendable, Hashable {
    public var type: Kind
    public var thumbnailUrl: String
    /// Full-size image, or the video stream for `Kind.video`.
    public var fullUrl: String
    public var title: String?

    public init(type: Kind, thumbnailUrl: String, fullUrl: String, title: String? = nil) {
        self.type = type
        self.thumbnailUrl = thumbnailUrl
        self.fullUrl = fullUrl
        self.title = title
    }

    /// Kotlin's `GameMedia.Type`; renamed because `Type` clashes with Swift's metatype syntax.
    public enum Kind: String, Sendable, CaseIterable { case video, screenshot }
}

public struct GameStats: Sendable, Hashable {
    public var activePlayers: Int64
    /// Hydra's average review score (1–5), nil until someone reviews.
    public var rating: Double?
    public var reviewCount: Int
    /// Reviews per star score, keyed 1..5. Empty when the API doesn't provide it.
    public var scoreCounts: [Int: Int]

    public init(
        activePlayers: Int64,
        rating: Double?,
        reviewCount: Int,
        scoreCounts: [Int: Int] = [:]
    ) {
        self.activePlayers = activePlayers
        self.rating = rating
        self.reviewCount = reviewCount
        self.scoreCounts = scoreCounts
    }
}

public struct HowLongToBeatEntry: Sendable, Hashable {
    public var category: String
    /// As HowLongToBeat formats it, e.g. "47½ hours".
    public var durationLabel: String
    public var hours: Double?
    public var accuracyPercent: Int?

    public init(category: String, durationLabel: String, hours: Double?, accuracyPercent: Int?) {
        self.category = category
        self.durationLabel = durationLabel
        self.hours = hours
        self.accuracyPercent = accuracyPercent
    }
}

public struct Achievement: Sendable, Hashable {
    public var id: String
    public var name: String
    public var description: String?
    public var iconUrl: String
    public var lockedIconUrl: String?
    /// Hydra achievement points; the public API exposes points, not rarity.
    public var points: Int?
    public var rarityPercent: Double?
    public var unlockedAt: Int64?
    /// Spoiler achievement: its name and description stay covered until unlocked or revealed.
    public var hidden: Bool
    public var set: AchievementSet?
    public var souvenirUrl: String?
    public var unlockedWithoutDate: Bool

    public init(
        id: String,
        name: String,
        description: String?,
        iconUrl: String,
        lockedIconUrl: String?,
        points: Int?,
        rarityPercent: Double? = nil,
        unlockedAt: Int64? = nil,
        hidden: Bool = false,
        set: AchievementSet? = nil,
        souvenirUrl: String? = nil,
        unlockedWithoutDate: Bool = false
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.iconUrl = iconUrl
        self.lockedIconUrl = lockedIconUrl
        self.points = points
        self.rarityPercent = rarityPercent
        self.unlockedAt = unlockedAt
        self.hidden = hidden
        self.set = set
        self.souvenirUrl = souvenirUrl
        self.unlockedWithoutDate = unlockedWithoutDate
    }

    public var isRare: Bool {
        guard let rarityPercent else { return false }
        return rarityPercent < 10.0
    }

    public var isUnlocked: Bool { unlockedAt != nil || unlockedWithoutDate }
}

public struct ReviewSummary: Sendable, Hashable {
    public var average: Double?
    public var count: Int
    /// Reviews per star score, keyed 1..5. Empty when the API doesn't provide it.
    public var distribution: [Int: Int]

    public init(average: Double?, count: Int, distribution: [Int: Int] = [:]) {
        self.average = average
        self.count = count
        self.distribution = distribution
    }
}

/// Maps 1:1 to the API's `sortBy` values.
public enum ReviewSort: String, Sendable, CaseIterable {
    case mostVoted = "most_voted"
    case newest = "newest"
    case oldest = "oldest"
    case highestScore = "score_high"
    case lowestScore = "score_low"

    public var label: String {
        switch self {
        case .mostVoted: String(localized: "Most voted", bundle: #bundle)
        case .newest: String(localized: "Newest", bundle: #bundle)
        case .oldest: String(localized: "Oldest", bundle: #bundle)
        case .highestScore: String(localized: "Highest score", bundle: #bundle)
        case .lowestScore: String(localized: "Lowest score", bundle: #bundle)
        }
    }

    public var apiValue: String { rawValue }
}

public struct Review: Sendable, Hashable {
    public var id: String
    public var author: UserSummary
    public var game: GameSummary
    /// 1–5
    public var score: Int
    public var playtimeMinutes: Int
    public var createdAt: Int64
    /// Review body in the device language; may contain simple HTML (p, b, i, u, a).
    public var content: String
    public var upvotes: Int
    public var downvotes: Int
    public var replyCount: Int
    /// The body as its author wrote it; the same as `content` unless that's a translation.
    public var originalContent: String
    /// Language of `originalContent`, set only when `content` is a machine translation of it.
    public var originalLanguage: String?
    /// Your vote; nil when you haven't voted or are signed out.
    public var myVote: Vote?
    /// Written by the signed-in user.
    public var isOwn: Bool
    public var isBlocked: Bool
    public var recompilationName: String?

    /// `originalContent` defaults to `content` when left nil (Kotlin's default refers to another parameter).
    public init(
        id: String,
        author: UserSummary,
        game: GameSummary,
        score: Int,
        playtimeMinutes: Int,
        createdAt: Int64,
        content: String,
        upvotes: Int,
        downvotes: Int,
        replyCount: Int,
        originalContent: String? = nil,
        originalLanguage: String? = nil,
        myVote: Vote? = nil,
        isOwn: Bool = false,
        isBlocked: Bool = false,
        recompilationName: String? = nil
    ) {
        self.id = id
        self.author = author
        self.game = game
        self.score = score
        self.playtimeMinutes = playtimeMinutes
        self.createdAt = createdAt
        self.content = content
        self.upvotes = upvotes
        self.downvotes = downvotes
        self.replyCount = replyCount
        self.originalContent = originalContent ?? content
        self.originalLanguage = originalLanguage
        self.myVote = myVote
        self.isOwn = isOwn
        self.isBlocked = isBlocked
        self.recompilationName = recompilationName
    }

    public var isTranslated: Bool { originalLanguage != nil }

    public var tally: VoteTally { VoteTally(upvotes: upvotes, downvotes: downvotes, myVote: myVote) }

    public func withTally(tally: VoteTally) -> Review {
        var copy = self
        copy.upvotes = tally.upvotes
        copy.downvotes = tally.downvotes
        copy.myVote = tally.myVote
        return copy
    }
}

/// One page of a game's reviews; `totalCount` covers every page.
public struct ReviewPage: Sendable, Hashable {
    public var reviews: [Review]
    public var totalCount: Int
    /// Offset of the next page; nil on the last one.
    public var nextSkip: Int?

    public init(reviews: [Review], totalCount: Int, nextSkip: Int?) {
        self.reviews = reviews
        self.totalCount = totalCount
        self.nextSkip = nextSkip
    }
}

/// A reply under a review (an "answer" in the API); translated like reviews.
public struct ReviewReply: Sendable, Hashable {
    public var id: String
    public var author: UserSummary
    public var createdAt: Int64
    /// Reply body in the device language; may contain simple HTML.
    public var content: String
    public var upvotes: Int
    public var downvotes: Int
    public var originalContent: String
    public var originalLanguage: String?
    public var myVote: Vote?
    public var isOwn: Bool
    public var isBlocked: Bool

    /// `originalContent` defaults to `content` when left nil (Kotlin's default refers to another parameter).
    public init(
        id: String,
        author: UserSummary,
        createdAt: Int64,
        content: String,
        upvotes: Int,
        downvotes: Int,
        originalContent: String? = nil,
        originalLanguage: String? = nil,
        myVote: Vote? = nil,
        isOwn: Bool = false,
        isBlocked: Bool = false
    ) {
        self.id = id
        self.author = author
        self.createdAt = createdAt
        self.content = content
        self.upvotes = upvotes
        self.downvotes = downvotes
        self.originalContent = originalContent ?? content
        self.originalLanguage = originalLanguage
        self.myVote = myVote
        self.isOwn = isOwn
        self.isBlocked = isBlocked
    }

    public var tally: VoteTally { VoteTally(upvotes: upvotes, downvotes: downvotes, myVote: myVote) }

    public func withTally(tally: VoteTally) -> ReviewReply {
        var copy = self
        copy.upvotes = tally.upvotes
        copy.downvotes = tally.downvotes
        copy.myVote = tally.myVote
        return copy
    }
}

/// One page of a review's replies, oldest first; `totalCount` covers every page.
public struct ReplyPage: Sendable, Hashable {
    public var replies: [ReviewReply]
    public var totalCount: Int
    /// Offset of the next page; nil on the last one.
    public var nextSkip: Int?

    public init(replies: [ReviewReply], totalCount: Int, nextSkip: Int?) {
        self.replies = replies
        self.totalCount = totalCount
        self.nextSkip = nextSkip
    }
}

public enum Vote: String, Sendable, CaseIterable { case up, down }

/// Vote counts plus your own vote on a review or reply.
public struct VoteTally: Sendable, Hashable {
    public var upvotes: Int
    public var downvotes: Int
    public var myVote: Vote?

    public init(upvotes: Int, downvotes: Int, myVote: Vote?) {
        self.upvotes = upvotes
        self.downvotes = downvotes
        self.myVote = myVote
    }

    /// After tapping `vote`, as the API applies it: the same vote again takes it back, the other one switches.
    public func toggle(vote: Vote) -> VoteTally {
        let next: Vote? = myVote == vote ? nil : vote
        return VoteTally(
            upvotes: max(upvotes + change(kind: .up, next: next), 0),
            downvotes: max(downvotes + change(kind: .down, next: next), 0),
            myVote: next
        )
    }

    private func change(kind: Vote, next: Vote?) -> Int {
        (next == kind ? 1 : 0) - (myVote == kind ? 1 : 0)
    }
}

public enum ReviewReportReason: String, Sendable, CaseIterable {
    case hate, sexualContent, violence, spam, personalInformation, other
}

public enum ReviewReportResult: String, Sendable, CaseIterable {
    case sent, alreadyReported, rateLimited, gone, failed
}

/// Lightweight game reference used inside other entities.
public struct GameSummary: Sendable, Hashable {
    public var id: String
    public var title: String
    public var coverUrl: String

    public init(id: String, title: String, coverUrl: String) {
        self.id = id
        self.title = title
        self.coverUrl = coverUrl
    }

    public var isClassic: Bool { Game.isClassic(id: id) }
}
