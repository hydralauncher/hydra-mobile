import Foundation

/// How the app shows things on this device, kept by `DisplayPreferencesRepository`.
public struct DisplayPreferences: Sendable, Hashable {
    public var librarySort: String?
    public var libraryView: String?
    public var showHiddenAchievementDescriptions: Bool
    public var hideCommunityScreenshots: Bool
    public var reviewPromptDismissedAt: Int64
    public var libraryFavoritesFirst: Bool
    public var hideClassicsBookmark: Bool
    public var classicsUseHeroLayout: Bool
    public var autoplayTrailers: TrailerAutoplay
    public var leaderboardScope: LeaderboardScope
    public var usageAnalytics: Bool
    public var appIcon: AppIcon

    public init(
        librarySort: String? = nil,
        libraryView: String? = nil,
        showHiddenAchievementDescriptions: Bool = false,
        hideCommunityScreenshots: Bool = false,
        reviewPromptDismissedAt: Int64 = 0,
        libraryFavoritesFirst: Bool = true,
        hideClassicsBookmark: Bool = false,
        classicsUseHeroLayout: Bool = false,
        autoplayTrailers: TrailerAutoplay = .wifiOnly,
        leaderboardScope: LeaderboardScope = .global,
        usageAnalytics: Bool = true,
        appIcon: AppIcon = .default
    ) {
        self.librarySort = librarySort
        self.libraryView = libraryView
        self.showHiddenAchievementDescriptions = showHiddenAchievementDescriptions
        self.hideCommunityScreenshots = hideCommunityScreenshots
        self.reviewPromptDismissedAt = reviewPromptDismissedAt
        self.libraryFavoritesFirst = libraryFavoritesFirst
        self.hideClassicsBookmark = hideClassicsBookmark
        self.classicsUseHeroLayout = classicsUseHeroLayout
        self.autoplayTrailers = autoplayTrailers
        self.leaderboardScope = leaderboardScope
        self.usageAnalytics = usageAnalytics
        self.appIcon = appIcon
    }
}

public enum TrailerAutoplay: String, Sendable, CaseIterable {
    case off
    case wifiOnly
    case always
}

public enum AppIcon: String, Sendable, CaseIterable {
    case `default` = "Default"
    case hydra = "Hydra"
    case graphite = "Graphite"
    case bone = "Bone"
    case christmas = "Christmas"
    case cloud = "Cloud"
    case cloudTeal = "CloudTeal"
    case cloudDesktop = "CloudDesktop"
    case neo = "Neo"
    case recap2026 = "Recap2026"

    public var requirement: AppIconRequirement {
        switch self {
        case .default, .hydra, .graphite, .bone, .christmas: .none
        case .cloud, .cloudTeal, .cloudDesktop: .cloudMembership
        case .neo: .badge("TESTER_NEO")
        case .recap2026: .badge("HYDRA_2026_RECAP")
        }
    }

    public func isAvailable(cloudMember: Bool, badges: Set<String>) -> Bool {
        switch requirement {
        case .none: true
        case .cloudMembership: cloudMember
        case let .badge(name): badges.contains(name)
        }
    }

    public func keptFor(signedIn: Bool, cloudMember: Bool?, badges: Set<String>?) -> AppIcon {
        let unknown = signedIn && {
            switch requirement {
            case .none: false
            case .cloudMembership: cloudMember == nil
            case .badge: badges == nil
            }
        }()
        let available = isAvailable(cloudMember: signedIn && cloudMember == true, badges: signedIn ? badges ?? [] : [])
        return unknown || available ? self : .default
    }
}

public enum AppIconRequirement: Sendable, Hashable {
    case none
    case cloudMembership
    case badge(String)
}
