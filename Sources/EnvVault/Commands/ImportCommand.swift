import ArgumentParser
import EnvVaultCore
import Foundation

struct ImportCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "import",
        abstract: "Import encrypted vault bundle"
    )

    @Argument(help: "Import file path")
    var file: String

    @Option(name: .long, help: "Conflict resolution: skip, overwrite, rename")
    var onConflict: String = "skip"

    mutating func run() throws {
        let expandedPath = NSString(string: file).expandingTildeInPath

        guard FileManager.default.fileExists(atPath: expandedPath) else {
            print("Error: File not found: \(expandedPath)")
            throw ExitCode.failure
        }

        print("Enter password for import file:")
        guard let password = readSecureLine(), !password.isEmpty else {
            print("Error: Password required")
            throw ExitCode.failure
        }

        let bundle = try ExportManager.importBundle(from: expandedPath, password: password)
        let store = VaultStore()
        let existingProjects = try store.listProjects()
        let existingNames = Set(existingProjects.map { $0.displayName.lowercased() })

        var imported = 0
        for project in bundle.projects {
            let projectEntries = bundle.entries.filter { $0.projectId == project.id }

            if existingNames.contains(project.displayName.lowercased()) {
                switch onConflict {
                case "overwrite":
                    if let existing = store.getProject(byName: project.displayName) {
                        try store.removeProject(existing.id)
                    }
                case "rename":
                    var renamed = project
                    renamed.name = project.name + " (imported)"
                    renamed.id = UUID()
                    let renamedEntries = projectEntries.map { entry in
                        VaultEntry(projectId: renamed.id, key: entry.key, value: entry.value, sourceFile: entry.sourceFile)
                    }
                    try store.addProject(renamed)
                    try store.addEntries(renamedEntries)
                    imported += 1
                    print("  Imported: \(renamed.displayName) (\(renamedEntries.count) entries)")
                    continue
                default:
                    print("  Skip '\(project.displayName)' (already exists)")
                    continue
                }
            }

            var newProject = project
            newProject.id = UUID()
            let newEntries = projectEntries.map { entry in
                VaultEntry(projectId: newProject.id, key: entry.key, value: entry.value, sourceFile: entry.sourceFile)
            }
            try store.addProject(newProject)
            try store.addEntries(newEntries)
            imported += 1
            print("  Imported: \(project.displayName) (\(newEntries.count) entries)")
        }

        print("\nImported \(imported) project(s).")
    }

    private func readSecureLine() -> String? {
        let password = String(cString: getpass(""))
        return password.isEmpty ? nil : password
    }
}
