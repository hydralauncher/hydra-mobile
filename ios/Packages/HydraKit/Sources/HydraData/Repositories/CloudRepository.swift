import Foundation
import HydraModel

/// Hydra Cloud saves, backups and gifts. Port of Android's `CloudRepository` in
/// core/data/.../repository/Repositories.kt.
public protocol CloudRepository: Sendable {
    /// Kotlin's `cloudActive: StateFlow`; replays the current value.
    var cloudActive: AsyncStream<Bool> { get }
    var currentCloudActive: Bool { get }

    var confirmedMembership: AsyncStream<Bool?> { get }

    /// Fires when saves or backups changed (Kotlin's `changes: SharedFlow<Unit>`); no replay.
    var changes: AsyncStream<Void> { get }

    func cloudGames() async throws -> CloudGames

    func snapshot(gameId: String, recompilationSlug: String?) async throws -> CloudSnapshot?

    func deleteSnapshot(gameId: String, recompilationSlug: String?) async throws -> Bool

    func backups(gameId: String) async throws -> [CloudBackup]

    func snapshotFiles(snapshotId: String) async throws -> [CloudSnapshotFile]

    func emulatorSaves(gameId: String) async throws -> [EmulatorSave]

    func renameEmulatorSave(saveId: String, label: String) async throws -> Bool

    func deleteEmulatorSave(saveId: String) async throws -> Bool

    func renameBackup(backupId: String, label: String) async throws -> Bool

    func setBackupPinned(backupId: String, pinned: Bool) async throws -> CloudBackupResult

    func deleteBackup(backupId: String) async throws -> CloudBackupResult

    func gift(giftId: String) async throws -> CloudGift

    func acceptGift(giftId: String) async throws -> Bool
}

/// Kotlin's `CloudRepository.Companion`.
public enum CloudRepositoryConstants {
    public static let backupShops: Set<String> = ["steam", "launchbox"]
    public static let backupsPerGame = 4
    public static let backupLabelMax = 255
}
