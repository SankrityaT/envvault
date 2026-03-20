import ArgumentParser
import EnvVaultCore
import Foundation

struct AddCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "add",
        abstract: "Register a project and import its .env files"
    )

    @Argument(help: "Path to the project directory")
    var path: String

    @Option(name: .long, help: "Custom name for the project")
    var name: String?

    mutating func run() throws {
        let expandedPath = NSString(string: path).expandingTildeInPath
        let fm = FileManager.default

        guard fm.fileExists(atPath: expandedPath) else {
            print("Error: Directory not found: \(expandedPath)")
            throw ExitCode.failure
        }

        let store = VaultStore()
        let envFiles = ProjectScanner.findEnvFiles(in: expandedPath)

        guard !envFiles.isEmpty else {
            print("No .env files found in \(expandedPath)")
            throw ExitCode.failure
        }

        let projectName = name ?? URL(fileURLWithPath: expandedPath).lastPathComponent
        let project = VaultProject(name: projectName, folderPath: expandedPath, trackedFiles: envFiles)
        try store.addProject(project)

        var totalEntries = 0
        for envFile in envFiles {
            let filePath = (expandedPath as NSString).appendingPathComponent(envFile)
            let entries = try store.importEnvFile(at: filePath, for: project)
            totalEntries += entries.count
            print("  Imported \(entries.count) entries from \(envFile)")
        }

        print("Added '\(projectName)' with \(totalEntries) entries from \(envFiles.count) file(s)")
    }
}
