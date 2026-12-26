import Foundation
import HydraModel
import HydraNetwork

// Catalogue, game details, media, languages, PEGI, controller support, reviews and achievements.
// Port of the matching parts of Android's `Mappers.kt`.

private let pegiAges: Set<Int> = [3, 7, 12, 16, 18]
private let fullControllerCategory = 28
private let partialControllerCategory = 18

extension ShopAssetsDTO {
    func toGame() -> Game {
        Game(
            id: Game.id(shop: shop, objectId: objectId),
            title: title,
            coverUrl: coverImageUrl ?? fallbackCover(shop: shop, objectId: objectId, libraryImageUrl, iconUrl),
            heroUrl: libraryHeroImageUrl,
            logoUrl: logoImageUrl,
            iconUrl: iconUrl,
            genres: genres ?? [],
            description: description.map(plainText)
        )
    }
}

extension CatalogueSearchResultDTO {
    func toGame() -> Game {
        Game(
            id: Game.id(shop: shop, objectId: objectId),
            title: title,
            coverUrl: fallbackCover(shop: shop, objectId: objectId, libraryImageUrl),
            heroUrl: libraryImageUrl,
            genres: genres ?? [],
            developer: developers?.first,
            publisher: publishers?.first,
            releaseYear: releaseYear,
            platform: platform,
            hasRecompilation: !(recompilations ?? []).isEmpty
        )
    }
}

/// Merges Hydra assets (artwork) with the store's text and media: Steam's app details for Steam
/// games, Hydra's Epic store page (`epic`) for Epic games, LaunchBox shop details (`classic`) for
/// classics. `locale` is the device's unless given.
func detailedGame(
    shop: String,
    objectId: String,
    assets: ShopAssetsDTO?,
    steam: SteamAppDetailsDTO?,
    classic: ShopDetailsDTO? = nil,
    epic: EpicShopDetailsDTO? = nil,
    locale: Locale = .current
) -> Game {
    let rawReleaseDate = steam?.releaseDate?.date.nonBlank
        ?? classic?.releaseDate.nonBlank
        // Epic sends a date-time; its day is enough.
        ?? epic?.releaseDate?.substringBefore("T").nonBlank
    let coverUrl = assets?.coverImageUrl
        ?? fallbackCover(shop: shop, objectId: objectId, assets?.libraryImageUrl, assets?.iconUrl)
    let heroUrl: String? = assets?.libraryHeroImageUrl ?? {
        switch shop {
        case "steam": steamHero(objectId: objectId)
        case LibraryGame.classicsShop: coverUrl.isBlank ? nil : coverUrl
        default: nil
        }
    }()
    let description = steam?.shortDescription
        ?? classic?.description
        ?? epic?.shortDescription.nonBlank
        ?? epic?.description
        ?? assets?.description
    return Game(
        id: Game.id(shop: shop, objectId: objectId),
        title: assets?.title ?? steam?.name ?? classic?.title ?? epic?.title ?? objectId,
        coverUrl: coverUrl,
        heroUrl: heroUrl,
        logoUrl: assets?.logoImageUrl,
        iconUrl: assets?.iconUrl,
        genres: steam?.genres?.map(\.description).nonEmpty
            ?? classic?.genres.nonEmpty
            ?? epic?.genres.nonEmpty
            ?? assets?.genres
            ?? [],
        developer: steam?.developers?.first ?? classic?.developers?.first ?? epic?.developer.nonBlank,
        publisher: steam?.publishers?.first ?? classic?.publishers?.first ?? epic?.publisher.nonBlank,
        // Steam sends display text ("Oct 18, 2005"); LaunchBox and Epic an ISO date, formatted here.
        releaseDate: rawReleaseDate.map { displayDate($0, locale: locale) },
        releaseYear: epic?.releaseYear ?? rawReleaseDate.flatMap(firstFourDigitNumber),
        description: description.map(plainText),
        pegi: steam?.pegiRating(),
        platform: classic?.platform.nonBlank,
        isAdultOnly: steam?.contentDescriptors?.ids?.contains(steamAdultOnlySexualContent) == true
    )
}

/// Kotlin's `Regex("(\\d{4})").find(it)?.value?.toIntOrNull()`.
private func firstFourDigitNumber(in text: String) -> Int? {
    guard let match = text.firstMatch(of: /[0-9]{4}/) else { return nil }
    return Int(match.output)
}

private func screenshotMedia(_ urls: some Sequence<String>) -> [GameMedia] {
    urls.map { GameMedia(type: .screenshot, thumbnailUrl: $0, fullUrl: $0) }
}

extension EpicShopDetailsDTO {
    /// Epic's trailers, then its screenshots, which have no thumbnails. Only streams the player can
    /// open (HLS, MP4, WebM) are kept, so no dead play button shows.
    func toMedia() -> [GameMedia] {
        let shots = (screenshots ?? []).filter { !$0.isBlank }
        let playable = (videos ?? []).filter { video in
            let type = (video.contentType ?? "").lowercased()
            let path = video.url.substringBefore("?").lowercased()
            return type.contains("mpegurl") || type == "video/mp4" || type == "video/webm"
                || path.hasSuffix(".m3u8") || path.hasSuffix(".mp4") || path.hasSuffix(".webm")
        }
        let trailers: [GameMedia] = playable.prefix(2).compactMap { video in
            guard let thumbnail = video.thumbnailUrl ?? shots.first else { return nil }
            return GameMedia(type: .video, thumbnailUrl: thumbnail, fullUrl: video.url, title: video.title)
        }
        return trailers + screenshotMedia(shots.prefix(8))
    }
}

extension ShopDetailsDTO {
    /// LaunchBox screenshots have no thumbnails, so the full image stands in for both.
    func toMedia() -> [GameMedia] {
        screenshotMedia((screenshots ?? []).filter { !$0.isBlank }.prefix(8))
    }
}

extension SteamAppDetailsDTO {
    func controllerSupportLevel() -> ControllerSupport? {
        let categoryIds = (categories ?? []).map(\.id)
        if controllerSupport == "full" { return .full }
        if controllerSupport == "partial" { return .partial }
        if categoryIds.contains(fullControllerCategory) { return .full }
        if categoryIds.contains(partialControllerCategory) { return .partial }
        return nil
    }

    func languages() -> [GameLanguage] {
        // `split("<br>", ignoreCase = true).first()`: the list before the first <br>.
        let source = supportedLanguages ?? ""
        let list = source.range(of: "<br>", options: .caseInsensitive).map { String(source[..<$0.lowerBound]) } ?? source
        var seen = Set<String>()
        return list.split(separator: ",", omittingEmptySubsequences: false).compactMap { part -> GameLanguage? in
            let raw = String(part)
            let name = raw.replacing(/<[^>]+>/, with: "").replacingOccurrences(of: "*", with: "").trimmed
            guard !name.isEmpty, seen.insert(name).inserted else { return nil }
            return GameLanguage(name: name, fullAudio: raw.contains("*"))
        }
    }

    /// `ratings.pegi` as Steam lists it: `{"rating": "16", "descriptors": "Violence\r\nIn-Game Purchases"}`.
    func pegiRating() -> PegiRating? {
        guard let pegi = ratings?.objectValue?["pegi"]?.objectValue else { return nil }
        guard let age = pegi["rating"]?.content.flatMap({ Int($0.trimmed) }), pegiAges.contains(age) else { return nil }
        let descriptors = (pegi["descriptors"]?.content ?? "")
            .kotlinLines
            .map(plainText)
            .filter { !$0.isEmpty }
        return PegiRating(age: age, descriptors: descriptors)
    }

    func toMedia() -> [GameMedia] {
        // Movies without a playable stream are dropped rather than shown as a dead play button.
        let videos: [GameMedia] = (movies ?? []).compactMap { movie in
            guard let stream = movie.hlsH264 ?? movie.mp4?.max ?? movie.mp4?.low else { return nil }
            return GameMedia(type: .video, thumbnailUrl: movie.thumbnail, fullUrl: stream, title: movie.name)
        }
        let shots = (screenshots ?? []).prefix(8).map { shot in
            GameMedia(type: .screenshot, thumbnailUrl: shot.pathThumbnail, fullUrl: shot.pathFull)
        }
        return Array(videos.prefix(2)) + shots
    }
}

extension ProtonDbDTO {
    func toModel() -> ProtonDbRating {
        let trimmedTier = tier?.trimmed
        return ProtonDbRating(
            tier: ProtonTier.allCases.first { trimmedTier.map($0.rawValue.caseInsensitiveEquals) ?? false },
            scorePercent: score.map { Int(((($0 * 100) + 0.5)).rounded(.down)) },
            reports: total,
            deck: DeckCompatibility.allCases.first { deckCompatibility.map($0.rawValue.caseInsensitiveEquals) ?? false }
                ?? .unknown
        )
    }
}

private extension String {
    func caseInsensitiveEquals(_ other: String) -> Bool {
        caseInsensitiveCompare(other) == .orderedSame
    }
}

extension GameStatsDTO {
    func toModel() -> GameStats {
        let count = reviewCount ?? 0
        return GameStats(
            activePlayers: playerCount ?? 0,
            rating: count > 0 ? averageScore : nil,
            reviewCount: count,
            scoreCounts: (scoreDistribution ?? [:]).filter { (1...5).contains($0.key) }
        )
    }
}

extension HowLongToBeatDTO {
    /// "47½ Hours" -> 47.5; "35 Mins" -> 0.58.
    func toModel() -> HowLongToBeatEntry {
        let normalized = duration.replacingOccurrences(of: "½", with: ".5").trimmed
        let amount = normalized.firstMatch(of: /[0-9.]+/).flatMap { Double($0.output) }
        let hours: Double? = switch amount {
        case nil: nil
        case let amount? where normalized.range(of: "min", options: .caseInsensitive) != nil: amount / 60.0
        case let amount?: amount
        }
        return HowLongToBeatEntry(
            category: title,
            // "28 Hours" -> "28 hours"
            durationLabel: duration
                .replacingOccurrences(of: "Hours", with: "hours")
                .replacingOccurrences(of: "Hour", with: "hour")
                .replacingOccurrences(of: "Mins", with: "mins"),
            hours: hours,
            accuracyPercent: accuracy.flatMap { Int($0) }
        )
    }
}

extension AchievementSetDTO {
    /// Kotlin builds this inline in two places (`AchievementDto` and `ComparedAchievementDto`).
    func toModel() -> AchievementSet {
        AchievementSet(id: id, name: name.nonBlank, order: order ?? 0)
    }
}

extension AchievementDTO {
    func toModel() -> Achievement {
        Achievement(
            id: name,
            name: displayName,
            description: description,
            iconUrl: icon ?? "",
            lockedIconUrl: icongray,
            points: points,
            rarityPercent: globalUnlockPercentage,
            hidden: hidden ?? false,
            set: set?.toModel()
        )
    }
}

extension ComparedStatDTO {
    fileprivate func toModel() -> ComparedUnlock {
        let unlocked = unlocked ?? false
        return ComparedUnlock(
            unlocked: unlocked,
            at: unlockTime.flatMap { unlocked && $0 > 0 ? $0 : nil },
            hardcoreAt: hardcoreUnlockTime.flatMap { unlocked && $0 > 0 ? $0 : nil }
        )
    }
}

extension ComparedAchievementsDTO {
    func toModel(definitions: [Achievement], ownerName: String?, ownerAvatarUrl: String?) -> AchievementComparison {
        let items = achievements ?? []
        let byIcon = Dictionary(grouping: definitions, by: \.iconUrl)
        func definitionOf(_ item: ComparedAchievementDTO) -> Achievement? {
            let name = item.displayName ?? ""
            let candidates = item.icon.flatMap { byIcon[$0] } ?? []
            if candidates.count == 1 { return candidates[0] }
            return candidates.first { $0.name == name } ?? definitions.first { $0.name == name }
        }
        let hasOwner = items.contains { $0.ownerStat != nil }
        let ownerDto = owner ?? ComparedOwnerDTO()
        let targetDto = target ?? ComparedTargetDTO()
        return AchievementComparison(
            pointsTotal: achievementsPointsTotal ?? 0,
            owner: hasOwner
                ? ComparedPlayer(
                    name: ownerName ?? "",
                    avatarUrl: ownerAvatarUrl,
                    unlocked: ownerDto.unlockedAchievementCount ?? 0,
                    total: ownerDto.totalAchievementCount ?? 0,
                    points: ownerDto.achievementsPointsEarnedSum
                )
                : nil,
            target: ComparedPlayer(
                name: targetDto.displayName ?? "",
                avatarUrl: targetDto.profileImageUrl,
                unlocked: targetDto.unlockedAchievementCount ?? 0,
                total: targetDto.totalAchievementCount ?? 0,
                points: targetDto.achievementsPointsEarnedSum
            ),
            achievements: items.enumerated().map { index, item in
                let definition = definitionOf(item)
                let name = item.displayName ?? ""
                return ComparedAchievement(
                    key: "\(index)-\(name)",
                    name: name,
                    description: item.description.nonBlank ?? definition?.description.nonBlank,
                    iconUrl: item.icon,
                    hidden: item.hidden ?? false,
                    points: item.points,
                    rarityPercent: item.globalUnlockPercentage ?? definition?.rarityPercent,
                    set: item.set?.toModel() ?? definition?.set,
                    mine: item.ownerStat?.toModel(),
                    theirs: item.targetStat?.toModel() ?? ComparedUnlock(unlocked: false, at: nil, hardcoreAt: nil)
                )
            }
        )
    }
}

extension GameReviewDTO {
    /// Picks the machine translation for the device language when the review was written in another
    /// one (desktop shows translations by default too), keeping the original for "Show original".
    /// Your own reviews (`meId`) always read as you wrote them.
    func toModel(fallbackGame: GameSummary?, meId: String? = nil, language: String = deviceLanguage()) -> Review {
        let isOwn = meId != nil && user.id == meId
        let translated = isOwn ? nil : translationFor(translations ?? [:], detectedLanguage: detectedLanguage, language: language)
        let gameSummary = game.map {
            GameSummary(
                id: Game.id(shop: $0.shop, objectId: $0.objectId),
                title: $0.title,
                coverUrl: fallbackCover(shop: $0.shop, objectId: $0.objectId, $0.iconUrl)
            )
        } ?? fallbackGame ?? GameSummary(id: "", title: "", coverUrl: "")
        let html = reviewHtml ?? ""
        return Review(
            id: id,
            author: UserSummary(
                id: user.id,
                displayName: user.displayName,
                avatarUrl: user.profileImageUrl,
                isCloudSubscriber: user.backgroundImageUrl != nil
            ),
            game: gameSummary,
            score: min(max(score, 1), 5),
            playtimeMinutes: Int((playTimeInSeconds ?? 0) / 60),
            createdAt: parseInstant(createdAt),
            content: translated ?? html,
            upvotes: upvotes ?? 0,
            downvotes: downvotes ?? 0,
            replyCount: answerCount ?? 0,
            originalContent: html,
            originalLanguage: translated != nil ? detectedLanguage : nil,
            myVote: voteOf(hasUpvoted: hasUpvoted ?? false, hasDownvoted: hasDownvoted ?? false),
            isOwn: isOwn,
            isBlocked: isBlocked ?? false,
            recompilationName: recompilation?.name.nonBlank
        )
    }
}

extension ReviewAnswerDTO {
    /// A reply, translated like reviews; your own replies (`meId`) stay as written.
    func toModel(meId: String? = nil, language: String = deviceLanguage()) -> ReviewReply {
        let isOwn = meId != nil && user.id == meId
        let translated = isOwn ? nil : translationFor(translations ?? [:], detectedLanguage: detectedLanguage, language: language)
        let html = answerHtml ?? ""
        return ReviewReply(
            id: id,
            author: UserSummary(
                id: user.id,
                displayName: user.displayName,
                avatarUrl: user.profileImageUrl,
                isCloudSubscriber: user.backgroundImageUrl != nil
            ),
            createdAt: parseInstant(createdAt),
            content: translated ?? html,
            upvotes: upvotes ?? 0,
            downvotes: downvotes ?? 0,
            originalContent: html,
            originalLanguage: translated != nil ? detectedLanguage : nil,
            myVote: voteOf(hasUpvoted: hasUpvoted ?? false, hasDownvoted: hasDownvoted ?? false),
            isOwn: isOwn,
            isBlocked: isBlocked ?? false
        )
    }
}
