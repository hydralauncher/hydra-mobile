import Foundation
import HydraModel
import HydraNetwork

// Users, friends, badges and souvenirs. Port of the matching parts of Android's `Mappers.kt`.
// `Vote`, `CommentsPolicy` and `ProfileVisibility` API values and the Hydra Cloud subscription
// mappers live in `MappingSupport.swift`.

extension UserFriendDTO {
    func toSummary() -> UserSummary {
        UserSummary(
            id: id,
            displayName: displayName,
            avatarUrl: profileImageUrl,
            // The API only returns a banner for active subscribers.
            isCloudSubscriber: backgroundImageUrl != nil
        )
    }

    func toFriend() -> Friend {
        let presence: Presence = if currentGame != nil {
            .inGame
        } else if isOnline == true {
            .online
        } else {
            .offline
        }
        return Friend(user: toSummary(), presence: presence, currentGame: currentGame?.toModel(), bannerUrl: backgroundImageUrl)
    }
}

extension CurrentGameDTO {
    func toModel() -> CurrentGame {
        CurrentGame(
            game: GameSummary(
                id: Game.id(shop: shop, objectId: objectId),
                title: title,
                coverUrl: fallbackCover(shop: shop, objectId: objectId, coverImageUrl, libraryImageUrl, iconUrl)
            ),
            sessionMinutes: Int((sessionDurationInSeconds ?? 0) / 60),
            iconUrl: iconUrl
        )
    }
}

extension FriendRequestDTO {
    func toModel() -> FriendRequest {
        FriendRequest(
            id: id,
            // The request id stands in for the user id, as on Android.
            user: UserSummary(id: id, displayName: displayName, avatarUrl: profileImageUrl, isCloudSubscriber: false),
            direction: type == "SENT" ? .sent : .received,
            createdAt: createdAt.map(parseInstant) ?? 0
        )
    }
}

extension MeDTO {
    func toSummary() -> UserSummary {
        UserSummary(id: id, displayName: displayName, avatarUrl: profileImageUrl, isCloudSubscriber: cloudExpiresAt() != nil)
    }
}

extension SouvenirDTO {
    func toModel() -> Souvenir? {
        guard let shot = imageUrl else { return nil }
        let items = achievements ?? []
        let primary = items.first { $0.name == primaryAchievementName } ?? items.first
        let shop = shop ?? "steam"
        guard let objectId else { return nil }
        let capturedAt = capturedAt ?? 0
        return Souvenir(
            id: id ?? "\(objectId)-\(capturedAt)",
            game: GameSummary(
                id: Game.id(shop: shop, objectId: objectId),
                title: gameTitle ?? "",
                coverUrl: fallbackCover(shop: shop, objectId: objectId, gameIconUrl)
            ),
            achievementName: primary?.displayName ?? primaryAchievementName ?? "",
            achievementDescription: primary?.description.nonBlank,
            achievementIconUrl: primary?.achievementIcon ?? gameIconUrl ?? "",
            screenshotUrl: shot,
            likes: likeCount ?? 0,
            capturedAt: capturedAt,
            unlockedAt: primary?.unlockTime ?? capturedAt,
            likedByMe: likedByMe ?? false,
            isRare: items.contains { $0.isRare == true },
            isPlatinum: items.contains { $0.isPlatinum == true },
            otherAchievements: max(items.count - 1, 0),
            visibility: visibility.map(visibilityOf),
            gameIconUrl: gameIconUrl.nonBlank
        )
    }
}

extension UserProfileDTO {
    /// The profile's badges, newest first: the API returns them in no particular order. Names the
    /// catalogue doesn't know, or lists without a title or art, are skipped, as desktop does.
    func toBadges(catalogue: [String: BadgeDTO]) -> [Badge] {
        var unlockedAt: [String: String?] = [:]
        for detail in badgesDetails ?? [] { unlockedAt[detail.badge] = detail.unlockedAt }
        var seen = Set<String>()
        let badges: [Badge] = (self.badges ?? []).filter { seen.insert($0).inserted }.compactMap { name in
            guard let entry = catalogue[name],
                  let title = entry.title.nonBlank,
                  let imageUrl = entry.badge?.url
            else { return nil }
            return Badge(
                name: name,
                title: title,
                description: entry.description ?? "",
                imageUrl: imageUrl,
                unlockedAt: (unlockedAt[name] ?? nil).map(parseInstant) ?? 0
            )
        }
        // Kotlin's sortedByDescending is stable; keep the API order between equal dates.
        return badges.enumerated()
            .sorted { $0.element.unlockedAt != $1.element.unlockedAt ? $0.element.unlockedAt > $1.element.unlockedAt : $0.offset < $1.offset }
            .map(\.element)
    }
}
