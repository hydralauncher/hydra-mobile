#if DEBUG
import Foundation
import HydraData
import HydraModel
import HydraUI

/// `-HydraOpen cloud.<state>` for the load states the fakes never reach. Wraps the screens'
/// repository (not the gift prompt's), changing only what the state needs.
struct DebugCloudRepository: CloudRepository {
    enum Mode: String {
        case loading = "cloud.loading"
        case failed = "cloud.failed"
        case empty = "cloud.empty"
        case inactive = "cloud.inactive"
        case giftHandled = "cloud.giftHandled"
    }

    let inner: any CloudRepository
    let mode: Mode

    static func wrap(_ inner: any CloudRepository) -> any CloudRepository {
        guard let mode = DebugOpen.first(Mode.self) else { return inner }
        return DebugCloudRepository(inner: inner, mode: mode)
    }

    private func load<T>(_ empty: T, _ real: () async throws -> T) async throws -> T {
        switch mode {
        case .loading:
            try await Task.sleep(for: .seconds(86_400))
            return empty
        case .failed: throw URLError(.notConnectedToInternet)
        case .empty: return empty
        default: return try await real()
        }
    }

    var cloudActive: AsyncStream<Bool> {
        guard mode == .inactive else { return inner.cloudActive }
        return AsyncStream { $0.yield(false) }
    }
    var currentCloudActive: Bool { mode == .inactive ? false : inner.currentCloudActive }
    var confirmedMembership: AsyncStream<Bool?> { inner.confirmedMembership }
    var changes: AsyncStream<Void> { inner.changes }

    func cloudGames() async throws -> CloudGames { try await load(CloudGames(games: [])) { try await inner.cloudGames() } }
    func snapshot(gameId: String, recompilationSlug: String?) async throws -> CloudSnapshot? {
        try await load(nil) { try await inner.snapshot(gameId: gameId, recompilationSlug: recompilationSlug) }
    }
    func backups(gameId: String) async throws -> [CloudBackup] { try await load([]) { try await inner.backups(gameId: gameId) } }
    func emulatorSaves(gameId: String) async throws -> [EmulatorSave] {
        try await load([]) { try await inner.emulatorSaves(gameId: gameId) }
    }
    func snapshotFiles(snapshotId: String) async throws -> [CloudSnapshotFile] { try await inner.snapshotFiles(snapshotId: snapshotId) }
    func gift(giftId: String) async throws -> CloudGift {
        var gift = try await load(nil) { try await inner.gift(giftId: giftId) as CloudGift? }
            ?? CloudGift(id: giftId, months: 1, messageHtml: nil, buyer: nil, pendingAcceptance: false)
        if mode == .giftHandled { gift.pendingAcceptance = false }
        return gift
    }

    func deleteSnapshot(gameId: String, recompilationSlug: String?) async throws -> Bool {
        try await inner.deleteSnapshot(gameId: gameId, recompilationSlug: recompilationSlug)
    }
    func renameEmulatorSave(saveId: String, label: String) async throws -> Bool { try await inner.renameEmulatorSave(saveId: saveId, label: label) }
    func deleteEmulatorSave(saveId: String) async throws -> Bool { try await inner.deleteEmulatorSave(saveId: saveId) }
    func renameBackup(backupId: String, label: String) async throws -> Bool { try await inner.renameBackup(backupId: backupId, label: label) }
    func setBackupPinned(backupId: String, pinned: Bool) async throws -> CloudBackupResult {
        try await inner.setBackupPinned(backupId: backupId, pinned: pinned)
    }
    func deleteBackup(backupId: String) async throws -> CloudBackupResult { try await inner.deleteBackup(backupId: backupId) }
    func acceptGift(giftId: String) async throws -> Bool { try await inner.acceptGift(giftId: giftId) }
}
#endif
