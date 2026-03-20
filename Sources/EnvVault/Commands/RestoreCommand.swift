import ArgumentParser
import EnvVaultCore
import Foundation

struct RestoreCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "restore",
        abstract: "Write .env files back to disk from vault"
    )

    @Argument(help: "Project name")
    var project: String

    @Argument(help: "Target directory (defaults to project's original path)")
    var path: String?

    mutating func run() throws {
        let store = VaultStore()

        guard let proj = store.getProject(byName: project) else {
            print("Error: Project '\(project)' not found")
            throw ExitCode.failure
        }

        let targetPath = path.map { NSString(string: $0).expandingTildeInPath } ?? proj.folderPath
        let entries = try store.getEntries(for: proj.id)

        guard !entries.isEmpty else {
            print("No entries to restore for '\(proj.displayName)'")
            return
        }

        try RestoreManager.restore(entries: entries, to: targetPath)

        let files = Set(entries.map { $0.sourceFile })
        print("Restored \(entries.count) entries to \(targetPath)")
        for file in files.sorted() {
            let count = entries.filter { $0.sourceFile == file }.count
            print("  \(file): \(count) entries")
        }
    }
}
