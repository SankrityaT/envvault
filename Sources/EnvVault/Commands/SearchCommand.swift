import ArgumentParser
import EnvVaultCore
import Foundation

struct SearchCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "search",
        abstract: "Search keys/values across all projects"
    )

    @Argument(help: "Search query")
    var query: String

    mutating func run() throws {
        let store = VaultStore()
        let allEntries = try store.getAllEntries()
        let projects = try store.listProjects()
        let projectMap = Dictionary(projects.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        let results = SearchEngine.search(query: query, in: allEntries)

        if results.isEmpty {
            print("No results for '\(query)'")
            return
        }

        print("Found \(results.count) result(s) for '\(query)':\n")

        for entry in results {
            let projectName = projectMap[entry.projectId]?.displayName ?? "Unknown"
            let maskedValue = maskValue(entry.value)
            print("  [\(projectName)] \(entry.sourceFile): \(entry.key) = \(maskedValue)")
        }
    }

    private func maskValue(_ value: String) -> String {
        if value.count <= 4 { return String(repeating: "\u{2022}", count: value.count) }
        return String(value.prefix(2)) + String(repeating: "\u{2022}", count: min(value.count - 2, 20))
    }
}
