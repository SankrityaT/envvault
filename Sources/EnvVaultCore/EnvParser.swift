import Foundation

public struct ParsedEntry {
    public let key: String
    public let value: String

    public init(key: String, value: String) {
        self.key = key
        self.value = value
    }
}

public enum EnvParser {
    public static func parse(_ content: String) -> [ParsedEntry] {
        var entries: [ParsedEntry] = []
        let lines = content.components(separatedBy: "\n")
        var i = 0

        while i < lines.count {
            let line = lines[i].trimmingCharacters(in: .whitespaces)
            i += 1

            if line.isEmpty || line.hasPrefix("#") { continue }

            var cleanLine = line
            if cleanLine.hasPrefix("export ") {
                cleanLine = String(cleanLine.dropFirst(7))
            }

            guard let equalsIndex = cleanLine.firstIndex(of: "=") else { continue }
            let key = String(cleanLine[cleanLine.startIndex..<equalsIndex]).trimmingCharacters(in: .whitespaces)
            var rawValue = String(cleanLine[cleanLine.index(after: equalsIndex)...])

            // Double-quoted value (may be multiline)
            if rawValue.hasPrefix("\"") {
                rawValue = String(rawValue.dropFirst())
                if let endQuote = rawValue.firstIndex(of: "\"") {
                    let value = String(rawValue[rawValue.startIndex..<endQuote])
                    entries.append(ParsedEntry(key: key, value: value))
                    continue
                }
                // Multiline double-quoted
                var multiline = rawValue
                while i < lines.count {
                    let nextLine = lines[i]
                    i += 1
                    if let endQuote = nextLine.firstIndex(of: "\"") {
                        multiline += "\n" + String(nextLine[nextLine.startIndex..<endQuote])
                        break
                    } else {
                        multiline += "\n" + nextLine
                    }
                }
                entries.append(ParsedEntry(key: key, value: multiline))
                continue
            }

            // Single-quoted value
            if rawValue.hasPrefix("'") {
                rawValue = String(rawValue.dropFirst())
                if let endQuote = rawValue.firstIndex(of: "'") {
                    let value = String(rawValue[rawValue.startIndex..<endQuote])
                    entries.append(ParsedEntry(key: key, value: value))
                    continue
                }
            }

            // Backslash continuation
            var accumulated = rawValue
            while accumulated.hasSuffix("\\") && i < lines.count {
                accumulated = String(accumulated.dropLast()) + lines[i].trimmingCharacters(in: .whitespaces)
                i += 1
            }
            rawValue = accumulated

            // Unquoted: strip inline comments
            let value: String
            if let commentIndex = rawValue.range(of: " #") {
                value = String(rawValue[rawValue.startIndex..<commentIndex.lowerBound])
                    .trimmingCharacters(in: .whitespaces)
            } else {
                value = rawValue.trimmingCharacters(in: .whitespaces)
            }

            entries.append(ParsedEntry(key: key, value: value))
        }

        return entries
    }

    public static func serialize(_ entries: [(key: String, value: String)]) -> String {
        entries.map { key, value in
            if value.contains(" ") || value.contains("\n") || value.contains("\"") || value.contains("#") {
                return "\(key)=\"\(value)\""
            }
            return "\(key)=\(value)"
        }.joined(separator: "\n")
    }

    public static func parseFile(at path: String) throws -> [ParsedEntry] {
        let content = try String(contentsOfFile: path, encoding: .utf8)
        return parse(content)
    }
}
