import Foundation

public enum RestoreError: Error, LocalizedError {
    case directoryNotFound(String)
    case readOnly(String)

    public var errorDescription: String? {
        switch self {
        case .directoryNotFound(let path): return "Directory not found: \(path)"
        case .readOnly(let path): return "Directory is read-only: \(path)"
        }
    }
}

public enum RestoreManager {
    public static func restore(entries: [VaultEntry], to directory: String) throws {
        let fm = FileManager.default

        guard fm.fileExists(atPath: directory) else {
            throw RestoreError.directoryNotFound(directory)
        }

        guard fm.isWritableFile(atPath: directory) else {
            throw RestoreError.readOnly(directory)
        }

        let grouped = Dictionary(grouping: entries, by: { $0.sourceFile })

        for (fileName, fileEntries) in grouped {
            let filePath = (directory as NSString).appendingPathComponent(fileName)

            if fm.fileExists(atPath: filePath) {
                try updateExistingFile(at: filePath, with: fileEntries)
            } else {
                try createNewFile(at: filePath, with: fileEntries)
            }
        }
    }

    private static func createNewFile(at path: String, with entries: [VaultEntry]) throws {
        let pairs = entries.map { (key: $0.key, value: $0.value) }
        let content = EnvParser.serialize(pairs)
        try (content + "\n").write(toFile: path, atomically: true, encoding: .utf8)
    }

    private static func updateExistingFile(at path: String, with entries: [VaultEntry]) throws {
        let existingContent = try String(contentsOfFile: path, encoding: .utf8)
        let existingParsed = EnvParser.parse(existingContent)
        let existingKeys = Set(existingParsed.map { $0.key })

        var lines = existingContent.components(separatedBy: "\n")
        let vaultEntryMap = Dictionary(entries.map { ($0.key, $0.value) }, uniquingKeysWith: { _, last in last })

        for (i, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }

            var cleanLine = trimmed
            if cleanLine.hasPrefix("export ") {
                cleanLine = String(cleanLine.dropFirst(7))
            }

            guard let eqIdx = cleanLine.firstIndex(of: "=") else { continue }
            let key = String(cleanLine[cleanLine.startIndex..<eqIdx]).trimmingCharacters(in: .whitespaces)

            if let newValue = vaultEntryMap[key] {
                if newValue.contains(" ") || newValue.contains("\n") || newValue.contains("\"") || newValue.contains("#") {
                    lines[i] = "\(key)=\"\(newValue)\""
                } else {
                    lines[i] = "\(key)=\(newValue)"
                }
            }
        }

        let newEntries = entries.filter { !existingKeys.contains($0.key) }
        if !newEntries.isEmpty {
            let newPairs = newEntries.map { (key: $0.key, value: $0.value) }
            let newContent = EnvParser.serialize(newPairs)
            if let last = lines.last, !last.isEmpty {
                lines.append("")
            }
            lines.append(newContent)
        }

        let output = lines.joined(separator: "\n")
        try output.write(toFile: path, atomically: true, encoding: .utf8)
    }
}
