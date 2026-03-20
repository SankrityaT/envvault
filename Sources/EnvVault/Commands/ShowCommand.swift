import ArgumentParser
import EnvVaultCore
import Foundation

struct ShowCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "show",
        abstract: "Show entries for a project"
    )

    @Argument(help: "Project name")
    var project: String

    @Flag(name: .long, help: "Show actual values (requires auth)")
    var reveal = false

    mutating func run() throws {
        let store = VaultStore()

        guard let proj = store.getProject(byName: project) else {
            print("Error: Project '\(project)' not found")
            throw ExitCode.failure
        }

        if reveal {
            let auth = AuthManager()
            if !auth.hasValidSession {
                print("Authentication required to reveal values.")
                print("Enter master password:")
                guard let password = readSecureLine(), !password.isEmpty else {
                    print("Error: Password required")
                    throw ExitCode.failure
                }
                try auth.authenticateWithPassword(password)
            }
        }

        let entries = try store.getEntries(for: proj.id)

        if entries.isEmpty {
            print("No entries for '\(proj.displayName)'")
            return
        }

        let grouped = Dictionary(grouping: entries, by: { $0.sourceFile })

        print("Project: \(proj.displayName)")
        print("Path: \(proj.folderPath)")
        print(String(repeating: "\u{2500}", count: 60))

        for (file, fileEntries) in grouped.sorted(by: { $0.key < $1.key }) {
            print("\n  \(file):")
            for entry in fileEntries.sorted(by: { $0.key < $1.key }) {
                let value = reveal ? entry.value : maskValue(entry.value)
                print("    \(entry.key) = \(value)")
            }
        }
    }

    private func maskValue(_ value: String) -> String {
        if value.count <= 4 { return String(repeating: "\u{2022}", count: value.count) }
        let visible = String(value.prefix(2))
        return visible + String(repeating: "\u{2022}", count: min(value.count - 2, 20))
    }

    private func readSecureLine() -> String? {
        let password = String(cString: getpass(""))
        return password.isEmpty ? nil : password
    }
}
