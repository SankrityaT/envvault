import ArgumentParser
import EnvVaultCore
import Foundation

struct SyncCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "sync",
        abstract: "Re-read .env files from disk and update vault"
    )

    @Argument(help: "Project name (syncs all if not provided)")
    var project: String?

    mutating func run() throws {
        let store = VaultStore()
        let projects: [VaultProject]

        if let name = project {
            guard let proj = store.getProject(byName: name) else {
                print("Error: Project '\(name)' not found")
                throw ExitCode.failure
            }
            projects = [proj]
        } else {
            projects = try store.listProjects()
        }

        for proj in projects {
            guard proj.folderExists else {
                print("  Skip '\(proj.displayName)' (folder missing)")
                continue
            }

            let existingEntries = try store.getEntries(for: proj.id)
            let existingKeys = Dictionary(
                existingEntries.map { ("\($0.sourceFile):\($0.key)", $0) },
                uniquingKeysWith: { first, _ in first }
            )

            let envFiles = ProjectScanner.findEnvFiles(in: proj.folderPath)
            var added = 0, updated = 0

            for envFile in envFiles {
                let filePath = (proj.folderPath as NSString).appendingPathComponent(envFile)
                let parsed = try EnvParser.parseFile(at: filePath)

                for parsedEntry in parsed {
                    let lookupKey = "\(envFile):\(parsedEntry.key)"
                    if let existing = existingKeys[lookupKey] {
                        if existing.value != parsedEntry.value {
                            try store.removeEntry(existing.id)
                            let newEntry = VaultEntry(projectId: proj.id, key: parsedEntry.key, value: parsedEntry.value, sourceFile: envFile)
                            try store.addEntry(newEntry)
                            updated += 1
                        }
                    } else {
                        let newEntry = VaultEntry(projectId: proj.id, key: parsedEntry.key, value: parsedEntry.value, sourceFile: envFile)
                        try store.addEntry(newEntry)
                        added += 1
                    }
                }
            }

            var updatedProj = proj
            updatedProj.lastSynced = Date()
            updatedProj.trackedFiles = envFiles
            try store.updateProject(updatedProj)

            print("  Synced '\(proj.displayName)': \(added) added, \(updated) updated")
        }
    }
}
