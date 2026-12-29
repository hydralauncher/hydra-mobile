public struct CloudGame: Sendable, Hashable {
    public var gameId: String
    public var title: String
    public var iconUrl: String?
    public var recompilationSlug: String?
    public var snapshot: CloudSnapshotSummary?
    public var backups: CloudBackupsSummary?

    public init(
        gameId: String,
        title: String,
        iconUrl: String?,
        recompilationSlug: String?,
        snapshot: CloudSnapshotSummary?,
        backups: CloudBackupsSummary?
    ) {
        self.gameId = gameId
        self.title = title
        self.iconUrl = iconUrl
        self.recompilationSlug = recompilationSlug
        self.snapshot = snapshot
        self.backups = backups
    }
}

public struct CloudGames: Sendable, Hashable {
    public var games: [CloudGame]
    public var hiddenAdultGames: Int
    public var hiddenAdultBytes: Int64

    public init(games: [CloudGame], hiddenAdultGames: Int = 0, hiddenAdultBytes: Int64 = 0) {
        self.games = games
        self.hiddenAdultGames = hiddenAdultGames
        self.hiddenAdultBytes = hiddenAdultBytes
    }
}

public struct CloudSnapshotSummary: Sendable, Hashable {
    public var fileCount: Int
    public var sizeBytes: Int64
    public var updatedAt: Int64
    public var hostname: String?

    public init(fileCount: Int, sizeBytes: Int64, updatedAt: Int64, hostname: String?) {
        self.fileCount = fileCount
        self.sizeBytes = sizeBytes
        self.updatedAt = updatedAt
        self.hostname = hostname
    }
}

public struct CloudBackupsSummary: Sendable, Hashable {
    public var count: Int
    public var sizeBytes: Int64

    public init(count: Int, sizeBytes: Int64) {
        self.count = count
        self.sizeBytes = sizeBytes
    }
}

public struct CloudSnapshot: Sendable, Hashable {
    public var id: String
    public var version: Int
    public var fileCount: Int
    public var sizeBytes: Int64
    public var updatedAt: Int64

    public init(id: String, version: Int, fileCount: Int, sizeBytes: Int64, updatedAt: Int64) {
        self.id = id
        self.version = version
        self.fileCount = fileCount
        self.sizeBytes = sizeBytes
        self.updatedAt = updatedAt
    }
}

public struct CloudBackup: Sendable, Hashable {
    public var id: String
    public var label: String?
    public var sizeBytes: Int64
    public var hostname: String?
    public var downloadOptionTitle: String?
    public var createdAt: Int64
    public var isPinned: Bool

    public init(
        id: String,
        label: String?,
        sizeBytes: Int64,
        hostname: String?,
        downloadOptionTitle: String?,
        createdAt: Int64,
        isPinned: Bool
    ) {
        self.id = id
        self.label = label
        self.sizeBytes = sizeBytes
        self.hostname = hostname
        self.downloadOptionTitle = downloadOptionTitle
        self.createdAt = createdAt
        self.isPinned = isPinned
    }
}

public enum CloudBackupResult: String, Sendable, CaseIterable {
    case done, pinLimitReached, pinnedCannotBeDeleted, failed
}

public struct CloudGift: Sendable, Hashable {
    public var id: String
    public var months: Int
    public var messageHtml: String?
    public var buyer: UserSummary?
    public var pendingAcceptance: Bool

    public init(id: String, months: Int, messageHtml: String?, buyer: UserSummary?, pendingAcceptance: Bool) {
        self.id = id
        self.months = months
        self.messageHtml = messageHtml
        self.buyer = buyer
        self.pendingAcceptance = pendingAcceptance
    }
}

public struct EmulatorSave: Sendable, Hashable {
    public var id: String
    public var name: String
    public var fileName: String?
    public var sizeBytes: Int64?
    public var hostname: String?
    public var modifiedAt: Int64?
    public var label: String?

    public init(
        id: String,
        name: String,
        fileName: String?,
        sizeBytes: Int64?,
        hostname: String?,
        modifiedAt: Int64?,
        label: String?
    ) {
        self.id = id
        self.name = name
        self.fileName = fileName
        self.sizeBytes = sizeBytes
        self.hostname = hostname
        self.modifiedAt = modifiedAt
        self.label = label
    }
}

public enum SnapshotVariant: Sendable, Hashable {
    case `default`
    case steamAccount(lastDigits: String)
    case profile(lastDigits: String)
}

public struct CloudSnapshotFile: Sendable, Hashable {
    public var variant: SnapshotVariant
    public var rawPath: String
    public var relativePath: String
    public var sizeBytes: Int64
    public var modifiedAt: Int64?

    public init(variant: SnapshotVariant, rawPath: String, relativePath: String, sizeBytes: Int64, modifiedAt: Int64?) {
        self.variant = variant
        self.rawPath = rawPath
        self.relativePath = relativePath
        self.sizeBytes = sizeBytes
        self.modifiedAt = modifiedAt
    }
}
