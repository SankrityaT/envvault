import Foundation

public struct SearchResult {
    public let entry: VaultEntry
    public let matchType: MatchType

    public enum MatchType {
        case key
        case value
        case both
    }
}

public enum SearchEngine {
    public static func search(
        query: String,
        in entries: [VaultEntry],
        projectFilter: UUID? = nil,
        fileFilter: String? = nil
    ) -> [VaultEntry] {
        let lowQuery = query.lowercased()

        return entries.filter { entry in
            if let pid = projectFilter, entry.projectId != pid { return false }
            if let file = fileFilter, entry.sourceFile != file { return false }

            let keyMatch = entry.key.lowercased().contains(lowQuery)
            let valueMatch = entry.value.lowercased().contains(lowQuery)
            return keyMatch || valueMatch
        }
    }

    public static func searchDetailed(
        query: String,
        in entries: [VaultEntry],
        projectFilter: UUID? = nil,
        fileFilter: String? = nil
    ) -> [SearchResult] {
        let lowQuery = query.lowercased()

        return entries.compactMap { entry in
            if let pid = projectFilter, entry.projectId != pid { return nil }
            if let file = fileFilter, entry.sourceFile != file { return nil }

            let keyMatch = entry.key.lowercased().contains(lowQuery)
            let valueMatch = entry.value.lowercased().contains(lowQuery)

            if keyMatch && valueMatch {
                return SearchResult(entry: entry, matchType: .both)
            } else if keyMatch {
                return SearchResult(entry: entry, matchType: .key)
            } else if valueMatch {
                return SearchResult(entry: entry, matchType: .value)
            }
            return nil
        }
    }
}
