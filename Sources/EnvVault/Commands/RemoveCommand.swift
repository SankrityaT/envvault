import ArgumentParser
import EnvVaultCore
import Foundation

struct RemoveCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "remove",
        abstract: "Remove a project from the vault"
    )

    @Argument(help: "Project name")
    var project: String

    @Flag(name: .long, help: "Skip confirmation prompt")
    var force = false

    mutating func run() throws {
        let store = VaultStore()

        guard let proj = store.getProject(byName: project) else {
            print("Error: Project '\(project)' not found")
            throw ExitCode.failure
        }

        let entries = try store.getEntries(for: proj.id)

        if !force {
            print("Remove '\(proj.displayName)' with \(entries.count) entries? (y/N)")
            guard readLine()?.lowercased() == "y" else {
                print("Cancelled.")
                return
            }
        }

        try store.removeProject(proj.id)
        print("Removed '\(proj.displayName)'")
    }
}
