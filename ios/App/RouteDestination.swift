import SwiftUI
import HydraData
import HydraUI
import CloudFeature
import FriendsFeature
import GameFeature
import LeaderboardsFeature
import LibraryFeature
import NotificationsFeature
import ProfileFeature
import RecompilationsFeature
import ScreenshotsFeature
import SearchFeature
import SettingsFeature

/// Maps every `AppRoute` to its feature's screen. The only place features meet.
struct RouteDestination: View {
    let route: AppRoute
    let dependencies: HydraDependencies

    var body: some View {
        switch route {
        case let .game(gameId, fromSurprise):
            GameScreen(gameId: gameId, fromSurprise: fromSurprise, dependencies: dependencies)
                .libraryGameMenu(gameId: gameId, dependencies: dependencies)
        case let .achievements(gameId):
            AchievementsScreen(gameId: gameId, dependencies: dependencies)
        case let .compareAchievements(gameId, userId):
            CompareAchievementsScreen(gameId: gameId, userId: userId, dependencies: dependencies)
        case let .reviews(gameId, slug, name):
            ReviewsScreen(gameId: gameId, recompilationSlug: slug, recompilationName: name, dependencies: dependencies)
        case let .reviewThread(gameId, reviewId, slug):
            ReviewThreadScreen(gameId: gameId, reviewId: reviewId, recompilationSlug: slug, dependencies: dependencies)
        case let .leaderboard(period, scope, metricId, gameId, title, coverURL):
            LeaderboardScreen(
                period: period, scope: scope, metricId: metricId,
                gameId: gameId, title: title, coverURL: coverURL,
                dependencies: dependencies
            )
        case .leaderboardStats:
            LeaderboardStatsScreen(dependencies: dependencies)
        case let .gameScreenshots(gameId, title, mine):
            GameScreenshotsScreen(gameId: gameId, title: title, mine: mine, dependencies: dependencies)
        case let .screenshot(ownerId, screenshotId, browse):
            ScreenshotScreen(ownerId: ownerId, screenshotId: screenshotId, browse: browse, dependencies: dependencies)
        case .cloudSaves:
            CloudSavesScreen(dependencies: dependencies)
        case let .cloudGift(giftId):
            CloudGiftScreen(giftId: giftId, dependencies: dependencies)
        case let .recompilation(objectId, slug):
            RecompilationScreen(objectId: objectId, slug: slug, dependencies: dependencies)
        case let .profile(userId, displayName, avatarURL, isCloudSubscriber, souvenirId):
            ProfileScreen(userId: userId, displayName: displayName, avatarURL: avatarURL, isCloudSubscriber: isCloudSubscriber, souvenirId: souvenirId, dependencies: dependencies)
        case let .conversation(friendId, displayName, avatarURL, isCloudSubscriber):
            ConversationScreen(friendId: friendId, displayName: displayName, avatarURL: avatarURL, isCloudSubscriber: isCloudSubscriber, dependencies: dependencies)
        case .officialChat:
            OfficialChatScreen(dependencies: dependencies)
        case let .profileFriends(userId, displayName, total):
            ProfileFriendsScreen(userId: userId, displayName: displayName, total: total, dependencies: dependencies)
        case .notifications:
            NotificationsScreen(dependencies: dependencies)
        case .search:
            SearchScreen(dependencies: dependencies)
        case .hiddenGames:
            HiddenGamesScreen(dependencies: dependencies)
        case .blockedUsers:
            BlockedUsersScreen(dependencies: dependencies)
        case let .settingsSection(section):
            SettingsSectionScreen(section: section, dependencies: dependencies)
        }
    }
}

extension RouteDestination {
    /// The analytics name of `route`: Android's `screenNameOf` on the Kotlin route each case ports
    /// (`ReviewThreadRoute` → `review_thread`). `TabShell` reports it whenever the route shows.
    static func screenName(for route: AppRoute) -> String {
        AnalyticsRules.screenName(route: kotlinRoute(for: route))
    }

    private static func kotlinRoute(for route: AppRoute) -> String {
        switch route {
        case .game: "GameRoute"
        case .achievements: "AchievementsRoute"
        case .compareAchievements: "CompareAchievementsRoute"
        case .reviews: "ReviewsRoute"
        case .reviewThread: "ReviewThreadRoute"
        case .leaderboard: "LeaderboardRoute"
        case .leaderboardStats: "LeaderboardStatsRoute"
        case .gameScreenshots: "GameScreenshotsRoute"
        case .screenshot: "ScreenshotRoute"
        case .cloudSaves: "CloudSavesRoute"
        case .cloudGift: "CloudGiftRoute"
        case .recompilation: "RecompilationRoute"
        case .profile: "ProfileRoute"
        case .conversation: "ConversationRoute"
        case .officialChat: "OfficialChatRoute"
        case .profileFriends: "ProfileFriendsRoute"
        case .notifications: "NotificationsRoute"
        case .search: "SearchRoute"
        case .hiddenGames: "HiddenGamesRoute"
        case .blockedUsers: "BlockedUsersRoute"
        case .settingsSection: "SettingsSectionRoute"
        }
    }
}
