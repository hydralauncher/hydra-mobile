import Foundation
import HydraModel
import HydraNetwork

/// Hydra Cloud saves, backups and gifts. Port of Android's `NetworkCloudRepository`.
public final class NetworkCloudRepository: CloudRepository {
    private static let pendingAcceptance = "PENDING_ACCEPTANCE"
    private static let lastDigits = 4
    private static let frozenLimit = "game/frozen-artifact-limit-reached"
    private static let frozenUndeletable = "game/frozen-artifact-cannot-be-deleted"

    private let api: HydraAPI
    private let account: AccountRepository
    private let active: ValueBroadcast<Bool>
    private let changeEvents = SignalHub<Void>(buffer: 1)
    private let observation: Task<Void, Never>

    public init(api: HydraAPI, account: AccountRepository) {
        self.api = api
        self.account = account
        let active = ValueBroadcast(account.currentMe?.cloudSubscription()?.active == true)
        self.active = active
        let me = account.me
        observation = Task {
            for await me in me {
                active.send(me?.cloudSubscription()?.active == true)
            }
        }
    }

    deinit {
        observation.cancel()
    }

    public var cloudActive: AsyncStream<Bool> { active.stream() }

    public var currentCloudActive: Bool { active.value }

    public var confirmedMembership: AsyncStream<Bool?> { account.confirmedMembership }

    public var changes: AsyncStream<Void> { changeEvents.stream() }

    public func cloudGames() async throws -> CloudGames {
        async let usage = api.cloudSavesUsage()
        async let backups = attempt { try await api.subscriptionUsage().gameArtifacts }
        let fromSnapshots = (try await usage.cloudSaves ?? []).map { save in
            CloudGame(
                gameId: Game.id(shop: save.shop, objectId: save.objectId),
                title: save.title.nonBlank ?? save.objectId,
                iconUrl: save.iconUrl,
                recompilationSlug: save.recompilationSlug,
                snapshot: CloudSnapshotSummary(
                    fileCount: save.fileCount ?? 0,
                    sizeBytes: save.totalSizeBytes ?? 0,
                    updatedAt: save.updatedAt.map(parseInstant) ?? 0,
                    hostname: save.hostname
                ),
                backups: nil
            )
        }
        // Games with backups but no snapshot, by gameId; the API sends a map keyed by title.
        var legacy: [String: CloudGame] = [:]
        for (title, usage) in try await (backups ?? nil)?.sorted(by: { $0.key.kotlinLess(than: $1.key) }) ?? [] where (usage.backupCount ?? 0) > 0 {
            let game = CloudGame(
                gameId: Game.id(shop: usage.shop, objectId: usage.objectId),
                title: title,
                iconUrl: usage.iconUrl,
                recompilationSlug: nil,
                snapshot: nil,
                backups: CloudBackupsSummary(count: usage.backupCount ?? 0, sizeBytes: usage.artifactsLengthInBytes ?? 0)
            )
            legacy[game.gameId] = game
        }
        let games = fromSnapshots.map { game in
            var game = game
            if game.recompilationSlug == nil { game.backups = legacy[game.gameId]?.backups }
            return game
        }
        let covered = Set(games.filter { $0.recompilationSlug == nil }.map(\.gameId))
        let uncovered = legacy.values.filter { !covered.contains($0.gameId) }
        let hidden = try await usage.hiddenAdultGames
        return CloudGames(
            games: stableSorted(games) { ($0.snapshot?.updatedAt ?? 0) > ($1.snapshot?.updatedAt ?? 0) }
                + stableSorted(uncovered.sorted { $0.gameId.kotlinLess(than: $1.gameId) }) {
                    $0.title.lowercased().kotlinLess(than: $1.title.lowercased())
                },
            hiddenAdultGames: hidden?.count ?? 0,
            hiddenAdultBytes: hidden?.sizeInBytes ?? 0
        )
    }

    public func snapshot(gameId: String, recompilationSlug: String?) async throws -> CloudSnapshot? {
        let snapshots = try await api.cloudSnapshots(shop: Self.shop(of: gameId), objectId: Self.objectId(of: gameId), recompilationSlug: recompilationSlug)
        var newest: CloudSnapshotDTO?
        for snapshot in snapshots where newest == nil || (newest?.version ?? 0) < (snapshot.version ?? 0) {
            newest = snapshot
        }
        guard let snapshot = newest else { return nil }
        return CloudSnapshot(
            id: snapshot.id,
            version: snapshot.version ?? 0,
            fileCount: snapshot.fileCount ?? 0,
            sizeBytes: snapshot.totalSizeBytes ?? 0,
            updatedAt: snapshot.updatedAt.map(parseInstant) ?? 0
        )
    }

    public func deleteSnapshot(gameId: String, recompilationSlug: String?) async throws -> Bool {
        let shop = Self.shop(of: gameId), objectId = Self.objectId(of: gameId)
        let deleted = try await attempt { try await api.deleteCloudSnapshots(shop: shop, objectId: objectId, recompilationSlug: recompilationSlug) } != nil
        return alsoChanged(deleted)
    }

    public func backups(gameId: String) async throws -> [CloudBackup] {
        guard CloudRepositoryConstants.backupShops.contains(Self.shop(of: gameId)) else { return [] }
        let artifacts = try await api.gameArtifacts(shop: Self.shop(of: gameId), objectId: Self.objectId(of: gameId))
        let backups = artifacts.map { artifact in
            CloudBackup(
                id: artifact.id,
                label: artifact.label.nonBlank,
                sizeBytes: artifact.artifactLengthInBytes ?? 0,
                hostname: artifact.hostname.nonBlank,
                downloadOptionTitle: nil,
                createdAt: artifact.createdAt.map(parseInstant) ?? 0,
                isPinned: artifact.isFrozen ?? false
            )
        }
        return stableSorted(backups) { a, b in
            a.isPinned != b.isPinned ? a.isPinned : a.createdAt > b.createdAt
        }
    }

    public func snapshotFiles(snapshotId: String) async throws -> [CloudSnapshotFile] {
        let manifest = try await api.snapshotManifest(snapshotId: snapshotId)
        var variants: [String: SnapshotVariant] = [:]
        for variant in manifest.variants ?? [] {
            variants[variant.variantId.content ?? "null"] = switch variant.kind ?? "default" {
            case "steam-account": .steamAccount(lastDigits: String((variant.steamId64 ?? "").suffix(Self.lastDigits)))
            case "opaque-folder": .profile(lastDigits: String((variant.concreteFolderId ?? "").suffix(Self.lastDigits)))
            default: .default
            }
        }
        return (manifest.files ?? []).map { file in
            CloudSnapshotFile(
                variant: variants[file.variantId.content ?? "null"] ?? .default,
                rawPath: file.rawPath ?? "",
                relativePath: (file.relativePath ?? "").replacingOccurrences(of: "\\", with: "/"),
                sizeBytes: file.sizeBytes ?? 0,
                modifiedAt: file.lastModifiedAt.map(parseInstant)
            )
        }
    }

    public func emulatorSaves(gameId: String) async throws -> [EmulatorSave] {
        guard Self.shop(of: gameId) == LibraryGame.classicsShop else { return [] }
        let objectId = Self.objectId(of: gameId)
        return try await api.emulationSaves(shop: LibraryGame.classicsShop, objectId: objectId)
            .filter { $0.objectId == objectId }
            .map { save in
                EmulatorSave(
                    id: save.id,
                    name: save.label.nonBlank ?? save.fileName ?? "",
                    fileName: save.fileName.nonBlank,
                    sizeBytes: save.artifactLengthInBytes,
                    hostname: save.hostname.nonBlank,
                    modifiedAt: save.localLastModifiedAt.map(parseInstant),
                    label: save.label.nonBlank
                )
            }
    }

    public func renameEmulatorSave(saveId: String, label: String) async throws -> Bool {
        guard let trimmed = Self.cleanLabel(label) else { return false }
        return alsoChanged(try await attempt { try await api.renameEmulationSave(id: saveId, request: EmulationSaveLabelDTO(label: trimmed)) } != nil)
    }

    public func deleteEmulatorSave(saveId: String) async throws -> Bool {
        alsoChanged(try await attempt { try await api.deleteEmulationSave(id: saveId) } != nil)
    }

    public func renameBackup(backupId: String, label: String) async throws -> Bool {
        guard let trimmed = Self.cleanLabel(label) else { return false }
        return alsoChanged(try await attempt { try await api.renameGameArtifact(id: backupId, request: GameArtifactLabelDTO(label: trimmed)) } != nil)
    }

    public func setBackupPinned(backupId: String, pinned: Bool) async throws -> CloudBackupResult {
        try await backupCall {
            if pinned {
                try await self.api.freezeGameArtifact(id: backupId)
            } else {
                try await self.api.unfreezeGameArtifact(id: backupId)
            }
        }
    }

    public func deleteBackup(backupId: String) async throws -> CloudBackupResult {
        try await backupCall { try await self.api.deleteGameArtifact(id: backupId) }
    }

    public func gift(giftId: String) async throws -> CloudGift {
        let gift = try await api.cloudGift(id: giftId)
        return CloudGift(
            id: gift.id,
            months: gift.durationMonths ?? 0,
            messageHtml: gift.message.nonBlank,
            buyer: gift.buyer.map {
                UserSummary(id: $0.id, displayName: $0.displayName ?? "", avatarUrl: $0.profileImageUrl, isCloudSubscriber: false)
            },
            pendingAcceptance: gift.status == Self.pendingAcceptance
        )
    }

    public func acceptGift(giftId: String) async throws -> Bool {
        guard try await attempt({ try await api.acceptCloudGift(id: giftId) }) != nil else { return false }
        _ = try await attempt { try await account.refresh() }
        return true
    }

    private func alsoChanged(_ changed: Bool) -> Bool {
        if changed { changeEvents.emit() }
        return changed
    }

    private func backupCall(_ block: () async throws -> Void) async throws -> CloudBackupResult {
        do {
            try await block()
            changeEvents.emit()
            return .done
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as APIError {
            guard case let .http(_, body, _) = error else { return .failed }
            let text = String(decoding: body, as: UTF8.self)
            if text.contains(Self.frozenLimit) { return .pinLimitReached }
            if text.contains(Self.frozenUndeletable) { return .pinnedCannotBeDeleted }
            return .failed
        } catch {
            return .failed
        }
    }

    /// `label.trim().take(BACKUP_LABEL_MAX)`, nil when nothing is left.
    private static func cleanLabel(_ label: String) -> String? {
        String(label.trimmed.prefix(CloudRepositoryConstants.backupLabelMax)).nonBlank
    }

    private static func shop(of gameId: String) -> String { gameId.substringBefore(":") }

    /// Kotlin's `substringAfter(':')`: the whole id when it has no colon.
    private static func objectId(of gameId: String) -> String {
        gameId.firstIndex(of: ":").map { String(gameId[gameId.index(after: $0)...]) } ?? gameId
    }
}

/// Kotlin's `sortedWith`, which is stable: elements that compare equal keep their order.
private func stableSorted<T>(_ items: [T], by areInIncreasingOrder: (T, T) -> Bool) -> [T] {
    items.enumerated().sorted { lhs, rhs in
        if areInIncreasingOrder(lhs.element, rhs.element) { return true }
        if areInIncreasingOrder(rhs.element, lhs.element) { return false }
        return lhs.offset < rhs.offset
    }.map(\.element)
}
