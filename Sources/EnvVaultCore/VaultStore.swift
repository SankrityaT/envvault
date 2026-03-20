import Foundation

public enum VaultError: Error, LocalizedError {
    case projectNotFound
    case corruptIndex
    case backupRestoreFailed

    public var errorDescription: String? {
        switch self {
        case .projectNotFound: return "Project not found in vault"
        case .corruptIndex: return "Vault index is corrupt"
        case .backupRestoreFailed: return "Failed to restore vault from backup"
        }
    }
}

public final class VaultStore {
    private let vaultPath: String
    public let keychain: KeychainManager
    private var index: VaultIndex

    private var indexPath: String { (vaultPath as NSString).appendingPathComponent("vault.json") }
    private var backupPath: String { (vaultPath as NSString).appendingPathComponent("vault.json.bak") }

    public init(vaultPath: String = NSString(string: "~/.envvault").expandingTildeInPath, keychain: KeychainManager = KeychainManager()) {
        self.vaultPath = vaultPath
        self.keychain = keychain

        if let data = try? Data(contentsOf: URL(fileURLWithPath: (vaultPath as NSString).appendingPathComponent("vault.json"))) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if let loaded = try? decoder.decode(VaultIndex.self, from: data) {
                self.index = loaded
                return
            }
        }
        self.index = VaultIndex()
    }

    // MARK: - Projects

    public func addProject(_ project: VaultProject) throws {
        index.projects.append(project)
        try saveIndex()
    }

    public func listProjects() throws -> [VaultProject] {
        return index.projects
    }

    public func getProject(byName name: String) -> VaultProject? {
        index.projects.first { $0.name.lowercased() == name.lowercased() || $0.displayName.lowercased() == name.lowercased() }
    }

    public func getProject(byId id: UUID) -> VaultProject? {
        index.projects.first { $0.id == id }
    }

    public func removeProject(_ id: UUID) throws {
        index.projects.removeAll { $0.id == id }
        index.entries.removeAll { $0.projectId == id }
        try keychain.delete(key: "project-values-\(id.uuidString)")
        try saveIndex()
    }

    public func updateProject(_ project: VaultProject) throws {
        guard let idx = index.projects.firstIndex(where: { $0.id == project.id }) else {
            throw VaultError.projectNotFound
        }
        index.projects[idx] = project
        try saveIndex()
    }

    // MARK: - Entries

    public func addEntry(_ entry: VaultEntry) throws {
        let entryIndex = EntryIndex(from: entry)
        index.entries.append(entryIndex)
        try saveIndex()
        try saveValueToKeychain(entry)
    }

    public func addEntries(_ entries: [VaultEntry]) throws {
        for entry in entries {
            let entryIndex = EntryIndex(from: entry)
            index.entries.append(entryIndex)
        }
        try saveIndex()

        let grouped = Dictionary(grouping: entries, by: { $0.projectId })
        for (projectId, projectEntries) in grouped {
            var existing = loadValuesFromKeychain(projectId: projectId)
            for entry in projectEntries {
                existing[entry.id.uuidString] = entry.value
            }
            try saveValuesToKeychain(projectId: projectId, values: existing)
        }
    }

    public func getEntries(for projectId: UUID) throws -> [VaultEntry] {
        let entryIndices = index.entries.filter { $0.projectId == projectId }
        let values = loadValuesFromKeychain(projectId: projectId)

        return entryIndices.map { ei in
            VaultEntry(
                id: ei.id,
                projectId: ei.projectId,
                key: ei.key,
                value: values[ei.id.uuidString] ?? "",
                sourceFile: ei.sourceFile,
                createdAt: ei.createdAt,
                updatedAt: ei.updatedAt
            )
        }
    }

    public func getAllEntries() throws -> [VaultEntry] {
        var all: [VaultEntry] = []
        let projectIds = Set(index.entries.map { $0.projectId })
        for pid in projectIds {
            all.append(contentsOf: try getEntries(for: pid))
        }
        return all
    }

    public func updateEntry(_ entryId: UUID, newValue: String) throws {
        guard let idx = index.entries.firstIndex(where: { $0.id == entryId }) else { return }
        index.entries[idx].updatedAt = Date()
        try saveIndex()

        let projectId = index.entries[idx].projectId
        var values = loadValuesFromKeychain(projectId: projectId)
        values[entryId.uuidString] = newValue
        try saveValuesToKeychain(projectId: projectId, values: values)
    }

    public func removeEntry(_ entryId: UUID) throws {
        guard let entry = index.entries.first(where: { $0.id == entryId }) else { return }
        let projectId = entry.projectId
        index.entries.removeAll { $0.id == entryId }
        try saveIndex()

        var values = loadValuesFromKeychain(projectId: projectId)
        values.removeValue(forKey: entryId.uuidString)
        try saveValuesToKeychain(projectId: projectId, values: values)
    }

    // MARK: - Bulk operations

    public func importEnvFile(at path: String, for project: VaultProject) throws -> [VaultEntry] {
        let parsed = try EnvParser.parseFile(at: path)
        let fileName = URL(fileURLWithPath: path).lastPathComponent

        let entries = parsed.map { parsedEntry in
            VaultEntry(
                projectId: project.id,
                key: parsedEntry.key,
                value: parsedEntry.value,
                sourceFile: fileName
            )
        }

        try addEntries(entries)

        var updatedProject = project
        if !updatedProject.trackedFiles.contains(fileName) {
            updatedProject.trackedFiles.append(fileName)
            try updateProject(updatedProject)
        }

        return entries
    }

    // MARK: - Private

    private func saveIndex() throws {
        try FileManager.default.createDirectory(atPath: vaultPath, withIntermediateDirectories: true)

        if FileManager.default.fileExists(atPath: indexPath) {
            try? FileManager.default.removeItem(atPath: backupPath)
            try? FileManager.default.copyItem(atPath: indexPath, toPath: backupPath)
        }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .prettyPrinted
        let data = try encoder.encode(index)
        try data.write(to: URL(fileURLWithPath: indexPath))
    }

    private func saveValueToKeychain(_ entry: VaultEntry) throws {
        var values = loadValuesFromKeychain(projectId: entry.projectId)
        values[entry.id.uuidString] = entry.value
        try saveValuesToKeychain(projectId: entry.projectId, values: values)
    }

    private func saveValuesToKeychain(projectId: UUID, values: [String: String]) throws {
        let data = try JSONEncoder().encode(values)
        try keychain.save(key: "project-values-\(projectId.uuidString)", data: data)
    }

    private func loadValuesFromKeychain(projectId: UUID) -> [String: String] {
        guard let data = try? keychain.load(key: "project-values-\(projectId.uuidString)"),
              let values = try? JSONDecoder().decode([String: String].self, from: data) else {
            return [:]
        }
        return values
    }
}
