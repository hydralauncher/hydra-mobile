import Foundation
import HydraModel

/// In-memory `CloudRepository`: one game with a save snapshot and a few backups. Every mutation
/// fires `changes`, as the real one does.
public final class FakeCloudRepository: CloudRepository {
    private let active: ValueBroadcast<Bool?>
    private let gameList: ValueBroadcast<[CloudGame]>
    private let snapshots: ValueBroadcast<[String: CloudSnapshot]>
    private let backupList: ValueBroadcast<[String: [CloudBackup]]>
    private let saves: ValueBroadcast<[String: [EmulatorSave]]>
    private let gifts: ValueBroadcast<[String: CloudGift]>
    private let events = EventBroadcast<Void>()

    private let faults: FakeFaults

    public init(
        active: Bool? = true,
        snapshots: [String: CloudSnapshot] = [
            FakeData.witcher.id: CloudSnapshot(id: "snap-1", version: 3, fileCount: 12, sizeBytes: 4_200_000, updatedAt: FakeData.now - FakeData.day),
        ],
        backups: [String: [CloudBackup]] = [
            FakeData.witcher.id: [
                CloudBackup(id: "bk-1", label: "Before the final boss", sizeBytes: 4_100_000, hostname: "desktop", downloadOptionTitle: nil, createdAt: FakeData.now - 7 * FakeData.day, isPinned: true),
                CloudBackup(id: "bk-2", label: nil, sizeBytes: 4_000_000, hostname: "desktop", downloadOptionTitle: nil, createdAt: FakeData.now - 14 * FakeData.day, isPinned: false),
            ],
        ],
        emulatorSaves: [String: [EmulatorSave]] = [
            FakeData.classic.id: [EmulatorSave(id: "es-1", name: "Slot 1", fileName: "metroid.srm", sizeBytes: 8_192, hostname: nil, modifiedAt: FakeData.now - 2 * FakeData.day, label: nil)],
        ],
        gifts: [CloudGift] = [CloudGift(id: "gift-1", months: 3, messageHtml: "<p>Enjoy!</p>", buyer: FakeData.ana, pendingAcceptance: true)],
        faults: FakeFaults = .launch
    ) {
        self.faults = faults
        self.active = ValueBroadcast(active)
        self.snapshots = ValueBroadcast(snapshots)
        backupList = ValueBroadcast(backups)
        saves = ValueBroadcast(emulatorSaves)
        self.gifts = ValueBroadcast(Dictionary(uniqueKeysWithValues: gifts.map { ($0.id, $0) }))
        gameList = ValueBroadcast(FakeData.games.compactMap { game in
            let snapshot = snapshots[game.id]
            let games = backups[game.id]
            guard snapshot != nil || games != nil else { return nil }
            return CloudGame(
                gameId: game.id, title: game.title, iconUrl: game.iconUrl, recompilationSlug: nil,
                snapshot: snapshot.map { CloudSnapshotSummary(fileCount: $0.fileCount, sizeBytes: $0.sizeBytes, updatedAt: $0.updatedAt, hostname: "desktop") },
                backups: games.map { CloudBackupsSummary(count: $0.count, sizeBytes: $0.reduce(0) { $0 + $1.sizeBytes }) }
            )
        })
    }

    public var cloudActive: AsyncStream<Bool> { active.stream { $0 == true } }
    public var currentCloudActive: Bool { active.value == true }

    public var confirmedMembership: AsyncStream<Bool?> { active.stream() }

    public func setActive(_ value: Bool?) { active.send(value) }

    public var changes: AsyncStream<Void> { events.stream() }

    public func cloudGames() async throws -> CloudGames { try await faults.check(.cloud); return CloudGames(games: gameList.value) }

    public func snapshot(gameId: String, recompilationSlug: String?) async throws -> CloudSnapshot? { try await faults.check(.cloud); return snapshots.value[gameId] }

    public func deleteSnapshot(gameId: String, recompilationSlug: String?) async throws -> Bool {
        try await faults.check(.cloud)
        guard snapshots.value[gameId] != nil else { return false }
        snapshots.update { $0[gameId] = nil }
        gameList.update { games in
            if let index = games.firstIndex(where: { $0.gameId == gameId }) { games[index].snapshot = nil }
        }
        events.send(())
        return true
    }

    public func backups(gameId: String) async throws -> [CloudBackup] { try await faults.check(.cloud); return backupList.value[gameId] ?? [] }

    public func snapshotFiles(snapshotId: String) async throws -> [CloudSnapshotFile] {
        try await faults.check(.cloud)
        return [CloudSnapshotFile(variant: .default, rawPath: "%USERPROFILE%/Documents/save.sav", relativePath: "save.sav", sizeBytes: 1_024, modifiedAt: FakeData.now - FakeData.day)]
    }

    public func emulatorSaves(gameId: String) async throws -> [EmulatorSave] { try await faults.check(.cloud); return saves.value[gameId] ?? [] }

    public func renameEmulatorSave(saveId: String, label: String) async throws -> Bool {
        try await faults.check(.cloud)
        return mutateSave(saveId) { $0.label = label }
    }

    public func deleteEmulatorSave(saveId: String) async throws -> Bool {
        try await faults.check(.cloud)
        guard saves.value.values.contains(where: { $0.contains { $0.id == saveId } }) else { return false }
        saves.update { all in for key in all.keys { all[key]?.removeAll { $0.id == saveId } } }
        events.send(())
        return true
    }

    public func renameBackup(backupId: String, label: String) async throws -> Bool {
        try await faults.check(.cloud)
        return mutateBackup(backupId) { $0.label = label }
    }

    public func setBackupPinned(backupId: String, pinned: Bool) async throws -> CloudBackupResult {
        try await faults.check(.cloud)
        // The real limit is decided by the API; this one just gives screens a way to hit it.
        let siblings = backupList.value.values.first { $0.contains { $0.id == backupId } } ?? []
        if pinned, siblings.filter(\.isPinned).count >= CloudRepositoryConstants.backupsPerGame - 1 { return .pinLimitReached }
        return mutateBackup(backupId) { $0.isPinned = pinned } ? .done : .failed
    }

    public func deleteBackup(backupId: String) async throws -> CloudBackupResult {
        try await faults.check(.cloud)
        guard let backup = backupList.value.values.joined().first(where: { $0.id == backupId }) else { return .failed }
        if backup.isPinned { return .pinnedCannotBeDeleted }
        backupList.update { all in for key in all.keys { all[key]?.removeAll { $0.id == backupId } } }
        events.send(())
        return .done
    }

    public func gift(giftId: String) async throws -> CloudGift {
        try await faults.check(.cloud)
        guard let gift = gifts.value[giftId] else { throw NotFoundError("Gift \(giftId) not found") }
        return gift
    }

    public func acceptGift(giftId: String) async throws -> Bool {
        try await faults.check(.cloud)
        guard gifts.value[giftId]?.pendingAcceptance == true else { return false }
        gifts.update { $0[giftId]?.pendingAcceptance = false }
        active.send(true)
        events.send(())
        return true
    }

    private func mutateBackup(_ id: String, _ change: (inout CloudBackup) -> Void) -> Bool {
        for (gameId, list) in backupList.value {
            if let index = list.firstIndex(where: { $0.id == id }) {
                backupList.update { change(&$0[gameId]![index]) }
                events.send(())
                return true
            }
        }
        return false
    }

    private func mutateSave(_ id: String, _ change: (inout EmulatorSave) -> Void) -> Bool {
        for (gameId, list) in saves.value {
            if let index = list.firstIndex(where: { $0.id == id }) {
                saves.update { change(&$0[gameId]![index]) }
                events.send(())
                return true
            }
        }
        return false
    }
}
