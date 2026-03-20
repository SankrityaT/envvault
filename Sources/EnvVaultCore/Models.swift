import Foundation

public struct VaultProject: Identifiable, Codable, Hashable {
    public var id: UUID
    public var name: String
    public var folderPath: String
    public var lastSynced: Date
    public var trackedFiles: [String]

    public init(id: UUID = UUID(), name: String, folderPath: String, lastSynced: Date = Date(), trackedFiles: [String] = []) {
        self.id = id
        self.name = name
        self.folderPath = folderPath
        self.lastSynced = lastSynced
        self.trackedFiles = trackedFiles
    }

    public var displayName: String {
        name.isEmpty ? URL(fileURLWithPath: folderPath).lastPathComponent : name
    }

    public var folderExists: Bool {
        FileManager.default.fileExists(atPath: folderPath)
    }
}

public struct VaultEntry: Identifiable, Codable, Hashable {
    public var id: UUID
    public var projectId: UUID
    public var key: String
    public var value: String
    public var sourceFile: String
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), projectId: UUID, key: String, value: String, sourceFile: String, createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id
        self.projectId = projectId
        self.key = key
        self.value = value
        self.sourceFile = sourceFile
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct VaultIndex: Codable {
    public var version: Int
    public var projects: [VaultProject]
    public var entries: [EntryIndex]

    public init(version: Int = 1, projects: [VaultProject] = [], entries: [EntryIndex] = []) {
        self.version = version
        self.projects = projects
        self.entries = entries
    }
}

public struct EntryIndex: Codable {
    public var id: UUID
    public var projectId: UUID
    public var key: String
    public var sourceFile: String
    public var createdAt: Date
    public var updatedAt: Date

    public init(from entry: VaultEntry) {
        self.id = entry.id
        self.projectId = entry.projectId
        self.key = entry.key
        self.sourceFile = entry.sourceFile
        self.createdAt = entry.createdAt
        self.updatedAt = entry.updatedAt
    }
}

public struct VaultConfig: Codable {
    public var version: Int
    public var scanRoots: [String]
    public var vaultPath: String

    public init(version: Int = 1, scanRoots: [String] = [], vaultPath: String = "~/.envvault") {
        self.version = version
        self.scanRoots = scanRoots
        self.vaultPath = vaultPath
    }

    public var expandedVaultPath: String {
        NSString(string: vaultPath).expandingTildeInPath
    }
}
