import ArgumentParser
import EnvVaultCore
import Foundation

struct ScanCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "scan",
        abstract: "Auto-scan directories for projects with .env files"
    )

    @Argument(help: "Directory to scan (uses configured scan roots if not provided)")
    var path: String?

    mutating func run() throws {
        let store = VaultStore()
        var roots: [String] = []

        if let path = path {
            roots = [NSString(string: path).expandingTildeInPath]
        } else {
            let configPath = NSString(string: "~/.envvault/config.json").expandingTildeInPath
            if let data = try? Data(contentsOf: URL(fileURLWithPath: configPath)),
               let config = try? JSONDecoder().decode(VaultConfig.self, from: data),
               !config.scanRoots.isEmpty {
                roots = config.scanRoots.map { NSString(string: $0).expandingTildeInPath }
            } else {
                print("No scan path provided and no scan roots configured.")
                print("Run 'envvault init --scan-roots ~/Projects' or provide a path.")
                throw ExitCode.failure
            }
        }

        let existingProjects = try store.listProjects()
        let existingPaths = Set(existingProjects.map { $0.folderPath })

        var added = 0
        for root in roots {
            print("Scanning \(root)...")
            let results = ProjectScanner.scan(root: root)

            for result in results {
                if existingPaths.contains(result.path) {
                    print("  Skip (already tracked): \(result.path)")
                    continue
                }

                let name = URL(fileURLWithPath: result.path).lastPathComponent
                let project = VaultProject(name: name, folderPath: result.path, trackedFiles: result.envFiles)
                try store.addProject(project)

                var entryCount = 0
                for envFile in result.envFiles {
                    let filePath = (result.path as NSString).appendingPathComponent(envFile)
                    let entries = try store.importEnvFile(at: filePath, for: project)
                    entryCount += entries.count
                }

                print("  Added: \(name) (\(entryCount) entries from \(result.envFiles.joined(separator: ", ")))")
                added += 1
            }
        }

        print("\nScan complete. Added \(added) new project(s).")
    }
}
