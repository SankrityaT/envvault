import Foundation
import EnvVaultCore
import SwiftUI

@MainActor
public final class AppViewModel: ObservableObject {
    @Published var isUnlocked = false
    @Published var projects: [VaultProject] = []
    @Published var selectedProjectId: UUID?
    @Published var entries: [VaultEntry] = []
    @Published var searchQuery = ""
    @Published var searchResults: [VaultEntry] = []
    @Published var errorMessage: String?
    @Published var showingSettings = false

    let store: VaultStore
    let auth: AuthManager

    public init() {
        self.store = VaultStore()
        self.auth = AuthManager()
    }

    var selectedProject: VaultProject? {
        projects.first { $0.id == selectedProjectId }
    }

    func loadProjects() {
        do {
            projects = try store.listProjects()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadEntries(for projectId: UUID) {
        do {
            entries = try store.getEntries(for: projectId)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func selectProject(_ id: UUID) {
        selectedProjectId = id
        loadEntries(for: id)
    }

    func addProject(at path: String) {
        do {
            let envFiles = ProjectScanner.findEnvFiles(in: path)

            if !envFiles.isEmpty {
                // This folder itself has .env files — add it as a project
                let name = URL(fileURLWithPath: path).lastPathComponent
                let project = VaultProject(name: name, folderPath: path, trackedFiles: envFiles)
                try store.addProject(project)

                for envFile in envFiles {
                    let filePath = (path as NSString).appendingPathComponent(envFile)
                    _ = try store.importEnvFile(at: filePath, for: project)
                }

                loadProjects()
                selectProject(project.id)
            } else {
                // No .env files here — scan subdirectories for projects
                let existingPaths = Set((try store.listProjects()).map { $0.folderPath })
                let results = ProjectScanner.scan(root: path)

                if results.isEmpty {
                    errorMessage = "No .env files found in this folder or its subdirectories."
                    return
                }

                var lastProjectId: UUID?
                for result in results {
                    if existingPaths.contains(result.path) { continue }

                    let name = URL(fileURLWithPath: result.path).lastPathComponent
                    let project = VaultProject(name: name, folderPath: result.path, trackedFiles: result.envFiles)
                    try store.addProject(project)

                    for envFile in result.envFiles {
                        let filePath = (result.path as NSString).appendingPathComponent(envFile)
                        _ = try store.importEnvFile(at: filePath, for: project)
                    }
                    lastProjectId = project.id
                }

                loadProjects()
                if let id = lastProjectId {
                    selectProject(id)
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func updateEntry(_ entry: VaultEntry, newValue: String) {
        do {
            try store.updateEntry(entry.id, newValue: newValue)

            // Auto-write to disk if project folder exists
            if let project = store.getProject(byId: entry.projectId), project.folderExists {
                let updatedEntry = VaultEntry(
                    id: entry.id, projectId: entry.projectId,
                    key: entry.key, value: newValue,
                    sourceFile: entry.sourceFile,
                    createdAt: entry.createdAt, updatedAt: Date()
                )
                try RestoreManager.restore(entries: [updatedEntry], to: project.folderPath)
            }

            // Refresh UI
            if let pid = selectedProjectId {
                loadEntries(for: pid)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteEntry(_ entry: VaultEntry) {
        do {
            try store.removeEntry(entry.id)
            if let pid = selectedProjectId {
                loadEntries(for: pid)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func removeProject(_ id: UUID) {
        do {
            try store.removeProject(id)
            if selectedProjectId == id {
                selectedProjectId = nil
                entries = []
            }
            loadProjects()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func syncProject(_ id: UUID) {
        do {
            guard var project = store.getProject(byId: id), project.folderExists else { return }

            let existingEntries = try store.getEntries(for: id)
            let existingKeys = Dictionary(
                existingEntries.map { ("\($0.sourceFile):\($0.key)", $0) },
                uniquingKeysWith: { first, _ in first }
            )

            let envFiles = ProjectScanner.findEnvFiles(in: project.folderPath)

            for envFile in envFiles {
                let filePath = (project.folderPath as NSString).appendingPathComponent(envFile)
                let parsed = try EnvParser.parseFile(at: filePath)

                for parsedEntry in parsed {
                    let lookupKey = "\(envFile):\(parsedEntry.key)"
                    if let existing = existingKeys[lookupKey] {
                        if existing.value != parsedEntry.value {
                            try store.removeEntry(existing.id)
                            let newEntry = VaultEntry(projectId: id, key: parsedEntry.key, value: parsedEntry.value, sourceFile: envFile)
                            try store.addEntry(newEntry)
                        }
                    } else {
                        let newEntry = VaultEntry(projectId: id, key: parsedEntry.key, value: parsedEntry.value, sourceFile: envFile)
                        try store.addEntry(newEntry)
                    }
                }
            }

            project.lastSynced = Date()
            project.trackedFiles = envFiles
            try store.updateProject(project)

            loadProjects()
            loadEntries(for: id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func restoreProject(_ id: UUID, to path: String? = nil) {
        do {
            guard let project = store.getProject(byId: id) else { return }
            let targetPath = path ?? project.folderPath
            let projectEntries = try store.getEntries(for: id)
            try RestoreManager.restore(entries: projectEntries, to: targetPath)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func performSearch() {
        guard !searchQuery.isEmpty else {
            searchResults = []
            return
        }
        do {
            let allEntries = try store.getAllEntries()
            searchResults = SearchEngine.search(query: searchQuery, in: allEntries)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func unlockWithBiometrics() async {
        do {
            try await auth.authenticateWithBiometrics()
            isUnlocked = true
            loadProjects()
        } catch {
            // Biometrics unavailable or failed — user can use password
        }
    }

    func unlockWithPassword(_ password: String) {
        do {
            try auth.authenticateWithPassword(password)
            isUnlocked = true
            loadProjects()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
