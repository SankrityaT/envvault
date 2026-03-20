import Foundation

public struct ScanResult {
    public let path: String
    public let envFiles: [String]

    public init(path: String, envFiles: [String]) {
        self.path = path
        self.envFiles = envFiles
    }
}

public enum ProjectScanner {
    private static let ignoredDirs: Set<String> = [
        "node_modules", ".git", ".build", "vendor", "venv",
        ".venv", "DerivedData", "__pycache__", ".svn", "Pods"
    ]

    public static func scan(root: String) -> [ScanResult] {
        var results: [ScanResult] = []
        let fm = FileManager.default
        scanDirectory(root, results: &results, fm: fm)
        return results
    }

    private static func scanDirectory(_ path: String, results: inout [ScanResult], fm: FileManager) {
        guard let contents = try? fm.contentsOfDirectory(atPath: path) else { return }

        let envFiles = contents.filter { $0.hasPrefix(".env") && !$0.hasSuffix(".example") }

        if !envFiles.isEmpty {
            let validFiles = envFiles.filter { name in
                var isDir: ObjCBool = false
                let fullPath = (path as NSString).appendingPathComponent(name)
                return fm.fileExists(atPath: fullPath, isDirectory: &isDir) && !isDir.boolValue
            }
            if !validFiles.isEmpty {
                results.append(ScanResult(path: path, envFiles: validFiles.sorted()))
            }
        }

        for item in contents {
            if ignoredDirs.contains(item) { continue }
            if item.hasPrefix(".") { continue }

            let fullPath = (path as NSString).appendingPathComponent(item)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: fullPath, isDirectory: &isDir) && isDir.boolValue {
                scanDirectory(fullPath, results: &results, fm: fm)
            }
        }
    }

    public static func findEnvFiles(in projectPath: String) -> [String] {
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(atPath: projectPath) else { return [] }
        return contents.filter { name in
            guard name.hasPrefix(".env") && !name.hasSuffix(".example") else { return false }
            var isDir: ObjCBool = false
            let fullPath = (projectPath as NSString).appendingPathComponent(name)
            return fm.fileExists(atPath: fullPath, isDirectory: &isDir) && !isDir.boolValue
        }.sorted()
    }
}
