import Foundation

public struct CloudSavesUsageDTO: Codable, Sendable {
    public let cloudSaves: [CloudSaveUsageDTO]?
    public let hiddenAdultGames: HiddenAdultSavesDTO?

    public init(cloudSaves: [CloudSaveUsageDTO]? = nil, hiddenAdultGames: HiddenAdultSavesDTO? = nil) {
        self.cloudSaves = cloudSaves
        self.hiddenAdultGames = hiddenAdultGames
    }
}

public struct HiddenAdultSavesDTO: Codable, Sendable {
    public let count: Int?
    public let sizeInBytes: Int64?

    public init(count: Int? = nil, sizeInBytes: Int64? = nil) {
        self.count = count
        self.sizeInBytes = sizeInBytes
    }
}

public struct CloudSaveUsageDTO: Codable, Sendable {
    public let objectId: String
    public let shop: String
    public let recompilationSlug: String?
    public let title: String?
    public let iconUrl: String?
    public let fileCount: Int?
    public let totalSizeBytes: Int64?
    public let version: Int?
    public let platform: String?
    public let hostname: String?
    public let updatedAt: String?

    public init(
        objectId: String,
        shop: String,
        recompilationSlug: String? = nil,
        title: String? = nil,
        iconUrl: String? = nil,
        fileCount: Int? = nil,
        totalSizeBytes: Int64? = nil,
        version: Int? = nil,
        platform: String? = nil,
        hostname: String? = nil,
        updatedAt: String? = nil
    ) {
        self.objectId = objectId
        self.shop = shop
        self.recompilationSlug = recompilationSlug
        self.title = title
        self.iconUrl = iconUrl
        self.fileCount = fileCount
        self.totalSizeBytes = totalSizeBytes
        self.version = version
        self.platform = platform
        self.hostname = hostname
        self.updatedAt = updatedAt
    }
}

public struct SubscriptionUsageDTO: Codable, Sendable {
    public let gameArtifacts: [String: GameArtifactsUsageDTO]?

    public init(gameArtifacts: [String: GameArtifactsUsageDTO]? = nil) {
        self.gameArtifacts = gameArtifacts
    }
}

public struct GameArtifactsUsageDTO: Codable, Sendable {
    public let objectId: String
    public let shop: String
    public let iconUrl: String?
    public let artifactsLengthInBytes: Int64?
    public let backupCount: Int?

    public init(
        objectId: String,
        shop: String,
        iconUrl: String? = nil,
        artifactsLengthInBytes: Int64? = nil,
        backupCount: Int? = nil
    ) {
        self.objectId = objectId
        self.shop = shop
        self.iconUrl = iconUrl
        self.artifactsLengthInBytes = artifactsLengthInBytes
        self.backupCount = backupCount
    }
}

public struct CloudSnapshotDTO: Codable, Sendable {
    public let id: String
    public let version: Int?
    public let createdAt: String?
    public let updatedAt: String?
    public let fileCount: Int?
    public let totalSizeBytes: Int64?

    public init(
        id: String,
        version: Int? = nil,
        createdAt: String? = nil,
        updatedAt: String? = nil,
        fileCount: Int? = nil,
        totalSizeBytes: Int64? = nil
    ) {
        self.id = id
        self.version = version
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.fileCount = fileCount
        self.totalSizeBytes = totalSizeBytes
    }
}

public struct GameArtifactDTO: Codable, Sendable {
    public let id: String
    public let artifactLengthInBytes: Int64?
    public let hostname: String?
    public let createdAt: String?
    public let updatedAt: String?
    public let label: String?
    public let isFrozen: Bool?

    public init(
        id: String,
        artifactLengthInBytes: Int64? = nil,
        hostname: String? = nil,
        createdAt: String? = nil,
        updatedAt: String? = nil,
        label: String? = nil,
        isFrozen: Bool? = nil
    ) {
        self.id = id
        self.artifactLengthInBytes = artifactLengthInBytes
        self.hostname = hostname
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.label = label
        self.isFrozen = isFrozen
    }
}

public struct GameArtifactLabelDTO: Codable, Sendable {
    public let label: String

    public init(label: String) {
        self.label = label
    }
}

public struct CloudGiftDTO: Codable, Sendable {
    public let id: String
    public let durationMonths: Int?
    public let message: String?
    public let status: String?
    public let buyer: CloudGiftUserDTO?

    public init(
        id: String,
        durationMonths: Int? = nil,
        message: String? = nil,
        status: String? = nil,
        buyer: CloudGiftUserDTO? = nil
    ) {
        self.id = id
        self.durationMonths = durationMonths
        self.message = message
        self.status = status
        self.buyer = buyer
    }
}

public struct CloudGiftUserDTO: Codable, Sendable {
    public let id: String
    public let displayName: String?
    public let profileImageUrl: String?

    public init(id: String, displayName: String? = nil, profileImageUrl: String? = nil) {
        self.id = id
        self.displayName = displayName
        self.profileImageUrl = profileImageUrl
    }
}

public struct EmulationSaveDTO: Codable, Sendable {
    public let id: String
    public let platform: String?
    public let fileName: String?
    public let label: String?
    public let hostname: String?
    public let artifactLengthInBytes: Int64?
    public let localLastModifiedAt: String?
    public let updatedAt: String?
    public let objectId: String?

    public init(
        id: String,
        platform: String? = nil,
        fileName: String? = nil,
        label: String? = nil,
        hostname: String? = nil,
        artifactLengthInBytes: Int64? = nil,
        localLastModifiedAt: String? = nil,
        updatedAt: String? = nil,
        objectId: String? = nil
    ) {
        self.id = id
        self.platform = platform
        self.fileName = fileName
        self.label = label
        self.hostname = hostname
        self.artifactLengthInBytes = artifactLengthInBytes
        self.localLastModifiedAt = localLastModifiedAt
        self.updatedAt = updatedAt
        self.objectId = objectId
    }
}

public struct EmulationSaveLabelDTO: Codable, Sendable {
    public let label: String

    public init(label: String) {
        self.label = label
    }
}

public struct SnapshotManifestDTO: Codable, Sendable {
    public let variants: [SnapshotVariantDTO]?
    public let files: [SnapshotFileDTO]?

    public init(variants: [SnapshotVariantDTO]? = nil, files: [SnapshotFileDTO]? = nil) {
        self.variants = variants
        self.files = files
    }
}

public struct SnapshotVariantDTO: Codable, Sendable {
    public let variantId: JSONValue
    public let kind: String?
    public let steamId64: String?
    public let concreteFolderId: String?

    public init(
        variantId: JSONValue,
        kind: String? = nil,
        steamId64: String? = nil,
        concreteFolderId: String? = nil
    ) {
        self.variantId = variantId
        self.kind = kind
        self.steamId64 = steamId64
        self.concreteFolderId = concreteFolderId
    }
}

public struct SnapshotFileDTO: Codable, Sendable {
    public let variantId: JSONValue
    public let rawPath: String?
    public let relativePath: String?
    public let sizeBytes: Int64?
    public let lastModifiedAt: String?

    public init(
        variantId: JSONValue,
        rawPath: String? = nil,
        relativePath: String? = nil,
        sizeBytes: Int64? = nil,
        lastModifiedAt: String? = nil
    ) {
        self.variantId = variantId
        self.rawPath = rawPath
        self.relativePath = relativePath
        self.sizeBytes = sizeBytes
        self.lastModifiedAt = lastModifiedAt
    }
}
