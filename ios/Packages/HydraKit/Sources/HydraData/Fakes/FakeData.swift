import Foundation
import HydraModel

/// Seeded sample data shared by the fake repositories, for previews and view-model tests.
/// Ids, dates and counts are fixed so tests can assert on them.
public enum FakeData {
    /// A fixed "now" (2025-12-15 12:00 UTC) in milliseconds, so sample timestamps never drift.
    public static let now: Int64 = 1_765_800_000_000
    public static let hour: Int64 = 3_600_000
    public static let day: Int64 = 86_400_000

    // MARK: Users

    public static let me = UserSummary(id: "u-me", displayName: "Player One", avatarUrl: nil, isCloudSubscriber: true)
    public static let ana = UserSummary(id: "u-ana", displayName: "Ana", avatarUrl: nil, isCloudSubscriber: false)
    public static let bruno = UserSummary(id: "u-bruno", displayName: "Bruno", avatarUrl: nil, isCloudSubscriber: true)
    public static let carla = UserSummary(id: "u-carla", displayName: "Carla", avatarUrl: nil, isCloudSubscriber: false)
    public static let stranger = UserSummary(id: "u-dan", displayName: "Dan", avatarUrl: nil, isCloudSubscriber: false)
    /// Added after the first five so existing ids and positions stay put. In a game right now.
    public static let marina = UserSummary(id: "u-marina", displayName: "Marina", avatarUrl: nil, isCloudSubscriber: true)
    /// A rich public profile: avatar, badges, friends, souvenirs. A stranger to you.
    public static let lena = UserSummary(
        id: "u-lena", displayName: "Lena", avatarUrl: "https://avatars.steamstatic.com/fef49e7fa7e1997310d705b2a6158ff8dc1cdfeb_full.jpg",
        isCloudSubscriber: true
    )
    /// You sent them a friend request.
    public static let theo = UserSummary(id: "u-theo", displayName: "Theo", avatarUrl: nil, isCloudSubscriber: false)
    /// You blocked them: their profile is gone for you.
    public static let vera = UserSummary(id: "u-vera", displayName: "Vera", avatarUrl: nil, isCloudSubscriber: false)
    public static let users = [me, ana, bruno, carla, stranger, marina, lena, theo, vera]

    /// Lena's other friends: real players she knows, but not in `users` (no friend code to find them by).
    public static let lenaCircle = [
        UserSummary(id: "u-iris", displayName: "Iris", avatarUrl: nil, isCloudSubscriber: true),
        UserSummary(id: "u-jonas", displayName: "Jonas", avatarUrl: nil, isCloudSubscriber: false),
        UserSummary(id: "u-kai", displayName: "Kai", avatarUrl: nil, isCloudSubscriber: false),
        UserSummary(id: "u-mila", displayName: "Mila", avatarUrl: nil, isCloudSubscriber: true),
    ]

    // MARK: Games

    private static func steamCover(_ appId: String) -> String {
        "https://shared.steamstatic.com/store_item_assets/steam/apps/\(appId)/library_600x900.jpg"
    }

    private static func steamHero(_ appId: String) -> String {
        "https://shared.steamstatic.com/store_item_assets/steam/apps/\(appId)/library_hero.jpg"
    }

    public static let witcher = Game(
        id: "steam:292030", title: "The Witcher 3: Wild Hunt", coverUrl: steamCover("292030"),
        heroUrl: steamHero("292030"), genres: ["RPG", "Open World"], developer: "CD PROJEKT RED",
        publisher: "CD PROJEKT RED", releaseDate: "2015-05-18", releaseYear: 2015,
        description: "Hunt monsters for coin across a war-torn continent.", pegi: PegiRating(age: 18)
    )
    public static let eldenRing = Game(
        id: "steam:1245620", title: "ELDEN RING", coverUrl: steamCover("1245620"),
        heroUrl: steamHero("1245620"), genres: ["Action", "RPG"], developer: "FromSoftware",
        publisher: "Bandai Namco", releaseDate: "2022-02-25", releaseYear: 2022,
        description: "Rise, Tarnished, and be guided by grace.", pegi: PegiRating(age: 16)
    )
    public static let hades = Game(
        id: "steam:1145360", title: "Hades", coverUrl: steamCover("1145360"),
        heroUrl: steamHero("1145360"), genres: ["Roguelike", "Action"], developer: "Supergiant Games",
        publisher: "Supergiant Games", releaseDate: "2020-09-17", releaseYear: 2020,
        description: "Defy the god of the dead as you hack and slash out of the Underworld."
    )
    public static let celeste = Game(
        id: "steam:504230", title: "Celeste", coverUrl: steamCover("504230"),
        heroUrl: steamHero("504230"), genres: ["Platformer", "Indie"], developer: "Maddy Makes Games",
        publisher: "Maddy Makes Games", releaseDate: "2018-01-25", releaseYear: 2018,
        description: "Help Madeline survive her inner demons on the climb up Celeste Mountain."
    )
    public static let classic = Game(
        id: "launchbox:1001", title: "Super Metroid", coverUrl: "https://cdn.losbroxas.org/launchbox/resized/w512/r2_4f09af04-78b8-43e9-97a9-a8d9c4bb0b85.jpg.webp",
        genres: ["Action", "Adventure"], developer: "Nintendo R&D1", publisher: "Nintendo", releaseYear: 1994,
        description: "Samus Aran returns to planet Zebes to recover the last Metroid. Explore a vast underground world, find new powers and face Mother Brain once more.", pegi: PegiRating(age: 7),
        platform: "Super Nintendo Entertainment System"
    )
    // The rest of the catalogue, after the first five so their positions stay put.
    public static let hollowKnight = Game(
        id: "steam:367520", title: "Hollow Knight", coverUrl: steamCover("367520"),
        heroUrl: steamHero("367520"), genres: ["Metroidvania", "Indie"], developer: "Team Cherry",
        publisher: "Team Cherry", releaseDate: "2017-02-24", releaseYear: 2017,
        description: "Descend into the ruined kingdom of Hallownest and uncover its secrets."
    )
    public static let stardew = Game(
        id: "steam:413150", title: "Stardew Valley", coverUrl: steamCover("413150"),
        heroUrl: steamHero("413150"), genres: ["Simulation", "Indie"], developer: "ConcernedApe",
        publisher: "ConcernedApe", releaseDate: "2016-02-26", releaseYear: 2016,
        description: "Inherit your grandfather's farm and make it thrive."
    )
    public static let discoElysium = Game(
        id: "steam:632470", title: "Disco Elysium - The Final Cut", coverUrl: steamCover("632470"),
        heroUrl: steamHero("632470"), genres: ["RPG", "Detective"], developer: "ZA/UM",
        publisher: "ZA/UM", releaseDate: "2021-03-30", releaseYear: 2021,
        description: "A groundbreaking role-playing game where you are a detective with a unique skill system.",
        pegi: PegiRating(age: 18)
    )
    public static let cyberpunk = Game(
        id: "steam:1091500", title: "Cyberpunk 2077", coverUrl: steamCover("1091500"),
        heroUrl: steamHero("1091500"), genres: ["Action", "RPG", "Open World"], developer: "CD PROJEKT RED",
        publisher: "CD PROJEKT RED", releaseDate: "2020-12-10", releaseYear: 2020,
        description: "An open-world action-adventure story set in Night City.", pegi: PegiRating(age: 18)
    )
    public static let baldursGate = Game(
        id: "steam:1086940", title: "Baldur's Gate 3", coverUrl: steamCover("1086940"),
        heroUrl: steamHero("1086940"), genres: ["RPG", "Strategy"], developer: "Larian Studios",
        publisher: "Larian Studios", releaseDate: "2023-08-03", releaseYear: 2023,
        description: "Gather your party and return to the Forgotten Realms in a tale of fellowship and betrayal.",
        pegi: PegiRating(age: 18)
    )
    public static let portal2 = Game(
        id: "steam:620", title: "Portal 2", coverUrl: steamCover("620"),
        heroUrl: steamHero("620"), genres: ["Puzzle", "Co-op"], developer: "Valve",
        publisher: "Valve", releaseDate: "2011-04-19", releaseYear: 2011,
        description: "The sequel to the acclaimed Portal, with new puzzles and a cooperative mode."
    )
    public static let deadCells = Game(
        id: "steam:588650", title: "Dead Cells", coverUrl: steamCover("588650"),
        heroUrl: steamHero("588650"), genres: ["Roguelike", "Action", "Platformer"], developer: "Motion Twin",
        publisher: "Evil Empire", releaseDate: "2018-08-06", releaseYear: 2018,
        description: "A roguelite-metroidvania where you slash your way through a constantly changing castle."
    )
    public static let chronoTrigger = Game(
        id: "launchbox:1002", title: "Chrono Trigger", coverUrl: "https://cdn.losbroxas.org/launchbox/resized/w512/5db08b42-02db-4a10-b073-6a44abf60720.jpg.webp",
        genres: ["RPG"], developer: "Square", releaseYear: 1995, platform: "Super Nintendo Entertainment System"
    )
    public static let sonic2 = Game(
        id: "launchbox:1003", title: "Sonic the Hedgehog 2", coverUrl: "https://cdn.losbroxas.org/launchbox/resized/w512/49fe9a2b-9ada-4c6b-a258-440f918e40ae.png.webp",
        genres: ["Platformer", "Action"], developer: "Backbone Entertainment", releaseYear: 2011, platform: "Sony Playstation 3"
    )

    public static let games = [witcher, eldenRing, hades, celeste, classic]
        + [hollowKnight, stardew, discoElysium, cyberpunk, baldursGate, portal2, deadCells, chronoTrigger, sonic2]

    public static func summary(_ game: Game) -> GameSummary {
        GameSummary(id: game.id, title: game.title, coverUrl: game.coverUrl)
    }

    // MARK: Library

    public static func libraryGame(
        _ game: Game, minutes: Int, unlocked: Int, total: Int,
        favorite: Bool = false, collectionIds: Set<String> = []
    ) -> LibraryGame {
        LibraryGame(
            game: game, playtimeMinutes: minutes, lastPlayedAt: now - day, achievementsUnlocked: unlocked,
            achievementsTotal: total, isFavorite: favorite, collectionIds: collectionIds,
            platform: game.platform,
            defaultArtwork: LibraryArtwork(cover: game.coverUrl, hero: game.heroUrl, logo: game.logoUrl, icon: game.iconUrl)
        )
    }

    public static let collections = [GameCollection(id: "c-rpg", name: "RPGs"), GameCollection(id: "c-backlog", name: "Backlog")]

    public static let libraryGames = [
        libraryGame(witcher, minutes: 5_400, unlocked: 40, total: 78, favorite: true, collectionIds: ["c-rpg"]),
        libraryGame(eldenRing, minutes: 3_120, unlocked: 22, total: 42, collectionIds: ["c-rpg"]),
        libraryGame(hades, minutes: 900, unlocked: 12, total: 49),
        libraryGame(classic, minutes: 240, unlocked: 3, total: 20),
    ]

    // MARK: Reviews

    public static let reviews = [
        Review(
            id: "rv-1", author: ana, game: summary(witcher), score: 5, playtimeMinutes: 7_200,
            createdAt: now - 3 * day, content: "Best open world I have ever played.", upvotes: 14, downvotes: 1, replyCount: 1
        ),
        Review(
            id: "rv-2", author: bruno, game: summary(witcher), score: 4, playtimeMinutes: 2_400,
            createdAt: now - 9 * day, content: "Great story, clunky combat.", upvotes: 6, downvotes: 2, replyCount: 0
        ),
    ]

    public static let replies = [
        ReviewReply(id: "rp-1", author: bruno, createdAt: now - 2 * day, content: "Agree, the Bloody Baron quest alone is worth it.", upvotes: 3, downvotes: 0),
    ]

    /// Nine more replies on `rv-1`, after `replies`, so its thread has ten and pages. From four
    /// people and you, with votes, a downvoted one and a long one.
    public static let moreReplies: [ReviewReply] = {
        func reply(_ n: Int, _ author: UserSummary, _ text: String, hoursAgo: Int64, up: Int = 0, down: Int = 0, own: Bool = false) -> ReviewReply {
            ReviewReply(id: "rp-\(n)", author: author, createdAt: now - hoursAgo * hour, content: text, upvotes: up, downvotes: down, isOwn: own)
        }
        return [
            reply(2, me, "Same here. I only started because of this review.", hoursAgo: 40, up: 1, own: true),
            reply(3, carla, "The Bloody Baron is the best quest in any RPG, fight me.", hoursAgo: 36, up: 8, down: 2),
            reply(4, marina, "Skip the Gwent tournament if you can't stand it, the story doesn't need it.", hoursAgo: 30, up: 2),
            reply(5, ana, "Gwent is half the fun!", hoursAgo: 29, up: 4, down: 5),
            reply(6, bruno, "Played it on a Steam Deck over the winter. Held up better than I expected, but I turned the foliage down.", hoursAgo: 22, up: 3),
            reply(7, lena, "Blood and Wine alone is the size of most games. Do it before the main story ends if you can.", hoursAgo: 18, up: 12),
            reply(8, carla, "Does the next-gen patch change the combat at all?", hoursAgo: 9),
            reply(9, marina, "Not the combat, but the lighting is a lot nicer. Same clunky signs.", hoursAgo: 7, up: 1),
            reply(10, ana, String(repeating: "Honestly the whole thing is a masterclass in side quests. ", count: 6), hoursAgo: 2, up: 5),
        ]
    }()

    /// Review id to its replies, oldest first: `rv-1` has ten.
    public static let replyThreads: [String: [ReviewReply]] = ["rv-1": replies + moreReplies]

    // MARK: Game details

    /// The page for `game` as if the seeded library were yours. `FakeCatalogueRepository` given a
    /// library works it out from the live library and session instead.
    public static func details(for game: Game) -> GameDetails {
        details(for: game, inLibrary: libraryGames.contains { $0.includes(gameId: game.id) }, isFavorite: false)
    }

    public static func details(for game: Game, inLibrary: Bool, isFavorite: Bool) -> GameDetails {
        GameDetails(
            game: game, inLibrary: inLibrary, isFavorite: isFavorite,
            media: [GameMedia(type: .screenshot, thumbnailUrl: game.heroUrl ?? game.coverUrl, fullUrl: game.heroUrl ?? game.coverUrl, title: "Screenshot")],
            stats: GameStats(activePlayers: 12_345, rating: 4.6, reviewCount: 2, scoreCounts: [5: 1, 4: 1]),
            howLongToBeat: [HowLongToBeatEntry(category: "Main Story", durationLabel: "51½ hours", hours: 51.5, accuracyPercent: 90)],
            achievements: achievements(for: game),
            achievementsTotal: achievements(for: game).count,
            reviewSummary: ReviewSummary(average: 4.5, count: 2, distribution: [5: 1, 4: 1]),
            reviews: reviews.map { var review = $0; review.game = summary(game); return review },
            similar: games.filter { $0.id != game.id }.prefix(3).map { $0 }
        )
    }

    static func details(for game: Game, in library: [LibraryGame]) -> GameDetails {
        let entry = library.first { $0.includes(gameId: game.id) }
        var details = details(for: game, inLibrary: entry != nil, isFavorite: entry?.isFavorite ?? false)
        guard let entry else { return details }
        if entry.hasManuallyUpdatedPlaytime {
            details.playtimeMinutes = entry.playtimeMinutes
            details.manualPlaytime = true
        }
        details.game.heroUrl = entry.customArtwork.hero ?? details.game.heroUrl
        details.game.logoUrl = entry.customArtwork.logo ?? details.game.logoUrl
        if entry.achievementsUnlocked == 0 {
            for index in details.achievements.indices {
                details.achievements[index].unlockedAt = nil
                details.achievements[index].unlockedWithoutDate = false
            }
        }
        return details
    }

    /// Achievements as the game page lists them. `a1` and `a2` come first and are the seeded pair; the
    /// rest add what the screens have states for: spoilers (`hidden`), locked and unlocked, achievement
    /// sets, rarities from rare to common, and one unlocked without a date.
    public static func achievements(for game: Game) -> [Achievement] {
        let base = AchievementSet(id: 1, name: "Base game", order: 0)
        let expansion = AchievementSet(id: 2, name: "Blood and Wine", order: 1)
        return [
            Achievement(id: "a1", name: "First Steps", description: "Finish the prologue.", iconUrl: game.coverUrl, lockedIconUrl: nil, points: 10, rarityPercent: 80, unlockedAt: now - 20 * day),
            Achievement(id: "a2", name: "Completionist", description: "Do everything.", iconUrl: game.coverUrl, lockedIconUrl: nil, points: 100, rarityPercent: 2),
            Achievement(id: "a3", name: "Monster Hunter", description: "Defeat 25 monsters.", iconUrl: game.coverUrl, lockedIconUrl: nil, points: 20, rarityPercent: 46, unlockedAt: now - 12 * day, set: base),
            Achievement(id: "a4", name: "The Quiet Ending", description: "Reach the ending nobody expects.", iconUrl: game.coverUrl, lockedIconUrl: nil, points: 50, rarityPercent: 1.5, hidden: true, set: base),
            Achievement(id: "a5", name: "Hidden Cache", description: "Find the cache behind the waterfall.", iconUrl: game.coverUrl, lockedIconUrl: nil, points: 30, rarityPercent: 8, unlockedAt: now - 5 * day, hidden: true, set: base),
            Achievement(id: "a6", name: "Old Save", description: "Imported from an older save.", iconUrl: game.coverUrl, lockedIconUrl: nil, points: 10, rarityPercent: 61, set: base, unlockedWithoutDate: true),
            Achievement(id: "a7", name: "Vineyard Owner", description: "Restore the vineyard.", iconUrl: game.coverUrl, lockedIconUrl: nil, points: 25, rarityPercent: 33, unlockedAt: now - 2 * day, set: expansion),
            Achievement(id: "a8", name: "The Last Toast", description: "Learn what happened to the Duke.", iconUrl: game.coverUrl, lockedIconUrl: nil, points: 40, rarityPercent: 4, hidden: true, set: expansion),
            Achievement(id: "a9", name: "Grand Tour", description: "Visit every region of the expansion.", iconUrl: game.coverUrl, lockedIconUrl: nil, points: 15, rarityPercent: 19, set: expansion),
        ]
    }

    /// You against `friend` on `game`: each of you has unlocked a different slice, so every row kind
    /// shows (both, only you, only them, neither). Their hidden ones stay hidden until they unlock them.
    public static func comparison(for game: Game, friend: UserSummary) -> AchievementComparison {
        let list = achievements(for: game)
        let theirs: Set<String> = ["a1", "a3", "a4", "a7", "a9"]
        let rows = list.map { achievement in
            ComparedAchievement(
                key: achievement.id, name: achievement.name, description: achievement.description, iconUrl: achievement.iconUrl,
                hidden: achievement.hidden, points: achievement.points, rarityPercent: achievement.rarityPercent, set: achievement.set,
                mine: ComparedUnlock(unlocked: achievement.unlockedAt != nil || achievement.unlockedWithoutDate, at: achievement.unlockedAt, hardcoreAt: nil),
                theirs: theirs.contains(achievement.id)
                    ? ComparedUnlock(unlocked: true, at: now - Int64(theirs.sorted().firstIndex(of: achievement.id)! + 1) * 3 * day, hardcoreAt: nil)
                    : ComparedUnlock(unlocked: false, at: nil, hardcoreAt: nil)
            )
        }
        func player(_ name: String, _ avatar: String?, _ unlocked: (ComparedAchievement) -> Bool) -> ComparedPlayer {
            let mine = rows.filter(unlocked)
            return ComparedPlayer(name: name, avatarUrl: avatar, unlocked: mine.count, total: rows.count, points: mine.reduce(0) { $0 + ($1.points ?? 0) })
        }
        return AchievementComparison(
            pointsTotal: rows.reduce(0) { $0 + ($1.points ?? 0) },
            owner: player(me.displayName, me.avatarUrl) { $0.mine?.unlocked == true },
            target: player(friend.displayName, friend.avatarUrl) { $0.theirs.unlocked },
            achievements: rows
        )
    }

    // MARK: Profiles

    static func friendCode(of user: UserSummary) -> String { "\(user.id.uppercased().filter(\.isLetter))1234" }

    public static func profile(for user: UserSummary, relation: Relation = .friends) -> UserProfile {
        if user.id == lena.id { return lenaProfile(relation: relation) }
        return UserProfile(
            user: user, backgroundUrl: nil, friendCode: friendCode(of: user),
            presence: user.id == marina.id ? .inGame : .online,
            currentGame: user.id == marina.id ? marinaGame : nil,
            stats: ProfileStats(games: libraryGames.count, playtimeHours: 150, friends: 3, achievementsUnlocked: 77),
            relation: user.id == me.id ? .myself : relation,
            recentGames: libraryGames.prefix(2).map {
                RecentGame(game: summary($0.game), playtimeMinutes: $0.playtimeMinutes, lastPlayedAt: now - day,
                           achievementsUnlocked: $0.achievementsUnlocked, achievementsTotal: $0.achievementsTotal, isPlayingNow: false)
            },
            reviews: reviews.filter { $0.author.id == user.id },
            souvenirs: [], bio: "Playing too many games.", friends: [], souvenirsTotal: 0
        )
    }

    /// Lena's profile: avatar, a Cloud subscriber's stats, badges (newest first), seven friends, souvenirs.
    private static func lenaProfile(relation: Relation) -> UserProfile {
        func badge(_ name: String, _ title: String, _ description: String, art: Game, daysAgo: Int64) -> Badge {
            Badge(name: name, title: title, description: description, imageUrl: art.coverUrl, unlockedAt: now - daysAgo * day)
        }
        func souvenir(_ id: String, _ game: Game, _ name: String, _ detail: String, daysAgo: Int64, likes: Int, rare: Bool) -> Souvenir {
            Souvenir(
                id: id, game: summary(game), achievementName: name, achievementDescription: detail,
                achievementIconUrl: game.coverUrl, screenshotUrl: game.heroUrl ?? game.coverUrl, likes: likes,
                capturedAt: now - daysAgo * day, unlockedAt: now - daysAgo * day, isRare: rare
            )
        }
        let souvenirs = [
            souvenir("sv-lena-1", eldenRing, "Elden Lord", "Become the Elden Lord.", daysAgo: 3, likes: 21, rare: true),
            souvenir("sv-lena-2", hades, "Escaped the Underworld", "Beat Hades for the first time.", daysAgo: 12, likes: 7, rare: false),
        ]
        let circle = lenaCircle.enumerated().map { index, user in
            Friend(user: user, presence: index == 0 ? .online : .offline, currentGame: nil)
        }
        return UserProfile(
            user: lena, backgroundUrl: nil, friendCode: friendCode(of: lena), presence: .online, currentGame: nil,
            stats: ProfileStats(
                games: 42, playtimeHours: 1_210, friends: 7, playtimeTopPercent: 3, achievementsUnlocked: 640,
                points: 18_450, pointsTopPercent: 5, karma: 120
            ),
            relation: relation,
            recentGames: [
                RecentGame(game: summary(eldenRing), playtimeMinutes: 9_800, lastPlayedAt: now - hour, achievementsUnlocked: 38, achievementsTotal: 42, isPlayingNow: false),
                RecentGame(game: summary(hades), playtimeMinutes: 4_100, lastPlayedAt: now - 2 * day, achievementsUnlocked: 49, achievementsTotal: 49, isPlayingNow: false),
                RecentGame(game: summary(celeste), playtimeMinutes: 1_300, lastPlayedAt: now - 9 * day, achievementsUnlocked: 20, achievementsTotal: 31, isPlayingNow: false),
            ],
            reviews: [], souvenirs: souvenirs,
            bio: "Speedrunner by night, cartographer by day. Ask me about Celeste strawberries.",
            badges: [
                badge("cloud-subscriber", "Hydra Cloud", "Supports Hydra with a Cloud subscription.", art: hades, daysAgo: 20),
                badge("completionist", "Completionist", "Unlocked every achievement in 5 games.", art: eldenRing, daysAgo: 95),
                badge("early-adopter", "Early Adopter", "Joined Hydra in its first year.", art: celeste, daysAgo: 800),
            ],
            friends: [Friend(user: ana, presence: .online, currentGame: nil), Friend(user: bruno, presence: .offline, currentGame: nil), Friend(user: marina, presence: .inGame, currentGame: marinaGame)] + circle,
            souvenirsTotal: souvenirs.count
        )
    }

    public static let friends = [
        Friend(user: ana, presence: .online, currentGame: CurrentGame(game: summary(hades), sessionMinutes: 42)),
        Friend(user: bruno, presence: .offline, currentGame: nil),
        Friend(user: carla, presence: .online, currentGame: nil),
    ]

    public static let marinaGame = CurrentGame(game: summary(eldenRing), sessionMinutes: 95, iconUrl: eldenRing.coverUrl)

    /// `friends` plus an in-game friend at the end. Kept apart from `friends` because Home and Friends
    /// tests count who is online and who is playing; `HydraDependencies.fake()` (the app and previews)
    /// uses this one.
    public static let friendsWithInGame = friends + [Friend(user: marina, presence: .inGame, currentGame: marinaGame)]

    public static let friendRequests = [
        FriendRequest(id: "fr-1", user: stranger, direction: .received, createdAt: now - day),
    ]

    /// `friendRequests` plus one you sent. Kept apart for the same reason as `friendsWithInGame`.
    public static let friendRequestsWithSent = friendRequests + [
        FriendRequest(id: "fr-2", user: theo, direction: .sent, createdAt: now - 2 * day),
    ]

    /// What `FakeSettingsRepository()` lists as blocked on its own. Dan also has a request pending,
    /// which blocking him would have dropped, so the social graph (`HydraDependencies.fake()`) blocks Vera instead.
    public static let blockedUsers = [BlockedUser(user: stranger, blockedAt: now - 20 * day)]
    public static let blockedInGraph = [BlockedUser(user: vera, blockedAt: now - 6 * day)]

    // MARK: Chat

    public static func message(_ id: String, seq: Int, fromMe: Bool, _ text: String, minutesAgo: Int) -> ChatMessage {
        ChatMessage(id: id, seq: seq, fromMe: fromMe, text: text, createdAt: now - Int64(minutesAgo) * 60_000)
    }

    public static let anaMessages = [
        message("m-1", seq: 1, fromMe: false, "Up for Hades tonight?", minutesAgo: 90),
        message("m-2", seq: 2, fromMe: true, "Sure, give me ten minutes.", minutesAgo: 80),
        message("m-3", seq: 3, fromMe: false, "Perfect.", minutesAgo: 75),
    ]

    // MARK: Notifications

    public static let notifications = [
        HydraNotification(id: "n-1", kind: .friendRequestReceived(user: stranger), pictureUrl: nil, isRead: false, createdAt: now - hour),
        HydraNotification(id: "n-2", kind: .reviewUpvoted(gameId: witcher.id, gameTitle: witcher.title, reviewId: "rv-1", count: 3), pictureUrl: nil, isRead: false, createdAt: now - 5 * hour),
        HydraNotification(id: "n-3", kind: .badgeReceived(badgeTitle: "Early Adopter"), pictureUrl: nil, isRead: true, createdAt: now - 3 * day),
    ]

    /// Ana's gift of three months: the prompt over the tabs finds it and offers `CloudGift` `gift-1`.
    /// Oldest of the lot, so it comes last in the inbox.
    public static let giftNotification = HydraNotification(
        id: "n-4", kind: .cloudGiftReceived(buyerName: ana.displayName, months: 3, giftId: "gift-1"),
        pictureUrl: nil, isRead: false, createdAt: now - 4 * day
    )

    // MARK: Screenshots

    public static func screenshot(
        _ id: String, owner: UserSummary, game: Game = witcher, likes: Int = 0, isMine: Bool = false,
        isSensitive: Bool = false
    ) -> Screenshot {
        Screenshot(
            id: id, owner: owner, imageUrl: game.heroUrl, thumbnailUrl: game.heroUrl, width: 1920, height: 1080,
            capturedAt: now - 2 * day, createdAt: now - 2 * day,
            game: ScreenshotGame(shop: game.shop, objectId: game.objectId, title: game.title, iconUrl: game.iconUrl, isCustom: false),
            description: "Sunset over Velen", isSpoiler: false, isSensitive: isSensitive, likes: likes, comments: 0,
            likedByMe: false, commentsEnabled: true, canComment: true, visibility: .public, isMine: isMine
        )
    }

    public static let screenshots = [
        screenshot("s-1", owner: me, likes: 4, isMine: true),
        screenshot("s-2", owner: ana, game: hades, likes: 9),
        screenshot("s-3", owner: bruno, likes: 1),
    ]

    /// The real clock, for screenshots only: day headers say "Today" and "Yesterday" against the
    /// device's date, so a fixed `now` would show these as old dates.
    public static let wallClock: Int64 = Int64(Date().timeIntervalSince1970 * 1000)

    private static func seededShot(
        _ id: String, _ owner: UserSummary, daysAgo: Int64 = 0, minutesAgo: Int64 = 60, game: Game = witcher,
        likes: Int = 0, comments: Int = 0, spoiler: Bool = false
    ) -> Screenshot {
        var shot = screenshot(id, owner: owner, game: game, likes: likes, isMine: owner.id == me.id)
        shot.capturedAt = wallClock - daysAgo * day - minutesAgo * 60_000
        shot.createdAt = shot.capturedAt
        shot.comments = comments
        shot.isSpoiler = spoiler
        if spoiler { shot.description = "The ending" }
        return shot
    }

    /// Your `s-1` on the wall clock, half an hour ago: the newest of yours, so My Screenshots opens on it
    /// (the others in `screenshots` keep their dates).
    private static func dated(_ shot: Screenshot) -> Screenshot {
        guard shot.id == "s-1" else { return shot }
        var shot = shot
        shot.capturedAt = wallClock - 30 * 60_000
        shot.createdAt = shot.capturedAt
        return shot
    }

    /// What `FakeScreenshotsRepository` starts with: `screenshots`, then yours across four days (today,
    /// yesterday, six days back, besides `s-1`), the community's with likes, comments and a spoiler, and
    /// ten more of the community's, the four newest all spoilers, so the feed pages with a first page
    /// of spoilers. All of them are The Witcher 3.
    public static let screenshotFeed: [Screenshot] = screenshots.map(dated) + [
        seededShot("s-4", me, likes: 1),
        seededShot("s-5", me, daysAgo: 1, likes: 12, comments: 2),
        seededShot("s-6", me, daysAgo: 6),
        seededShot("s-7", ana, daysAgo: 3, likes: 28, comments: 7),
        seededShot("s-8", carla, daysAgo: 4, likes: 3, spoiler: true),
    ] + (0..<4).map { seededShot("sp-\($0)", ana, minutesAgo: Int64($0 + 1), spoiler: true) }
      + (4..<10).map { seededShot("sp-\($0)", bruno, daysAgo: Int64($0), likes: $0) }

    /// Comments by `"<ownerId>/<screenshotId>"`: on your `s-1`, one from its owner, a friend with a
    /// banner, an edited one and a hidden one.
    public static let screenshotComments: [String: [ScreenshotComment]] = {
        func comment(_ id: String, _ author: UserSummary, _ text: String, minutesAgo: Int64, up: Int = 0, edited: Bool = false, hidden: Bool = false, banner: String? = nil) -> ScreenshotComment {
            let own = author.id == me.id
            return ScreenshotComment(
                id: id, bodyHtml: "<p>\(text)</p>", createdAt: wallClock - minutesAgo * 60_000, editedAt: edited ? wallClock - 60_000 : nil,
                author: author, authorBannerUrl: banner, votes: VoteTally(upvotes: up, downvotes: 0, myVote: nil),
                isHidden: hidden, isOwn: own, canDelete: own
            )
        }
        return [
            "\(me.id)/s-1": [
                comment("c-1", ana, "The light on the water here is unreal. Which graphics preset is this?", minutesAgo: 12, up: 5, banner: hades.heroUrl),
                comment("c-2", me, "Ultra with the next-gen patch, and a bit of luck with the weather.", minutesAgo: 9, up: 2, edited: true),
                comment("c-3", bruno, "Velen at dusk is the best part of the game.", minutesAgo: 6),
                comment("c-4", me, "Thanks all!", minutesAgo: 2, hidden: true),
            ],
        ]
    }()
}
