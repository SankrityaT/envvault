import ArgumentParser
import EnvVaultCore
import Foundation

struct ExportCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "export",
        abstract: "Export encrypted vault bundle"
    )

    @Argument(help: "Output file path")
    var file: String

    mutating func run() throws {
        let auth = AuthManager()
        if !auth.hasValidSession {
            print("Authentication required for export.")
            print("Enter master password:")
            guard let password = readSecureLine(), !password.isEmpty else {
                print("Error: Password required")
                throw ExitCode.failure
            }
            try auth.authenticateWithPassword(password)
        }

        let store = VaultStore()
        let projects = try store.listProjects()
        var allEntries: [VaultEntry] = []
        for project in projects {
            allEntries.append(contentsOf: try store.getEntries(for: project.id))
        }

        print("Set a password for the export file:")
        guard let exportPassword = readSecureLine(), !exportPassword.isEmpty else {
            print("Error: Password required")
            throw ExitCode.failure
        }
        print("Confirm password:")
        guard let confirm = readSecureLine(), confirm == exportPassword else {
            print("Error: Passwords don't match")
            throw ExitCode.failure
        }

        let bundle = ExportBundle(projects: projects, entries: allEntries)
        let expandedPath = NSString(string: file).expandingTildeInPath
        try ExportManager.export(bundle: bundle, to: expandedPath, password: exportPassword)

        print("Exported \(projects.count) project(s) with \(allEntries.count) entries to \(expandedPath)")
    }

    private func readSecureLine() -> String? {
        let password = String(cString: getpass(""))
        return password.isEmpty ? nil : password
    }
}
