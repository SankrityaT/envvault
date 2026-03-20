import ArgumentParser
import EnvVaultCore
import Foundation

struct ListCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "List all projects in the vault"
    )

    mutating func run() throws {
        let store = VaultStore()
        let projects = try store.listProjects()

        if projects.isEmpty {
            print("No projects in vault. Run 'envvault add <path>' or 'envvault scan' to get started.")
            return
        }

        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .short
        dateFormatter.timeStyle = .short

        print(String(format: "%-20s %-40s %-8s %-20s %s", "NAME", "PATH", "ENTRIES", "LAST SYNCED", "STATUS"))
        print(String(repeating: "\u{2500}", count: 100))

        for project in projects {
            let entries = try store.getEntries(for: project.id)
            let status = project.folderExists ? "\u{2713}" : "MISSING"
            let synced = dateFormatter.string(from: project.lastSynced)

            print(String(format: "%-20s %-40s %-8d %-20s %s",
                String(project.displayName.prefix(19)),
                String(project.folderPath.prefix(39)),
                entries.count,
                synced,
                status
            ))
        }
    }
}
