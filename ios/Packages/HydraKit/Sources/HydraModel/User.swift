import Foundation

public struct UserSummary: Sendable, Hashable {
    public var id: String
    public var displayName: String
    /// Remote avatar; nil falls back to a monogram tile.
    public var avatarUrl: String?
    public var isCloudSubscriber: Bool

    public init(id: String, displayName: String, avatarUrl: String?, isCloudSubscriber: Bool) {
        self.id = id
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.isCloudSubscriber = isCloudSubscriber
    }
}

/// `unknown` when we can't see it (anonymous access to someone else's profile).
public enum Presence: String, Sendable, CaseIterable { case inGame, online, offline, unknown }

public struct CurrentGame: Sendable, Hashable {
    public var game: GameSummary
    public var sessionMinutes: Int
    public var iconUrl: String?

    public init(game: GameSummary, sessionMinutes: Int, iconUrl: String? = nil) {
        self.game = game
        self.sessionMinutes = sessionMinutes
        self.iconUrl = iconUrl
    }
}

public struct Friend: Sendable, Hashable {
    public var user: UserSummary
    public var presence: Presence
    public var currentGame: CurrentGame?
    /// Profile banner shown behind the friend row; Hydra Cloud only.
    public var bannerUrl: String?

    public init(user: UserSummary, presence: Presence, currentGame: CurrentGame?, bannerUrl: String? = nil) {
        self.user = user
        self.presence = presence
        self.currentGame = currentGame
        self.bannerUrl = bannerUrl
    }
}

public struct FriendRequest: Sendable, Hashable {
    public var id: String
    public var user: UserSummary
    public var direction: Direction
    public var createdAt: Int64

    public init(id: String, user: UserSummary, direction: Direction, createdAt: Int64) {
        self.id = id
        self.user = user
        self.direction = direction
        self.createdAt = createdAt
    }

    public enum Direction: String, Sendable, CaseIterable { case received, sent }
}

/// Relationship between the signed-in user and the profile being viewed.
/// `unknown` for real Hydra users the mocked account can't befriend yet.
///
/// Kotlin's `Self` and `None` are `myself` and `unrelated`: `Self` and `.none` clash with Swift.
public enum Relation: String, Sendable, CaseIterable {
    case myself, friends, unrelated, requestSent, requestReceived, unknown
}

public struct ProfileStats: Sendable, Hashable {
    public var games: Int
    public var playtimeHours: Int
    public var friends: Int
    /// "Top 3%" rank for playtime; nil when the API didn't rank it.
    public var playtimeTopPercent: Double?
    /// Achievements and Hydra points are only shared by Hydra Cloud subscribers; nil otherwise.
    public var achievementsUnlocked: Int?
    public var points: Int64?
    public var pointsTopPercent: Double?
    public var karma: Int?

    public init(
        games: Int,
        playtimeHours: Int,
        friends: Int,
        playtimeTopPercent: Double? = nil,
        achievementsUnlocked: Int? = nil,
        points: Int64? = nil,
        pointsTopPercent: Double? = nil,
        karma: Int? = nil
    ) {
        self.games = games
        self.playtimeHours = playtimeHours
        self.friends = friends
        self.playtimeTopPercent = playtimeTopPercent
        self.achievementsUnlocked = achievementsUnlocked
        self.points = points
        self.pointsTopPercent = pointsTopPercent
        self.karma = karma
    }
}

public struct RecentGame: Sendable, Hashable {
    public var game: GameSummary
    public var playtimeMinutes: Int
    public var lastPlayedAt: Int64
    public var achievementsUnlocked: Int
    public var achievementsTotal: Int
    public var isPlayingNow: Bool
    public var hasCustomCover: Bool

    public init(
        game: GameSummary,
        playtimeMinutes: Int,
        lastPlayedAt: Int64,
        achievementsUnlocked: Int,
        achievementsTotal: Int,
        isPlayingNow: Bool,
        hasCustomCover: Bool = false
    ) {
        self.game = game
        self.playtimeMinutes = playtimeMinutes
        self.lastPlayedAt = lastPlayedAt
        self.achievementsUnlocked = achievementsUnlocked
        self.achievementsTotal = achievementsTotal
        self.isPlayingNow = isPlayingNow
        self.hasCustomCover = hasCustomCover
    }
}

public struct Souvenir: Sendable, Hashable {
    public var id: String
    public var game: GameSummary
    public var achievementName: String
    public var achievementDescription: String?
    public var achievementIconUrl: String
    public var screenshotUrl: String
    public var likes: Int
    public var capturedAt: Int64
    public var unlockedAt: Int64
    public var likedByMe: Bool
    public var isRare: Bool
    /// The achievement that completed the game.
    public var isPlatinum: Bool
    /// Achievements unlocked in the same moment, besides the main one.
    public var otherAchievements: Int
    public var visibility: ProfileVisibility?
    public var isAdultOnly: Bool
    public var gameIconUrl: String?

    public init(
        id: String,
        game: GameSummary,
        achievementName: String,
        achievementDescription: String?,
        achievementIconUrl: String,
        screenshotUrl: String,
        likes: Int,
        capturedAt: Int64,
        unlockedAt: Int64,
        likedByMe: Bool = false,
        isRare: Bool = false,
        isPlatinum: Bool = false,
        otherAchievements: Int = 0,
        visibility: ProfileVisibility? = nil,
        isAdultOnly: Bool = false,
        gameIconUrl: String? = nil
    ) {
        self.id = id
        self.game = game
        self.achievementName = achievementName
        self.achievementDescription = achievementDescription
        self.achievementIconUrl = achievementIconUrl
        self.screenshotUrl = screenshotUrl
        self.likes = likes
        self.capturedAt = capturedAt
        self.unlockedAt = unlockedAt
        self.likedByMe = likedByMe
        self.isRare = isRare
        self.isPlatinum = isPlatinum
        self.otherAchievements = otherAchievements
        self.visibility = visibility
        self.isAdultOnly = isAdultOnly
        self.gameIconUrl = gameIconUrl
    }
}

/// Server-side souvenir orders, as on desktop.
public enum SouvenirSort: String, Sendable, CaseIterable { case recent, oldest, rarest }

public struct SouvenirPage: Sendable, Hashable {
    public var souvenirs: [Souvenir]
    public var total: Int
    /// Where the next page starts; nil at the end.
    public var nextSkip: Int?
    public var hidden: SouvenirsHidden?
    public var limitReached: Bool

    public init(
        souvenirs: [Souvenir],
        total: Int,
        nextSkip: Int?,
        hidden: SouvenirsHidden? = nil,
        limitReached: Bool = false
    ) {
        self.souvenirs = souvenirs
        self.total = total
        self.nextSkip = nextSkip
        self.hidden = hidden
        self.limitReached = limitReached
    }
}

public enum SouvenirsHidden: String, Sendable, CaseIterable { case friendsOnly, `private` }

public struct Badge: Sendable, Hashable {
    public var name: String
    public var title: String
    public var description: String
    /// PNG, WebP or animated GIF on the Hydra CDN.
    public var imageUrl: String
    /// 0 when the API didn't say.
    public var unlockedAt: Int64

    public init(name: String, title: String, description: String, imageUrl: String, unlockedAt: Int64) {
        self.name = name
        self.title = title
        self.description = description
        self.imageUrl = imageUrl
        self.unlockedAt = unlockedAt
    }
}

public struct UserProfile: Sendable, Hashable {
    public var user: UserSummary
    public var backgroundUrl: String?
    /// Only known for your own profile.
    public var friendCode: String?
    public var presence: Presence
    public var currentGame: CurrentGame?
    public var stats: ProfileStats
    public var relation: Relation
    public var recentGames: [RecentGame]
    public var reviews: [Review]
    public var souvenirs: [Souvenir]
    public var bio: String
    /// The owner hides library, reviews and souvenirs from this viewer.
    public var isPrivate: Bool
    /// Newest first. Shown even on private profiles.
    public var badges: [Badge]
    /// A few of their friends, as the profile shares them; `ProfileStats.friends` counts them all.
    public var friends: [Friend]
    /// All souvenirs, of which `souvenirs` is the first page.
    public var souvenirsTotal: Int
    public var souvenirsHidden: SouvenirsHidden?
    public var souvenirsLimitReached: Bool

    /// `souvenirsTotal` defaults to `souvenirs.count` when left nil (Kotlin's default refers to another parameter).
    public init(
        user: UserSummary,
        backgroundUrl: String?,
        friendCode: String?,
        presence: Presence,
        currentGame: CurrentGame?,
        stats: ProfileStats,
        relation: Relation,
        recentGames: [RecentGame],
        reviews: [Review],
        souvenirs: [Souvenir],
        bio: String = "",
        isPrivate: Bool = false,
        badges: [Badge] = [],
        friends: [Friend] = [],
        souvenirsTotal: Int? = nil,
        souvenirsHidden: SouvenirsHidden? = nil,
        souvenirsLimitReached: Bool = false
    ) {
        self.user = user
        self.backgroundUrl = backgroundUrl
        self.friendCode = friendCode
        self.presence = presence
        self.currentGame = currentGame
        self.stats = stats
        self.relation = relation
        self.recentGames = recentGames
        self.reviews = reviews
        self.souvenirs = souvenirs
        self.bio = bio
        self.isPrivate = isPrivate
        self.badges = badges
        self.friends = friends
        self.souvenirsTotal = souvenirsTotal ?? souvenirs.count
        self.souvenirsHidden = souvenirsHidden
        self.souvenirsLimitReached = souvenirsLimitReached
    }
}

/// Profile library orders, as on desktop. `achievements` needs the owner's Hydra Cloud.
public enum ProfileLibrarySort: String, Sendable, CaseIterable { case playedRecently, playtime, achievements }

/// The desktop's platform filter: everything, PC games (Steam and Epic) or classics.
public enum ProfileLibraryPlatform: String, Sendable, CaseIterable { case all, pc, classics }

public struct ProfileLibraryPage: Sendable, Hashable {
    public var games: [LibraryGame]
    /// Pinned games, in pin order; the same with every page.
    public var pinned: [LibraryGame]
    /// All games matching the filter, when the API says.
    public var total: Int?
    public var nextSkip: Int?

    public init(games: [LibraryGame], pinned: [LibraryGame], total: Int?, nextSkip: Int?) {
        self.games = games
        self.pinned = pinned
        self.total = total
        self.nextSkip = nextSkip
    }
}

public struct FriendPage: Sendable, Hashable {
    public var friends: [Friend]
    public var total: Int
    public var nextSkip: Int?

    public init(friends: [Friend], total: Int, nextSkip: Int?) {
        self.friends = friends
        self.total = total
        self.nextSkip = nextSkip
    }
}

/// Why a profile or souvenir is reported, as on desktop.
public enum ReportReason: String, Sendable, CaseIterable { case hate, sexualContent, violence, spam, other }

public struct CloudSubscription: Sendable, Hashable {
    public var expiresAt: Int64
    public var active: Bool
    public var renewing: Bool

    public init(expiresAt: Int64, active: Bool, renewing: Bool) {
        self.expiresAt = expiresAt
        self.active = active
        self.renewing = renewing
    }
}

public enum ProfileVisibility: String, Sendable, CaseIterable {
    case `public`, friendsOnly, `private`

    public var label: String {
        switch self {
        case .public: String(localized: "Public", bundle: #bundle)
        case .friendsOnly: String(localized: "Friends only", bundle: #bundle)
        case .private: String(localized: "Private", bundle: #bundle)
        }
    }
}

public enum CommentsPolicy: String, Sendable, CaseIterable { case everyone, friends, nobody }

public struct UserSettings: Sendable, Hashable {
    public var profileVisibility: ProfileVisibility
    public var appVersion: String
    public var cloud: CloudSubscription?
    public var souvenirsVisibility: ProfileVisibility?
    public var screenshotsVisibility: ProfileVisibility?
    public var screenshotCommentsPolicy: CommentsPolicy?
    public var allowCloudGifts: Bool
    public var username: String?
    public var email: String?

    public init(
        profileVisibility: ProfileVisibility,
        appVersion: String,
        cloud: CloudSubscription?,
        souvenirsVisibility: ProfileVisibility? = nil,
        screenshotsVisibility: ProfileVisibility? = nil,
        screenshotCommentsPolicy: CommentsPolicy? = nil,
        allowCloudGifts: Bool = true,
        username: String? = nil,
        email: String? = nil
    ) {
        self.profileVisibility = profileVisibility
        self.appVersion = appVersion
        self.cloud = cloud
        self.souvenirsVisibility = souvenirsVisibility
        self.screenshotsVisibility = screenshotsVisibility
        self.screenshotCommentsPolicy = screenshotCommentsPolicy
        self.allowCloudGifts = allowCloudGifts
        self.username = username
        self.email = email
    }
}

public struct BlockedUser: Sendable, Hashable {
    public var user: UserSummary
    public var blockedAt: Int64

    public init(user: UserSummary, blockedAt: Int64) {
        self.user = user
        self.blockedAt = blockedAt
    }
}

public enum ProfileEditResult: String, Sendable, CaseIterable {
    case saved, failed, needsCloud, tooLarge, unsupported, unreadable
}

public enum ProfileTextLimits {
    public static let bioLength = 255
}

public enum ProfileImageLimits {
    public static let avatarBytes = 10 * 1024 * 1024
    public static let bannerBytes = 20 * 1024 * 1024
}
