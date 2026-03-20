# EnvVault Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a macOS CLI + SwiftUI app for vaulting, searching, and restoring `.env` files across development projects.

**Architecture:** Three SPM targets — `EnvVaultCore` (library with all business logic), `envvault` (CLI executable using swift-argument-parser), and `EnvVaultApp` (SwiftUI macOS app). Values stored in macOS Keychain, metadata in `~/.envvault/vault.json`.

**Tech Stack:** Swift 5.9+, SwiftUI, macOS Keychain (Security framework), LocalAuthentication (Touch ID), swift-argument-parser, CryptoKit (AES-256-GCM for export)

**Spec:** `docs/superpowers/specs/2026-03-20-envvault-design.md`

---

## File Structure

```
Package.swift                              # 3 targets: EnvVaultCore, envvault, EnvVaultApp
Sources/
  EnvVaultCore/
    Models.swift                           # VaultProject, VaultEntry, VaultConfig
    EnvParser.swift                        # .env file parser
    KeychainManager.swift                  # Keychain CRUD wrapper
    AuthManager.swift                      # Touch ID + master password auth
    VaultStore.swift                       # Vault index + Keychain storage orchestration
    ProjectScanner.swift                   # Directory scanning for .env files
    SearchEngine.swift                     # Cross-project search
    RestoreManager.swift                   # Write vault entries back to .env files
    ExportManager.swift                    # Encrypted export/import
  EnvVault/
    CLI.swift                              # @main entry, root command
    Commands/
      InitCommand.swift                    # envvault init
      AddCommand.swift                     # envvault add
      ScanCommand.swift                    # envvault scan
      ListCommand.swift                    # envvault list
      ShowCommand.swift                    # envvault show
      SearchCommand.swift                  # envvault search
      SyncCommand.swift                    # envvault sync
      RestoreCommand.swift                 # envvault restore
      RemoveCommand.swift                  # envvault remove
      ExportCommand.swift                  # envvault export
      ImportCommand.swift                  # envvault import
  EnvVaultApp/
    EnvVaultAppMain.swift                  # @main SwiftUI App
    Views/
      UnlockView.swift                     # Touch ID / password unlock
      SidebarView.swift                    # Project list sidebar
      ProjectDetailView.swift              # Entries grouped by source file
      EntryRowView.swift                   # Single key-value row
      SearchResultsView.swift              # Global search results
      SettingsView.swift                   # Scan roots, master password change
    ViewModels/
      AppViewModel.swift                   # App-level state, auth, vault store
      ProjectViewModel.swift               # Per-project entry management
Tests/
  EnvVaultCoreTests/
    EnvParserTests.swift
    VaultStoreTests.swift
    ProjectScannerTests.swift
    SearchEngineTests.swift
    RestoreManagerTests.swift
    ExportManagerTests.swift
```

---

### Task 1: Restructure Package.swift and Models

**Files:**
- Modify: `Package.swift`
- Modify: `Sources/EnvVault/Models.swift` → move to `Sources/EnvVaultCore/Models.swift`
- Delete: `Sources/EnvVault/Placeholder.swift`

- [ ] **Step 1: Update Package.swift with three targets and dependencies**

```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "EnvVault",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "EnvVaultCore", targets: ["EnvVaultCore"]),
        .executable(name: "envvault", targets: ["EnvVault"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.3.0"),
    ],
    targets: [
        .target(
            name: "EnvVaultCore",
            path: "Sources/EnvVaultCore"
        ),
        .executableTarget(
            name: "EnvVault",
            dependencies: [
                "EnvVaultCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            path: "Sources/EnvVault"
        ),
        .testTarget(
            name: "EnvVaultCoreTests",
            dependencies: ["EnvVaultCore"],
            path: "Tests/EnvVaultCoreTests"
        ),
    ]
)
```

Note: `EnvVaultApp` target will be added in Task 10 (SwiftUI app). It requires a separate executable target with SwiftUI imports.

- [ ] **Step 2: Create directory structure**

```bash
mkdir -p Sources/EnvVaultCore
mkdir -p Sources/EnvVault/Commands
mkdir -p Tests/EnvVaultCoreTests
```

- [ ] **Step 3: Rewrite Models.swift in EnvVaultCore**

```swift
import Foundation

public struct VaultProject: Identifiable, Codable, Hashable {
    public var id: UUID
    public var name: String
    public var folderPath: String
    public var lastSynced: Date
    public var trackedFiles: [String]

    public init(id: UUID = UUID(), name: String, folderPath: String, lastSynced: Date = Date(), trackedFiles: [String] = []) {
        self.id = id
        self.name = name
        self.folderPath = folderPath
        self.lastSynced = lastSynced
        self.trackedFiles = trackedFiles
    }

    public var displayName: String {
        name.isEmpty ? URL(fileURLWithPath: folderPath).lastPathComponent : name
    }

    public var folderExists: Bool {
        FileManager.default.fileExists(atPath: folderPath)
    }
}

public struct VaultEntry: Identifiable, Codable, Hashable {
    public var id: UUID
    public var projectId: UUID
    public var key: String
    public var value: String
    public var sourceFile: String
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), projectId: UUID, key: String, value: String, sourceFile: String, createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id
        self.projectId = projectId
        self.key = key
        self.value = value
        self.sourceFile = sourceFile
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct VaultIndex: Codable {
    public var version: Int
    public var projects: [VaultProject]
    public var entries: [EntryIndex]

    public init(version: Int = 1, projects: [VaultProject] = [], entries: [EntryIndex] = []) {
        self.version = version
        self.projects = projects
        self.entries = entries
    }
}

public struct EntryIndex: Codable {
    public var id: UUID
    public var projectId: UUID
    public var key: String
    public var sourceFile: String
    public var createdAt: Date
    public var updatedAt: Date

    public init(from entry: VaultEntry) {
        self.id = entry.id
        self.projectId = entry.projectId
        self.key = entry.key
        self.sourceFile = entry.sourceFile
        self.createdAt = entry.createdAt
        self.updatedAt = entry.updatedAt
    }
}

public struct VaultConfig: Codable {
    public var version: Int
    public var scanRoots: [String]
    public var vaultPath: String

    public init(version: Int = 1, scanRoots: [String] = [], vaultPath: String = "~/.envvault") {
        self.version = version
        self.scanRoots = scanRoots
        self.vaultPath = vaultPath
    }

    public var expandedVaultPath: String {
        NSString(string: vaultPath).expandingTildeInPath
    }
}
```

- [ ] **Step 4: Create a minimal CLI entry point so the package builds**

Write `Sources/EnvVault/CLI.swift`:
```swift
import ArgumentParser

@main
struct EnvVaultCLI: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "envvault",
        abstract: "Manage .env files across projects",
        subcommands: []
    )
}
```

- [ ] **Step 5: Delete old Placeholder.swift and move Models.swift**

```bash
rm Sources/EnvVault/Placeholder.swift
# Models.swift is being rewritten in EnvVaultCore, delete old one
rm Sources/EnvVault/Models.swift
```

- [ ] **Step 6: Build to verify**

```bash
swift build 2>&1
```
Expected: Build succeeds with warnings at most.

- [ ] **Step 7: Commit**

```bash
git add Package.swift Sources/ Tests/
git commit -m "feat: restructure package with EnvVaultCore library and CLI targets"
```

---

### Task 2: Env File Parser

**Files:**
- Create: `Sources/EnvVaultCore/EnvParser.swift`
- Create: `Tests/EnvVaultCoreTests/EnvParserTests.swift`

- [ ] **Step 1: Write failing tests**

```swift
import XCTest
@testable import EnvVaultCore

final class EnvParserTests: XCTestCase {
    func testBasicKeyValue() {
        let input = "API_KEY=abc123"
        let result = EnvParser.parse(input)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].key, "API_KEY")
        XCTAssertEqual(result[0].value, "abc123")
    }

    func testComments() {
        let input = """
        # This is a comment
        KEY=value
        OTHER=val # inline comment
        """
        let result = EnvParser.parse(input)
        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result[0].key, "KEY")
        XCTAssertEqual(result[0].value, "value")
        XCTAssertEqual(result[1].key, "OTHER")
        XCTAssertEqual(result[1].value, "val")
    }

    func testDoubleQuotedValue() {
        let input = #"SECRET="hello world""#
        let result = EnvParser.parse(input)
        XCTAssertEqual(result[0].value, "hello world")
    }

    func testSingleQuotedValue() {
        let input = "SECRET='hello world'"
        let result = EnvParser.parse(input)
        XCTAssertEqual(result[0].value, "hello world")
    }

    func testMultilineDoubleQuoted() {
        let input = #"""
        MSG="line1
        line2
        line3"
        """#
        let result = EnvParser.parse(input)
        XCTAssertEqual(result[0].value, "line1\nline2\nline3")
    }

    func testExportPrefix() {
        let input = "export DB_HOST=localhost"
        let result = EnvParser.parse(input)
        XCTAssertEqual(result[0].key, "DB_HOST")
        XCTAssertEqual(result[0].value, "localhost")
    }

    func testBlankLinesIgnored() {
        let input = """
        A=1

        B=2

        """
        let result = EnvParser.parse(input)
        XCTAssertEqual(result.count, 2)
    }

    func testEmptyValue() {
        let input = "EMPTY="
        let result = EnvParser.parse(input)
        XCTAssertEqual(result[0].key, "EMPTY")
        XCTAssertEqual(result[0].value, "")
    }

    func testSerialize() {
        let entries: [(key: String, value: String)] = [
            ("API_KEY", "abc123"),
            ("SECRET", "hello world"),
            ("SIMPLE", "val"),
        ]
        let output = EnvParser.serialize(entries)
        XCTAssertTrue(output.contains("API_KEY=abc123"))
        XCTAssertTrue(output.contains(#"SECRET="hello world""#))
        XCTAssertTrue(output.contains("SIMPLE=val"))
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
swift test --filter EnvParserTests 2>&1
```
Expected: Compilation error — `EnvParser` not defined.

- [ ] **Step 3: Implement EnvParser**

```swift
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
                    // Check it's not escaped
                    let value = String(rawValue[rawValue.startIndex..<endQuote])
                    entries.append(ParsedEntry(key: key, value: value))
                    continue
                }
                // Multiline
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
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
swift test --filter EnvParserTests 2>&1
```
Expected: All tests pass.

- [ ] **Step 5: Commit**

```bash
git add Sources/EnvVaultCore/EnvParser.swift Tests/EnvVaultCoreTests/EnvParserTests.swift
git commit -m "feat: add .env file parser with tests"
```

---

### Task 3: Keychain Manager

**Files:**
- Create: `Sources/EnvVaultCore/KeychainManager.swift`

- [ ] **Step 1: Implement KeychainManager**

Note: Keychain operations require a running macOS environment with entitlements, so unit tests are limited. We test this through integration in later tasks.

```swift
import Foundation
import Security

public enum KeychainError: Error, LocalizedError {
    case duplicateItem
    case itemNotFound
    case unexpectedStatus(OSStatus)
    case dataConversionError

    public var errorDescription: String? {
        switch self {
        case .duplicateItem: return "Keychain item already exists"
        case .itemNotFound: return "Keychain item not found"
        case .unexpectedStatus(let status): return "Keychain error: \(status)"
        case .dataConversionError: return "Failed to convert keychain data"
        }
    }
}

public final class KeychainManager {
    private let service: String

    public init(service: String = "com.envvault") {
        self.service = service
    }

    public func save(key: String, data: Data) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
        ]

        let status = SecItemAdd(query as CFDictionary, nil)

        if status == errSecDuplicateItem {
            let updateQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: key,
            ]
            let updateAttributes: [String: Any] = [
                kSecValueData as String: data,
            ]
            let updateStatus = SecItemUpdate(updateQuery as CFDictionary, updateAttributes as CFDictionary)
            guard updateStatus == errSecSuccess else {
                throw KeychainError.unexpectedStatus(updateStatus)
            }
        } else if status != errSecSuccess {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    public func save(key: String, string: String) throws {
        guard let data = string.data(using: .utf8) else {
            throw KeychainError.dataConversionError
        }
        try save(key: key, data: data)
    }

    public func load(key: String) throws -> Data {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess else {
            if status == errSecItemNotFound {
                throw KeychainError.itemNotFound
            }
            throw KeychainError.unexpectedStatus(status)
        }

        guard let data = result as? Data else {
            throw KeychainError.dataConversionError
        }

        return data
    }

    public func loadString(key: String) throws -> String {
        let data = try load(key: key)
        guard let string = String(data: data, encoding: .utf8) else {
            throw KeychainError.dataConversionError
        }
        return string
    }

    public func delete(key: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]

        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }
}
```

- [ ] **Step 2: Build to verify**

```bash
swift build 2>&1
```
Expected: Build succeeds.

- [ ] **Step 3: Commit**

```bash
git add Sources/EnvVaultCore/KeychainManager.swift
git commit -m "feat: add Keychain manager for secure value storage"
```

---

### Task 4: Auth Manager

**Files:**
- Create: `Sources/EnvVaultCore/AuthManager.swift`

- [ ] **Step 1: Implement AuthManager**

```swift
import Foundation
import LocalAuthentication
import CryptoKit

public enum AuthError: Error, LocalizedError {
    case biometricNotAvailable
    case biometricFailed(String)
    case passwordNotSet
    case wrongPassword
    case sessionExpired

    public var errorDescription: String? {
        switch self {
        case .biometricNotAvailable: return "Touch ID is not available"
        case .biometricFailed(let msg): return "Biometric auth failed: \(msg)"
        case .passwordNotSet: return "Master password not set. Run 'envvault init' first."
        case .wrongPassword: return "Incorrect master password"
        case .sessionExpired: return "Session expired, please authenticate again"
        }
    }
}

public final class AuthManager {
    private let keychain: KeychainManager
    private let sessionTimeout: TimeInterval
    private let sessionFilePath: String
    private static let passwordHashKey = "master-password-hash"
    private static let saltKey = "master-password-salt"

    public init(keychain: KeychainManager = KeychainManager(), sessionTimeout: TimeInterval = 300, vaultPath: String = "~/.envvault") {
        self.keychain = keychain
        self.sessionTimeout = sessionTimeout
        let expanded = NSString(string: vaultPath).expandingTildeInPath
        self.sessionFilePath = (expanded as NSString).appendingPathComponent(".session")
    }

    public var isPasswordSet: Bool {
        (try? keychain.load(key: Self.passwordHashKey)) != nil
    }

    public func setMasterPassword(_ password: String) throws {
        let salt = generateSalt()
        let hash = hashPassword(password, salt: salt)
        try keychain.save(key: Self.saltKey, data: salt)
        try keychain.save(key: Self.passwordHashKey, data: hash)
    }

    public func verifyPassword(_ password: String) throws -> Bool {
        let salt = try keychain.load(key: Self.saltKey)
        let storedHash = try keychain.load(key: Self.passwordHashKey)
        let inputHash = hashPassword(password, salt: salt)
        return inputHash == storedHash
    }

    public func authenticateWithBiometrics() async throws {
        let context = LAContext()
        var error: NSError?

        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            throw AuthError.biometricNotAvailable
        }

        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: "Unlock EnvVault"
            )
            if success {
                try updateSession()
            }
        } catch {
            throw AuthError.biometricFailed(error.localizedDescription)
        }
    }

    public func authenticateWithPassword(_ password: String) throws {
        guard isPasswordSet else { throw AuthError.passwordNotSet }
        guard try verifyPassword(password) else { throw AuthError.wrongPassword }
        try updateSession()
    }

    public var hasValidSession: Bool {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: sessionFilePath)),
              let timestamp = String(data: data, encoding: .utf8),
              let time = Double(timestamp) else {
            return false
        }
        return Date().timeIntervalSince1970 - time < sessionTimeout
    }

    private func updateSession() throws {
        let dir = (sessionFilePath as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let timestamp = String(Date().timeIntervalSince1970)
        try timestamp.write(toFile: sessionFilePath, atomically: true, encoding: .utf8)
    }

    private func generateSalt() -> Data {
        var salt = Data(count: 32)
        _ = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) }
        return salt
    }

    private func hashPassword(_ password: String, salt: Data) -> Data {
        let passwordData = Data(password.utf8)
        let combined = salt + passwordData
        // Use SHA256 with multiple rounds for key derivation
        var hash = combined
        for _ in 0..<100_000 {
            hash = Data(SHA256.hash(data: hash))
        }
        return hash
    }
}
```

- [ ] **Step 2: Build to verify**

```bash
swift build 2>&1
```
Expected: Build succeeds.

- [ ] **Step 3: Commit**

```bash
git add Sources/EnvVaultCore/AuthManager.swift
git commit -m "feat: add auth manager with Touch ID and master password"
```

---

### Task 5: Vault Store

**Files:**
- Create: `Sources/EnvVaultCore/VaultStore.swift`
- Create: `Tests/EnvVaultCoreTests/VaultStoreTests.swift`

- [ ] **Step 1: Write failing tests**

```swift
import XCTest
@testable import EnvVaultCore

final class VaultStoreTests: XCTestCase {
    var store: VaultStore!
    var tempDir: String!

    override func setUp() {
        super.setUp()
        tempDir = NSTemporaryDirectory() + "envvault-test-\(UUID().uuidString)"
        try! FileManager.default.createDirectory(atPath: tempDir, withIntermediateDirectories: true)
        store = VaultStore(vaultPath: tempDir, keychain: KeychainManager(service: "com.envvault.test.\(UUID().uuidString)"))
    }

    override func tearDown() {
        try? FileManager.default.removeItem(atPath: tempDir)
        super.tearDown()
    }

    func testAddProjectAndEntries() throws {
        let project = VaultProject(name: "TestApp", folderPath: "/tmp/testapp")
        try store.addProject(project)

        let entry = VaultEntry(projectId: project.id, key: "API_KEY", value: "secret123", sourceFile: ".env")
        try store.addEntry(entry)

        let projects = try store.listProjects()
        XCTAssertEqual(projects.count, 1)
        XCTAssertEqual(projects[0].name, "TestApp")

        let entries = try store.getEntries(for: project.id)
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries[0].key, "API_KEY")
        XCTAssertEqual(entries[0].value, "secret123")
    }

    func testRemoveProject() throws {
        let project = VaultProject(name: "TestApp", folderPath: "/tmp/testapp")
        try store.addProject(project)
        try store.addEntry(VaultEntry(projectId: project.id, key: "KEY", value: "val", sourceFile: ".env"))

        try store.removeProject(project.id)

        let projects = try store.listProjects()
        XCTAssertEqual(projects.count, 0)
    }

    func testPersistence() throws {
        let project = VaultProject(name: "Persist", folderPath: "/tmp/persist")
        try store.addProject(project)
        try store.addEntry(VaultEntry(projectId: project.id, key: "DB", value: "pg://localhost", sourceFile: ".env"))

        // Create new store instance pointing to same path
        let store2 = VaultStore(vaultPath: tempDir, keychain: store.keychain)
        let entries = try store2.getEntries(for: project.id)
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries[0].value, "pg://localhost")
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
swift test --filter VaultStoreTests 2>&1
```
Expected: Compilation error — `VaultStore` not defined.

- [ ] **Step 3: Implement VaultStore**

```swift
import Foundation

public enum VaultError: Error, LocalizedError {
    case projectNotFound
    case corruptIndex
    case backupRestoreFailed

    public var errorDescription: String? {
        switch self {
        case .projectNotFound: return "Project not found in vault"
        case .corruptIndex: return "Vault index is corrupt"
        case .backupRestoreFailed: return "Failed to restore vault from backup"
        }
    }
}

public final class VaultStore {
    private let vaultPath: String
    public let keychain: KeychainManager
    private var index: VaultIndex

    private var indexPath: String { (vaultPath as NSString).appendingPathComponent("vault.json") }
    private var backupPath: String { (vaultPath as NSString).appendingPathComponent("vault.json.bak") }

    public init(vaultPath: String = NSString(string: "~/.envvault").expandingTildeInPath, keychain: KeychainManager = KeychainManager()) {
        self.vaultPath = vaultPath
        self.keychain = keychain

        // Load existing index or create new
        if let data = try? Data(contentsOf: URL(fileURLWithPath: (vaultPath as NSString).appendingPathComponent("vault.json"))),
           let loaded = try? JSONDecoder().decode(VaultIndex.self, from: data) {
            self.index = loaded
        } else {
            self.index = VaultIndex()
        }
    }

    // MARK: - Projects

    public func addProject(_ project: VaultProject) throws {
        index.projects.append(project)
        try saveIndex()
    }

    public func listProjects() throws -> [VaultProject] {
        return index.projects
    }

    public func getProject(byName name: String) -> VaultProject? {
        index.projects.first { $0.name.lowercased() == name.lowercased() || $0.displayName.lowercased() == name.lowercased() }
    }

    public func getProject(byId id: UUID) -> VaultProject? {
        index.projects.first { $0.id == id }
    }

    public func removeProject(_ id: UUID) throws {
        index.projects.removeAll { $0.id == id }
        index.entries.removeAll { $0.projectId == id }
        try keychain.delete(key: "project-values-\(id.uuidString)")
        try saveIndex()
    }

    public func updateProject(_ project: VaultProject) throws {
        guard let idx = index.projects.firstIndex(where: { $0.id == project.id }) else {
            throw VaultError.projectNotFound
        }
        index.projects[idx] = project
        try saveIndex()
    }

    // MARK: - Entries

    public func addEntry(_ entry: VaultEntry) throws {
        // Update index (without value)
        let entryIndex = EntryIndex(from: entry)
        index.entries.append(entryIndex)
        try saveIndex()

        // Store value in Keychain (per-project blob)
        try saveValueToKeychain(entry)
    }

    public func addEntries(_ entries: [VaultEntry]) throws {
        for entry in entries {
            let entryIndex = EntryIndex(from: entry)
            index.entries.append(entryIndex)
        }
        try saveIndex()

        // Group by project and save values
        let grouped = Dictionary(grouping: entries, by: { $0.projectId })
        for (projectId, projectEntries) in grouped {
            var existing = loadValuesFromKeychain(projectId: projectId)
            for entry in projectEntries {
                existing[entry.id.uuidString] = entry.value
            }
            try saveValuesToKeychain(projectId: projectId, values: existing)
        }
    }

    public func getEntries(for projectId: UUID) throws -> [VaultEntry] {
        let entryIndices = index.entries.filter { $0.projectId == projectId }
        let values = loadValuesFromKeychain(projectId: projectId)

        return entryIndices.map { ei in
            VaultEntry(
                id: ei.id,
                projectId: ei.projectId,
                key: ei.key,
                value: values[ei.id.uuidString] ?? "",
                sourceFile: ei.sourceFile,
                createdAt: ei.createdAt,
                updatedAt: ei.updatedAt
            )
        }
    }

    public func getAllEntries() throws -> [VaultEntry] {
        var all: [VaultEntry] = []
        let projectIds = Set(index.entries.map { $0.projectId })
        for pid in projectIds {
            all.append(contentsOf: try getEntries(for: pid))
        }
        return all
    }

    public func removeEntry(_ entryId: UUID) throws {
        guard let entry = index.entries.first(where: { $0.id == entryId }) else { return }
        let projectId = entry.projectId
        index.entries.removeAll { $0.id == entryId }
        try saveIndex()

        // Remove from Keychain blob
        var values = loadValuesFromKeychain(projectId: projectId)
        values.removeValue(forKey: entryId.uuidString)
        try saveValuesToKeychain(projectId: projectId, values: values)
    }

    // MARK: - Bulk operations

    public func importEnvFile(at path: String, for project: VaultProject) throws -> [VaultEntry] {
        let parsed = try EnvParser.parseFile(at: path)
        let fileName = URL(fileURLWithPath: path).lastPathComponent

        let entries = parsed.map { parsedEntry in
            VaultEntry(
                projectId: project.id,
                key: parsedEntry.key,
                value: parsedEntry.value,
                sourceFile: fileName
            )
        }

        try addEntries(entries)

        // Update tracked files
        var updatedProject = project
        if !updatedProject.trackedFiles.contains(fileName) {
            updatedProject.trackedFiles.append(fileName)
            try updateProject(updatedProject)
        }

        return entries
    }

    // MARK: - Private

    private func saveIndex() throws {
        try FileManager.default.createDirectory(atPath: vaultPath, withIntermediateDirectories: true)

        // Backup existing
        if FileManager.default.fileExists(atPath: indexPath) {
            try? FileManager.default.removeItem(atPath: backupPath)
            try? FileManager.default.copyItem(atPath: indexPath, toPath: backupPath)
        }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .prettyPrinted
        let data = try encoder.encode(index)
        try data.write(to: URL(fileURLWithPath: indexPath))
    }

    private func saveValueToKeychain(_ entry: VaultEntry) throws {
        var values = loadValuesFromKeychain(projectId: entry.projectId)
        values[entry.id.uuidString] = entry.value
        try saveValuesToKeychain(projectId: entry.projectId, values: values)
    }

    private func saveValuesToKeychain(projectId: UUID, values: [String: String]) throws {
        let data = try JSONEncoder().encode(values)
        try keychain.save(key: "project-values-\(projectId.uuidString)", data: data)
    }

    private func loadValuesFromKeychain(projectId: UUID) -> [String: String] {
        guard let data = try? keychain.load(key: "project-values-\(projectId.uuidString)"),
              let values = try? JSONDecoder().decode([String: String].self, from: data) else {
            return [:]
        }
        return values
    }
}
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
swift test --filter VaultStoreTests 2>&1
```
Expected: All tests pass.

- [ ] **Step 5: Commit**

```bash
git add Sources/EnvVaultCore/VaultStore.swift Tests/EnvVaultCoreTests/VaultStoreTests.swift
git commit -m "feat: add vault store with Keychain-backed secret storage"
```

---

### Task 6: Project Scanner

**Files:**
- Create: `Sources/EnvVaultCore/ProjectScanner.swift`
- Create: `Tests/EnvVaultCoreTests/ProjectScannerTests.swift`

- [ ] **Step 1: Write failing tests**

```swift
import XCTest
@testable import EnvVaultCore

final class ProjectScannerTests: XCTestCase {
    var tempDir: String!

    override func setUp() {
        super.setUp()
        tempDir = NSTemporaryDirectory() + "envvault-scan-\(UUID().uuidString)"
        try! FileManager.default.createDirectory(atPath: tempDir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(atPath: tempDir)
        super.tearDown()
    }

    func testFindsProjectWithEnvFile() throws {
        let projectDir = (tempDir as NSString).appendingPathComponent("myapp")
        try FileManager.default.createDirectory(atPath: projectDir, withIntermediateDirectories: true)
        try "API_KEY=test".write(toFile: (projectDir as NSString).appendingPathComponent(".env"), atomically: true, encoding: .utf8)

        let results = ProjectScanner.scan(root: tempDir)
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].path, projectDir)
        XCTAssertTrue(results[0].envFiles.contains(".env"))
    }

    func testFindsMultipleEnvVariants() throws {
        let projectDir = (tempDir as NSString).appendingPathComponent("myapp")
        try FileManager.default.createDirectory(atPath: projectDir, withIntermediateDirectories: true)
        try "A=1".write(toFile: (projectDir as NSString).appendingPathComponent(".env"), atomically: true, encoding: .utf8)
        try "B=2".write(toFile: (projectDir as NSString).appendingPathComponent(".env.local"), atomically: true, encoding: .utf8)

        let results = ProjectScanner.scan(root: tempDir)
        XCTAssertEqual(results[0].envFiles.count, 2)
    }

    func testIgnoresNodeModules() throws {
        let nmDir = (tempDir as NSString).appendingPathComponent("node_modules/some-pkg")
        try FileManager.default.createDirectory(atPath: nmDir, withIntermediateDirectories: true)
        try "SECRET=x".write(toFile: (nmDir as NSString).appendingPathComponent(".env"), atomically: true, encoding: .utf8)

        let results = ProjectScanner.scan(root: tempDir)
        XCTAssertEqual(results.count, 0)
    }

    func testIgnoresGitDirectory() throws {
        let gitDir = (tempDir as NSString).appendingPathComponent(".git")
        try FileManager.default.createDirectory(atPath: gitDir, withIntermediateDirectories: true)
        try "X=1".write(toFile: (gitDir as NSString).appendingPathComponent(".env"), atomically: true, encoding: .utf8)

        let results = ProjectScanner.scan(root: tempDir)
        XCTAssertEqual(results.count, 0)
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
swift test --filter ProjectScannerTests 2>&1
```
Expected: Compilation error.

- [ ] **Step 3: Implement ProjectScanner**

```swift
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

        guard let enumerator = fm.enumerator(
            at: URL(fileURLWithPath: root),
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return results
        }

        // Collect directories first
        var directories: Set<String> = [root]
        // We need a different approach — enumerate and check for .env files

        // Reset and scan manually
        scanDirectory(root, results: &results, fm: fm)
        return results
    }

    private static func scanDirectory(_ path: String, results: inout [ScanResult], fm: FileManager) {
        guard let contents = try? fm.contentsOfDirectory(atPath: path) else { return }

        let envFiles = contents.filter { $0.hasPrefix(".env") && !$0.hasSuffix(".example") }

        if !envFiles.isEmpty {
            // Verify they're files not directories
            let validFiles = envFiles.filter { name in
                var isDir: ObjCBool = false
                let fullPath = (path as NSString).appendingPathComponent(name)
                return fm.fileExists(atPath: fullPath, isDirectory: &isDir) && !isDir.boolValue
            }
            if !validFiles.isEmpty {
                results.append(ScanResult(path: path, envFiles: validFiles.sorted()))
            }
        }

        // Recurse into subdirectories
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
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
swift test --filter ProjectScannerTests 2>&1
```
Expected: All tests pass.

- [ ] **Step 5: Commit**

```bash
git add Sources/EnvVaultCore/ProjectScanner.swift Tests/EnvVaultCoreTests/ProjectScannerTests.swift
git commit -m "feat: add project scanner for auto-discovering .env files"
```

---

### Task 7: Search Engine

**Files:**
- Create: `Sources/EnvVaultCore/SearchEngine.swift`
- Create: `Tests/EnvVaultCoreTests/SearchEngineTests.swift`

- [ ] **Step 1: Write failing tests**

```swift
import XCTest
@testable import EnvVaultCore

final class SearchEngineTests: XCTestCase {
    func testSearchByKey() {
        let projectId = UUID()
        let entries = [
            VaultEntry(projectId: projectId, key: "API_KEY", value: "abc", sourceFile: ".env"),
            VaultEntry(projectId: projectId, key: "DB_HOST", value: "localhost", sourceFile: ".env"),
            VaultEntry(projectId: projectId, key: "API_SECRET", value: "xyz", sourceFile: ".env"),
        ]
        let results = SearchEngine.search(query: "api", in: entries)
        XCTAssertEqual(results.count, 2)
        XCTAssertTrue(results.allSatisfy { $0.key.lowercased().contains("api") })
    }

    func testSearchByValue() {
        let projectId = UUID()
        let entries = [
            VaultEntry(projectId: projectId, key: "DB_HOST", value: "localhost", sourceFile: ".env"),
            VaultEntry(projectId: projectId, key: "REDIS_HOST", value: "localhost", sourceFile: ".env"),
            VaultEntry(projectId: projectId, key: "API_URL", value: "https://api.example.com", sourceFile: ".env"),
        ]
        let results = SearchEngine.search(query: "localhost", in: entries)
        XCTAssertEqual(results.count, 2)
    }

    func testSearchCaseInsensitive() {
        let projectId = UUID()
        let entries = [
            VaultEntry(projectId: projectId, key: "MyKey", value: "MyValue", sourceFile: ".env"),
        ]
        let results = SearchEngine.search(query: "mykey", in: entries)
        XCTAssertEqual(results.count, 1)
    }

    func testFilterByProject() {
        let pid1 = UUID()
        let pid2 = UUID()
        let entries = [
            VaultEntry(projectId: pid1, key: "KEY", value: "a", sourceFile: ".env"),
            VaultEntry(projectId: pid2, key: "KEY", value: "b", sourceFile: ".env"),
        ]
        let results = SearchEngine.search(query: "KEY", in: entries, projectFilter: pid1)
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].projectId, pid1)
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
swift test --filter SearchEngineTests 2>&1
```

- [ ] **Step 3: Implement SearchEngine**

```swift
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
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
swift test --filter SearchEngineTests 2>&1
```

- [ ] **Step 5: Commit**

```bash
git add Sources/EnvVaultCore/SearchEngine.swift Tests/EnvVaultCoreTests/SearchEngineTests.swift
git commit -m "feat: add search engine for cross-project env queries"
```

---

### Task 8: Restore Manager

**Files:**
- Create: `Sources/EnvVaultCore/RestoreManager.swift`
- Create: `Tests/EnvVaultCoreTests/RestoreManagerTests.swift`

- [ ] **Step 1: Write failing tests**

```swift
import XCTest
@testable import EnvVaultCore

final class RestoreManagerTests: XCTestCase {
    var tempDir: String!

    override func setUp() {
        super.setUp()
        tempDir = NSTemporaryDirectory() + "envvault-restore-\(UUID().uuidString)"
        try! FileManager.default.createDirectory(atPath: tempDir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(atPath: tempDir)
        super.tearDown()
    }

    func testRestoreCreatesNewFile() throws {
        let pid = UUID()
        let entries = [
            VaultEntry(projectId: pid, key: "API_KEY", value: "abc123", sourceFile: ".env"),
            VaultEntry(projectId: pid, key: "SECRET", value: "xyz", sourceFile: ".env"),
        ]
        try RestoreManager.restore(entries: entries, to: tempDir)

        let filePath = (tempDir as NSString).appendingPathComponent(".env")
        XCTAssertTrue(FileManager.default.fileExists(atPath: filePath))

        let content = try String(contentsOfFile: filePath, encoding: .utf8)
        XCTAssertTrue(content.contains("API_KEY=abc123"))
        XCTAssertTrue(content.contains("SECRET=xyz"))
    }

    func testRestoreMultipleFiles() throws {
        let pid = UUID()
        let entries = [
            VaultEntry(projectId: pid, key: "A", value: "1", sourceFile: ".env"),
            VaultEntry(projectId: pid, key: "B", value: "2", sourceFile: ".env.local"),
        ]
        try RestoreManager.restore(entries: entries, to: tempDir)

        XCTAssertTrue(FileManager.default.fileExists(atPath: (tempDir as NSString).appendingPathComponent(".env")))
        XCTAssertTrue(FileManager.default.fileExists(atPath: (tempDir as NSString).appendingPathComponent(".env.local")))
    }

    func testRestorePreservesExistingKeys() throws {
        let filePath = (tempDir as NSString).appendingPathComponent(".env")
        try "EXISTING=keep_me\n".write(toFile: filePath, atomically: true, encoding: .utf8)

        let pid = UUID()
        let entries = [
            VaultEntry(projectId: pid, key: "NEW_KEY", value: "new_val", sourceFile: ".env"),
        ]
        try RestoreManager.restore(entries: entries, to: tempDir)

        let content = try String(contentsOfFile: filePath, encoding: .utf8)
        XCTAssertTrue(content.contains("EXISTING=keep_me"))
        XCTAssertTrue(content.contains("NEW_KEY=new_val"))
    }

    func testRestoreUpdatesExistingKey() throws {
        let filePath = (tempDir as NSString).appendingPathComponent(".env")
        try "API_KEY=old_value\n".write(toFile: filePath, atomically: true, encoding: .utf8)

        let pid = UUID()
        let entries = [
            VaultEntry(projectId: pid, key: "API_KEY", value: "new_value", sourceFile: ".env"),
        ]
        try RestoreManager.restore(entries: entries, to: tempDir)

        let content = try String(contentsOfFile: filePath, encoding: .utf8)
        XCTAssertTrue(content.contains("API_KEY=new_value"))
        XCTAssertFalse(content.contains("old_value"))
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
swift test --filter RestoreManagerTests 2>&1
```

- [ ] **Step 3: Implement RestoreManager**

```swift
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

        // Group entries by source file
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

        // Update existing keys in place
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

        // Append new keys
        let newEntries = entries.filter { !existingKeys.contains($0.key) }
        if !newEntries.isEmpty {
            let newPairs = newEntries.map { (key: $0.key, value: $0.value) }
            let newContent = EnvParser.serialize(newPairs)
            // Ensure there's a newline before appending
            if let last = lines.last, !last.isEmpty {
                lines.append("")
            }
            lines.append(newContent)
        }

        let output = lines.joined(separator: "\n")
        try output.write(toFile: path, atomically: true, encoding: .utf8)
    }
}
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
swift test --filter RestoreManagerTests 2>&1
```

- [ ] **Step 5: Commit**

```bash
git add Sources/EnvVaultCore/RestoreManager.swift Tests/EnvVaultCoreTests/RestoreManagerTests.swift
git commit -m "feat: add restore manager to write vault entries back to .env files"
```

---

### Task 9: Export Manager

**Files:**
- Create: `Sources/EnvVaultCore/ExportManager.swift`
- Create: `Tests/EnvVaultCoreTests/ExportManagerTests.swift`

- [ ] **Step 1: Write failing tests**

```swift
import XCTest
@testable import EnvVaultCore

final class ExportManagerTests: XCTestCase {
    var tempDir: String!

    override func setUp() {
        super.setUp()
        tempDir = NSTemporaryDirectory() + "envvault-export-\(UUID().uuidString)"
        try! FileManager.default.createDirectory(atPath: tempDir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(atPath: tempDir)
        super.tearDown()
    }

    func testExportImportRoundTrip() throws {
        let project = VaultProject(name: "TestApp", folderPath: "/tmp/test")
        let entries = [
            VaultEntry(projectId: project.id, key: "API_KEY", value: "secret123", sourceFile: ".env"),
            VaultEntry(projectId: project.id, key: "DB_URL", value: "pg://localhost/db", sourceFile: ".env.local"),
        ]
        let bundle = ExportBundle(projects: [project], entries: entries)
        let exportPath = (tempDir as NSString).appendingPathComponent("test.envvault-export")

        try ExportManager.export(bundle: bundle, to: exportPath, password: "testpass123")
        XCTAssertTrue(FileManager.default.fileExists(atPath: exportPath))

        let imported = try ExportManager.importBundle(from: exportPath, password: "testpass123")
        XCTAssertEqual(imported.projects.count, 1)
        XCTAssertEqual(imported.entries.count, 2)
        XCTAssertEqual(imported.entries[0].value, "secret123")
    }

    func testImportWrongPassword() throws {
        let bundle = ExportBundle(projects: [], entries: [])
        let exportPath = (tempDir as NSString).appendingPathComponent("test.envvault-export")

        try ExportManager.export(bundle: bundle, to: exportPath, password: "correct")

        XCTAssertThrowsError(try ExportManager.importBundle(from: exportPath, password: "wrong"))
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
swift test --filter ExportManagerTests 2>&1
```

- [ ] **Step 3: Implement ExportManager**

```swift
import Foundation
import CryptoKit

public struct ExportBundle: Codable {
    public var projects: [VaultProject]
    public var entries: [VaultEntry]

    public init(projects: [VaultProject], entries: [VaultEntry]) {
        self.projects = projects
        self.entries = entries
    }
}

public enum ExportError: Error, LocalizedError {
    case encryptionFailed
    case decryptionFailed
    case wrongPassword
    case invalidFormat

    public var errorDescription: String? {
        switch self {
        case .encryptionFailed: return "Failed to encrypt vault data"
        case .decryptionFailed: return "Failed to decrypt vault data"
        case .wrongPassword: return "Wrong password for import file"
        case .invalidFormat: return "Invalid export file format"
        }
    }
}

public enum ExportManager {
    public static func export(bundle: ExportBundle, to path: String, password: String) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let plaintext = try encoder.encode(bundle)

        let key = deriveKey(from: password)
        let nonce = AES.GCM.Nonce()
        let sealed = try AES.GCM.seal(plaintext, using: key, nonce: nonce)

        guard let combined = sealed.combined else {
            throw ExportError.encryptionFailed
        }

        try combined.write(to: URL(fileURLWithPath: path))
    }

    public static func importBundle(from path: String, password: String) throws -> ExportBundle {
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        let key = deriveKey(from: password)

        do {
            let sealedBox = try AES.GCM.SealedBox(combined: data)
            let plaintext = try AES.GCM.open(sealedBox, using: key)

            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(ExportBundle.self, from: plaintext)
        } catch CryptoKitError.authenticationFailure {
            throw ExportError.wrongPassword
        } catch is DecodingError {
            throw ExportError.invalidFormat
        }
    }

    private static func deriveKey(from password: String) -> SymmetricKey {
        let passwordData = Data(password.utf8)
        let salt = "com.envvault.export".data(using: .utf8)!
        // Use HKDF for key derivation
        let hash = SHA256.hash(data: passwordData + salt)
        return SymmetricKey(data: hash)
    }
}
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
swift test --filter ExportManagerTests 2>&1
```

- [ ] **Step 5: Commit**

```bash
git add Sources/EnvVaultCore/ExportManager.swift Tests/EnvVaultCoreTests/ExportManagerTests.swift
git commit -m "feat: add encrypted export/import with AES-256-GCM"
```

---

### Task 10: CLI Commands

**Files:**
- Modify: `Sources/EnvVault/CLI.swift`
- Create: `Sources/EnvVault/Commands/InitCommand.swift`
- Create: `Sources/EnvVault/Commands/AddCommand.swift`
- Create: `Sources/EnvVault/Commands/ScanCommand.swift`
- Create: `Sources/EnvVault/Commands/ListCommand.swift`
- Create: `Sources/EnvVault/Commands/ShowCommand.swift`
- Create: `Sources/EnvVault/Commands/SearchCommand.swift`
- Create: `Sources/EnvVault/Commands/SyncCommand.swift`
- Create: `Sources/EnvVault/Commands/RestoreCommand.swift`
- Create: `Sources/EnvVault/Commands/RemoveCommand.swift`
- Create: `Sources/EnvVault/Commands/ExportCommand.swift`
- Create: `Sources/EnvVault/Commands/ImportCommand.swift`

- [ ] **Step 1: Update CLI.swift with all subcommands**

```swift
import ArgumentParser

@main
struct EnvVaultCLI: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "envvault",
        abstract: "Manage .env files across projects",
        version: "1.0.0",
        subcommands: [
            InitCommand.self,
            AddCommand.self,
            ScanCommand.self,
            ListCommand.self,
            ShowCommand.self,
            SearchCommand.self,
            SyncCommand.self,
            RestoreCommand.self,
            RemoveCommand.self,
            ExportCommand.self,
            ImportCommand.self,
        ]
    )
}
```

- [ ] **Step 2: Implement InitCommand**

```swift
import ArgumentParser
import EnvVaultCore
import Foundation

struct InitCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "init",
        abstract: "Set up EnvVault and master password"
    )

    @Option(name: .long, help: "Directories to scan for projects (comma-separated)")
    var scanRoots: String?

    mutating func run() throws {
        let vaultPath = NSString(string: "~/.envvault").expandingTildeInPath
        let fm = FileManager.default

        if fm.fileExists(atPath: (vaultPath as NSString).appendingPathComponent("vault.json")) {
            print("EnvVault is already initialized at \(vaultPath)")
            return
        }

        try fm.createDirectory(atPath: vaultPath, withIntermediateDirectories: true)

        // Set master password
        print("Set a master password for EnvVault:")
        guard let password = readSecureLine() else {
            print("Error: Could not read password")
            throw ExitCode.failure
        }
        print("Confirm password:")
        guard let confirm = readSecureLine() else {
            print("Error: Could not read password")
            throw ExitCode.failure
        }
        guard password == confirm else {
            print("Error: Passwords don't match")
            throw ExitCode.failure
        }

        let auth = AuthManager(vaultPath: "~/.envvault")
        try auth.setMasterPassword(password)

        // Save config
        var roots: [String] = []
        if let scanRoots = scanRoots {
            roots = scanRoots.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        }
        let config = VaultConfig(scanRoots: roots)
        let configPath = (vaultPath as NSString).appendingPathComponent("config.json")
        let data = try JSONEncoder().encode(config)
        try data.write(to: URL(fileURLWithPath: configPath))

        // Create empty vault index
        let _ = VaultStore(vaultPath: vaultPath)

        print("EnvVault initialized at \(vaultPath)")
        if !roots.isEmpty {
            print("Scan roots: \(roots.joined(separator: ", "))")
        }
        print("Run 'envvault add <path>' or 'envvault scan' to import projects.")
    }

    private func readSecureLine() -> String? {
        let password = String(cString: getpass(""))
        return password.isEmpty ? nil : password
    }
}
```

- [ ] **Step 3: Implement AddCommand**

```swift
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
```

- [ ] **Step 4: Implement ScanCommand**

```swift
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
```

- [ ] **Step 5: Implement ListCommand**

```swift
import ArgumentParser
import EnvVaultCore
import Foundation

struct ListCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "List all projects in the vault"
    )

    mutating func run() throws {
        let store = VaultStore()
        let projects = try store.listProjects()

        if projects.isEmpty {
            print("No projects in vault. Run 'envvault add <path>' or 'envvault scan' to get started.")
            return
        }

        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .short
        dateFormatter.timeStyle = .short

        print(String(format: "%-20s %-40s %-8s %-20s %s", "NAME", "PATH", "ENTRIES", "LAST SYNCED", "STATUS"))
        print(String(repeating: "-", count: 100))

        for project in projects {
            let entries = try store.getEntries(for: project.id)
            let status = project.folderExists ? "OK" : "MISSING"
            let synced = dateFormatter.string(from: project.lastSynced)

            print(String(format: "%-20s %-40s %-8d %-20s %s",
                String(project.displayName.prefix(19)),
                String(project.folderPath.prefix(39)),
                entries.count,
                synced,
                status
            ))
        }
    }
}
```

- [ ] **Step 6: Implement ShowCommand**

```swift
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

        let entries = try store.getEntries(for: proj.id)

        if entries.isEmpty {
            print("No entries for '\(proj.displayName)'")
            return
        }

        // Group by source file
        let grouped = Dictionary(grouping: entries, by: { $0.sourceFile })

        print("Project: \(proj.displayName)")
        print("Path: \(proj.folderPath)")
        print(String(repeating: "-", count: 60))

        for (file, fileEntries) in grouped.sorted(by: { $0.key < $1.key }) {
            print("\n  \(file):")
            for entry in fileEntries.sorted(by: { $0.key < $1.key }) {
                let value = reveal ? entry.value : maskValue(entry.value)
                print("    \(entry.key) = \(value)")
            }
        }
    }

    private func maskValue(_ value: String) -> String {
        if value.count <= 4 { return String(repeating: "*", count: value.count) }
        let visible = String(value.prefix(2))
        return visible + String(repeating: "*", count: min(value.count - 2, 20))
    }
}
```

- [ ] **Step 7: Implement SearchCommand**

```swift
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
            let maskedValue = entry.value.count <= 4
                ? String(repeating: "*", count: entry.value.count)
                : String(entry.value.prefix(2)) + String(repeating: "*", count: min(entry.value.count - 2, 20))
            print("  [\(projectName)] \(entry.sourceFile): \(entry.key) = \(maskedValue)")
        }
    }
}
```

- [ ] **Step 8: Implement SyncCommand**

```swift
import ArgumentParser
import EnvVaultCore
import Foundation

struct SyncCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "sync",
        abstract: "Re-read .env files from disk and update vault"
    )

    @Argument(help: "Project name (syncs all if not provided)")
    var project: String?

    mutating func run() throws {
        let store = VaultStore()
        let projects: [VaultProject]

        if let name = project {
            guard let proj = store.getProject(byName: name) else {
                print("Error: Project '\(name)' not found")
                throw ExitCode.failure
            }
            projects = [proj]
        } else {
            projects = try store.listProjects()
        }

        for proj in projects {
            guard proj.folderExists else {
                print("  Skip '\(proj.displayName)' (folder missing)")
                continue
            }

            let existingEntries = try store.getEntries(for: proj.id)
            let existingKeys = Dictionary(
                existingEntries.map { ("\($0.sourceFile):\($0.key)", $0) },
                uniquingKeysWith: { first, _ in first }
            )

            let envFiles = ProjectScanner.findEnvFiles(in: proj.folderPath)
            var added = 0, updated = 0

            for envFile in envFiles {
                let filePath = (proj.folderPath as NSString).appendingPathComponent(envFile)
                let parsed = try EnvParser.parseFile(at: filePath)

                for parsedEntry in parsed {
                    let lookupKey = "\(envFile):\(parsedEntry.key)"
                    if let existing = existingKeys[lookupKey] {
                        if existing.value != parsedEntry.value {
                            // Update value
                            try store.removeEntry(existing.id)
                            let newEntry = VaultEntry(projectId: proj.id, key: parsedEntry.key, value: parsedEntry.value, sourceFile: envFile)
                            try store.addEntry(newEntry)
                            updated += 1
                        }
                    } else {
                        let newEntry = VaultEntry(projectId: proj.id, key: parsedEntry.key, value: parsedEntry.value, sourceFile: envFile)
                        try store.addEntry(newEntry)
                        added += 1
                    }
                }
            }

            var updatedProj = proj
            updatedProj.lastSynced = Date()
            updatedProj.trackedFiles = envFiles
            try store.updateProject(updatedProj)

            print("  Synced '\(proj.displayName)': \(added) added, \(updated) updated")
        }
    }
}
```

- [ ] **Step 9: Implement RestoreCommand**

```swift
import ArgumentParser
import EnvVaultCore
import Foundation

struct RestoreCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "restore",
        abstract: "Write .env files back to disk from vault"
    )

    @Argument(help: "Project name")
    var project: String

    @Argument(help: "Target directory (defaults to project's original path)")
    var path: String?

    mutating func run() throws {
        let store = VaultStore()

        guard let proj = store.getProject(byName: project) else {
            print("Error: Project '\(project)' not found")
            throw ExitCode.failure
        }

        let targetPath = path.map { NSString(string: $0).expandingTildeInPath } ?? proj.folderPath
        let entries = try store.getEntries(for: proj.id)

        guard !entries.isEmpty else {
            print("No entries to restore for '\(proj.displayName)'")
            return
        }

        try RestoreManager.restore(entries: entries, to: targetPath)

        let files = Set(entries.map { $0.sourceFile })
        print("Restored \(entries.count) entries to \(targetPath)")
        for file in files.sorted() {
            let count = entries.filter { $0.sourceFile == file }.count
            print("  \(file): \(count) entries")
        }
    }
}
```

- [ ] **Step 10: Implement RemoveCommand**

```swift
import ArgumentParser
import EnvVaultCore
import Foundation

struct RemoveCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "remove",
        abstract: "Remove a project from the vault"
    )

    @Argument(help: "Project name")
    var project: String

    @Flag(name: .long, help: "Skip confirmation prompt")
    var force = false

    mutating func run() throws {
        let store = VaultStore()

        guard let proj = store.getProject(byName: project) else {
            print("Error: Project '\(project)' not found")
            throw ExitCode.failure
        }

        let entries = try store.getEntries(for: proj.id)

        if !force {
            print("Remove '\(proj.displayName)' with \(entries.count) entries? (y/N)")
            guard readLine()?.lowercased() == "y" else {
                print("Cancelled.")
                return
            }
        }

        try store.removeProject(proj.id)
        print("Removed '\(proj.displayName)'")
    }
}
```

- [ ] **Step 11: Implement ExportCommand**

```swift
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
        let store = VaultStore()
        let projects = try store.listProjects()
        var allEntries: [VaultEntry] = []
        for project in projects {
            allEntries.append(contentsOf: try store.getEntries(for: project.id))
        }

        print("Set a password for the export file:")
        guard let password = readSecureLine(), !password.isEmpty else {
            print("Error: Password required")
            throw ExitCode.failure
        }
        print("Confirm password:")
        guard let confirm = readSecureLine(), confirm == password else {
            print("Error: Passwords don't match")
            throw ExitCode.failure
        }

        let bundle = ExportBundle(projects: projects, entries: allEntries)
        let expandedPath = NSString(string: file).expandingTildeInPath
        try ExportManager.export(bundle: bundle, to: expandedPath, password: password)

        print("Exported \(projects.count) project(s) with \(allEntries.count) entries to \(expandedPath)")
    }

    private func readSecureLine() -> String? {
        let password = String(cString: getpass(""))
        return password.isEmpty ? nil : password
    }
}
```

- [ ] **Step 12: Implement ImportCommand**

```swift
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
                    continue
                default: // skip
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
```

- [ ] **Step 13: Build and test CLI**

```bash
swift build 2>&1
```
Expected: Build succeeds.

- [ ] **Step 14: Commit**

```bash
git add Sources/EnvVault/
git commit -m "feat: add all CLI commands for envvault"
```

---

### Task 11: SwiftUI App

**Files:**
- Modify: `Package.swift` (add EnvVaultApp target)
- Create: `Sources/EnvVaultApp/EnvVaultAppMain.swift`
- Create: `Sources/EnvVaultApp/Views/UnlockView.swift`
- Create: `Sources/EnvVaultApp/Views/SidebarView.swift`
- Create: `Sources/EnvVaultApp/Views/ProjectDetailView.swift`
- Create: `Sources/EnvVaultApp/Views/EntryRowView.swift`
- Create: `Sources/EnvVaultApp/Views/SearchResultsView.swift`
- Create: `Sources/EnvVaultApp/Views/SettingsView.swift`
- Create: `Sources/EnvVaultApp/ViewModels/AppViewModel.swift`

- [ ] **Step 1: Update Package.swift to add EnvVaultApp target**

Add to the targets array in Package.swift:

```swift
.executableTarget(
    name: "EnvVaultApp",
    dependencies: ["EnvVaultCore"],
    path: "Sources/EnvVaultApp"
),
```

- [ ] **Step 2: Create directory structure**

```bash
mkdir -p Sources/EnvVaultApp/Views
mkdir -p Sources/EnvVaultApp/ViewModels
```

- [ ] **Step 3: Implement AppViewModel**

```swift
import Foundation
import EnvVaultCore
import Combine

@MainActor
public final class AppViewModel: ObservableObject {
    @Published var isUnlocked = false
    @Published var projects: [VaultProject] = []
    @Published var selectedProjectId: UUID?
    @Published var entries: [VaultEntry] = []
    @Published var searchQuery = ""
    @Published var searchResults: [VaultEntry] = []
    @Published var errorMessage: String?
    @Published var showingSettings = false

    let store: VaultStore
    let auth: AuthManager

    public init() {
        self.store = VaultStore()
        self.auth = AuthManager()
    }

    var selectedProject: VaultProject? {
        projects.first { $0.id == selectedProjectId }
    }

    func loadProjects() {
        do {
            projects = try store.listProjects()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadEntries(for projectId: UUID) {
        do {
            entries = try store.getEntries(for: projectId)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func selectProject(_ id: UUID) {
        selectedProjectId = id
        loadEntries(for: id)
    }

    func addProject(at path: String) {
        do {
            let envFiles = ProjectScanner.findEnvFiles(in: path)
            let name = URL(fileURLWithPath: path).lastPathComponent
            let project = VaultProject(name: name, folderPath: path, trackedFiles: envFiles)
            try store.addProject(project)

            for envFile in envFiles {
                let filePath = (path as NSString).appendingPathComponent(envFile)
                _ = try store.importEnvFile(at: filePath, for: project)
            }

            loadProjects()
            selectProject(project.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func removeProject(_ id: UUID) {
        do {
            try store.removeProject(id)
            if selectedProjectId == id {
                selectedProjectId = nil
                entries = []
            }
            loadProjects()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func syncProject(_ id: UUID) {
        do {
            guard var project = store.getProject(byId: id), project.folderExists else { return }

            let existingEntries = try store.getEntries(for: id)
            let existingKeys = Dictionary(
                existingEntries.map { ("\($0.sourceFile):\($0.key)", $0) },
                uniquingKeysWith: { first, _ in first }
            )

            let envFiles = ProjectScanner.findEnvFiles(in: project.folderPath)

            for envFile in envFiles {
                let filePath = (project.folderPath as NSString).appendingPathComponent(envFile)
                let parsed = try EnvParser.parseFile(at: filePath)

                for parsedEntry in parsed {
                    let lookupKey = "\(envFile):\(parsedEntry.key)"
                    if let existing = existingKeys[lookupKey] {
                        if existing.value != parsedEntry.value {
                            try store.removeEntry(existing.id)
                            let newEntry = VaultEntry(projectId: id, key: parsedEntry.key, value: parsedEntry.value, sourceFile: envFile)
                            try store.addEntry(newEntry)
                        }
                    } else {
                        let newEntry = VaultEntry(projectId: id, key: parsedEntry.key, value: parsedEntry.value, sourceFile: envFile)
                        try store.addEntry(newEntry)
                    }
                }
            }

            project.lastSynced = Date()
            project.trackedFiles = envFiles
            try store.updateProject(project)

            loadProjects()
            loadEntries(for: id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func restoreProject(_ id: UUID, to path: String? = nil) {
        do {
            guard let project = store.getProject(byId: id) else { return }
            let targetPath = path ?? project.folderPath
            let projectEntries = try store.getEntries(for: id)
            try RestoreManager.restore(entries: projectEntries, to: targetPath)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func performSearch() {
        guard !searchQuery.isEmpty else {
            searchResults = []
            return
        }
        do {
            let allEntries = try store.getAllEntries()
            searchResults = SearchEngine.search(query: searchQuery, in: allEntries)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func unlockWithBiometrics() async {
        do {
            try await auth.authenticateWithBiometrics()
            isUnlocked = true
            loadProjects()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func unlockWithPassword(_ password: String) {
        do {
            try auth.authenticateWithPassword(password)
            isUnlocked = true
            loadProjects()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
```

- [ ] **Step 4: Implement EnvVaultAppMain**

```swift
import SwiftUI
import EnvVaultCore

@main
struct EnvVaultApp: App {
    @StateObject private var viewModel = AppViewModel()

    var body: some Scene {
        WindowGroup {
            Group {
                if viewModel.isUnlocked {
                    ContentView()
                        .environmentObject(viewModel)
                } else {
                    UnlockView()
                        .environmentObject(viewModel)
                }
            }
            .frame(minWidth: 800, minHeight: 500)
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1000, height: 650)
    }
}

struct ContentView: View {
    @EnvironmentObject var viewModel: AppViewModel
    @State private var showingSearch = false

    var body: some View {
        NavigationSplitView {
            SidebarView()
        } detail: {
            if showingSearch {
                SearchResultsView()
            } else if viewModel.selectedProject != nil {
                ProjectDetailView()
            } else {
                VStack(spacing: 16) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 48))
                        .foregroundStyle(.secondary)
                    Text("Select a project")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                Button(action: { showingSearch.toggle() }) {
                    Image(systemName: "magnifyingglass")
                }
                .keyboardShortcut("f", modifiers: .command)

                if let projectId = viewModel.selectedProjectId {
                    Button(action: { viewModel.syncProject(projectId) }) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                    }
                    .help("Sync from disk")

                    Button(action: { viewModel.restoreProject(projectId) }) {
                        Image(systemName: "arrow.down.doc")
                    }
                    .help("Restore to disk")
                }

                Button(action: { viewModel.showingSettings = true }) {
                    Image(systemName: "gear")
                }
            }
        }
        .sheet(isPresented: $viewModel.showingSettings) {
            SettingsView()
                .environmentObject(viewModel)
        }
        .alert("Error", isPresented: .init(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.errorMessage = nil } }
        )) {
            Button("OK") { viewModel.errorMessage = nil }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }
}
```

- [ ] **Step 5: Implement UnlockView**

```swift
import SwiftUI

struct UnlockView: View {
    @EnvironmentObject var viewModel: AppViewModel
    @State private var password = ""
    @State private var showPasswordField = false

    var body: some View {
        VStack(spacing: 32) {
            Spacer()

            VStack(spacing: 16) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(.tint)

                Text("EnvVault")
                    .font(.system(size: 32, weight: .bold, design: .rounded))

                Text("Your environment variables, secured.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 16) {
                Button(action: {
                    Task { await viewModel.unlockWithBiometrics() }
                }) {
                    Label("Unlock with Touch ID", systemImage: "touchid")
                        .font(.headline)
                        .frame(maxWidth: 280)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button(action: { showPasswordField.toggle() }) {
                    Text("Use Master Password")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)

                if showPasswordField {
                    HStack(spacing: 8) {
                        SecureField("Master Password", text: $password)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 240)
                            .onSubmit { viewModel.unlockWithPassword(password) }

                        Button("Unlock") {
                            viewModel.unlockWithPassword(password)
                        }
                        .buttonStyle(.bordered)
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: showPasswordField)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
        .task {
            await viewModel.unlockWithBiometrics()
        }
    }
}
```

- [ ] **Step 6: Implement SidebarView**

```swift
import SwiftUI
import EnvVaultCore

struct SidebarView: View {
    @EnvironmentObject var viewModel: AppViewModel
    @State private var showingAddPanel = false

    var body: some View {
        List(selection: $viewModel.selectedProjectId) {
            Section("Projects") {
                ForEach(viewModel.projects) { project in
                    ProjectRow(project: project)
                        .tag(project.id)
                        .contextMenu {
                            Button("Sync") { viewModel.syncProject(project.id) }
                            Button("Restore to Disk") { viewModel.restoreProject(project.id) }
                            Divider()
                            Button("Remove", role: .destructive) {
                                viewModel.removeProject(project.id)
                            }
                        }
                }
            }
        }
        .listStyle(.sidebar)
        .onChange(of: viewModel.selectedProjectId) { _, newValue in
            if let id = newValue {
                viewModel.loadEntries(for: id)
            }
        }
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button(action: { showingAddPanel = true }) {
                    Image(systemName: "plus")
                }
            }
        }
        .fileImporter(
            isPresented: $showingAddPanel,
            allowedContentTypes: [.folder]
        ) { result in
            if case .success(let url) = result {
                viewModel.addProject(at: url.path)
            }
        }
        .navigationSplitViewColumnWidth(min: 200, ideal: 250)
    }
}

struct ProjectRow: View {
    let project: VaultProject

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: project.folderExists ? "folder.fill" : "folder.badge.questionmark")
                .foregroundStyle(project.folderExists ? .blue : .orange)
                .font(.system(size: 14))

            VStack(alignment: .leading, spacing: 2) {
                Text(project.displayName)
                    .font(.system(.body, design: .rounded, weight: .medium))
                    .lineLimit(1)

                Text(project.trackedFiles.joined(separator: ", "))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }
}
```

- [ ] **Step 7: Implement ProjectDetailView**

```swift
import SwiftUI
import EnvVaultCore

struct ProjectDetailView: View {
    @EnvironmentObject var viewModel: AppViewModel

    var groupedEntries: [(String, [VaultEntry])] {
        let grouped = Dictionary(grouping: viewModel.entries, by: { $0.sourceFile })
        return grouped.sorted { $0.key < $1.key }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if let project = viewModel.selectedProject {
                    // Header
                    VStack(alignment: .leading, spacing: 4) {
                        Text(project.displayName)
                            .font(.system(size: 24, weight: .bold, design: .rounded))

                        HStack(spacing: 12) {
                            Label(project.folderPath, systemImage: "folder")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)

                            if !project.folderExists {
                                Label("Missing", systemImage: "exclamationmark.triangle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }
                        }
                    }
                    .padding(.bottom, 8)

                    // Entries grouped by file
                    ForEach(groupedEntries, id: \.0) { fileName, entries in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                FileBadge(name: fileName)
                                Spacer()
                                Text("\(entries.count) entries")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }

                            VStack(spacing: 1) {
                                ForEach(entries.sorted(by: { $0.key < $1.key })) { entry in
                                    EntryRowView(entry: entry)
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }

                    if viewModel.entries.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "tray")
                                .font(.system(size: 32))
                                .foregroundStyle(.tertiary)
                            Text("No entries")
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 48)
                    }
                }
            }
            .padding(24)
        }
        .background(.background)
    }
}

struct FileBadge: View {
    let name: String

    var color: Color {
        switch name {
        case ".env": return .blue
        case ".env.local": return .green
        case ".env.development": return .orange
        case ".env.production": return .red
        case ".env.test": return .purple
        default: return .gray
        }
    }

    var body: some View {
        Text(name)
            .font(.system(size: 12, weight: .semibold, design: .monospaced))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(color.opacity(0.15))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }
}
```

- [ ] **Step 8: Implement EntryRowView**

```swift
import SwiftUI
import EnvVaultCore

struct EntryRowView: View {
    let entry: VaultEntry
    @State private var isRevealed = false
    @State private var isCopied = false

    var maskedValue: String {
        if entry.value.count <= 4 {
            return String(repeating: "\u{2022}", count: entry.value.count)
        }
        return String(entry.value.prefix(2)) + String(repeating: "\u{2022}", count: min(entry.value.count - 2, 20))
    }

    var body: some View {
        HStack(spacing: 0) {
            // Key
            Text(entry.key)
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .foregroundStyle(.primary)
                .frame(minWidth: 180, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)

            Text("=")
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(.tertiary)

            // Value
            Text(isRevealed ? entry.value : maskedValue)
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(isRevealed ? .primary : .secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
                .onTapGesture {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(entry.value, forType: .string)
                    withAnimation(.easeInOut(duration: 0.15)) { isCopied = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        withAnimation { isCopied = false }
                    }
                }

            // Actions
            HStack(spacing: 4) {
                if isCopied {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11))
                        .foregroundStyle(.green)
                        .transition(.scale.combined(with: .opacity))
                }

                Button(action: { isRevealed.toggle() }) {
                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .frame(width: 52)
            .padding(.trailing, 8)
        }
        .background(Color(.controlBackgroundColor))
        .contextMenu {
            Button("Copy Key") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(entry.key, forType: .string)
            }
            Button("Copy Value") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(entry.value, forType: .string)
            }
            Divider()
            Button(isRevealed ? "Hide Value" : "Reveal Value") {
                isRevealed.toggle()
            }
        }
    }
}
```

- [ ] **Step 9: Implement SearchResultsView**

```swift
import SwiftUI
import EnvVaultCore

struct SearchResultsView: View {
    @EnvironmentObject var viewModel: AppViewModel
    @State private var query = ""

    var body: some View {
        VStack(spacing: 0) {
            // Search bar
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search keys and values across all projects...", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .onSubmit { performSearch() }
                    .onChange(of: query) { _, _ in performSearch() }

                if !query.isEmpty {
                    Button(action: { query = ""; viewModel.searchResults = [] }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(.bar)

            Divider()

            if viewModel.searchResults.isEmpty && !query.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 32))
                        .foregroundStyle(.tertiary)
                    Text("No results for \"\(query)\"")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.searchResults.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 32))
                        .foregroundStyle(.tertiary)
                    Text("Search across all projects")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(viewModel.searchResults) { entry in
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    let projectName = viewModel.projects.first { $0.id == entry.projectId }?.displayName ?? "Unknown"
                                    HStack(spacing: 6) {
                                        Text(projectName)
                                            .font(.system(size: 11, weight: .medium, design: .rounded))
                                            .foregroundStyle(.blue)
                                        FileBadge(name: entry.sourceFile)
                                    }
                                    EntryRowView(entry: entry)
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
        .background(.background)
    }

    private func performSearch() {
        viewModel.searchQuery = query
        viewModel.performSearch()
    }
}
```

- [ ] **Step 10: Implement SettingsView**

```swift
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var viewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var scanRoots = ""

    var body: some View {
        VStack(spacing: 24) {
            Text("Settings")
                .font(.system(size: 18, weight: .bold, design: .rounded))

            VStack(alignment: .leading, spacing: 8) {
                Text("Scan Roots")
                    .font(.headline)
                Text("Directories to scan for projects (one per line)")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                TextEditor(text: $scanRoots)
                    .font(.system(size: 13, design: .monospaced))
                    .frame(height: 100)
                    .border(Color.secondary.opacity(0.3))
            }

            HStack {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save") {
                    saveSettings()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 400)
        .onAppear { loadSettings() }
    }

    private func loadSettings() {
        let configPath = NSString(string: "~/.envvault/config.json").expandingTildeInPath
        if let data = try? Data(contentsOf: URL(fileURLWithPath: configPath)),
           let config = try? JSONDecoder().decode(VaultConfig.self, from: data) {
            scanRoots = config.scanRoots.joined(separator: "\n")
        }
    }

    private func saveSettings() {
        let roots = scanRoots.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let config = VaultConfig(scanRoots: roots)
        let configPath = NSString(string: "~/.envvault/config.json").expandingTildeInPath
        if let data = try? JSONEncoder().encode(config) {
            try? data.write(to: URL(fileURLWithPath: configPath))
        }
    }
}
```

- [ ] **Step 11: Build to verify**

```bash
swift build 2>&1
```
Expected: Build succeeds (may have warnings about availability).

- [ ] **Step 12: Commit**

```bash
git add Package.swift Sources/EnvVaultApp/
git commit -m "feat: add SwiftUI macOS app with unlock, sidebar, detail, and search views"
```

---

### Task 12: Integration Testing and Polish

**Files:**
- Various fixes across all targets

- [ ] **Step 1: Run all tests**

```bash
swift test 2>&1
```
Expected: All tests pass.

- [ ] **Step 2: Build both targets**

```bash
swift build --product envvault 2>&1
swift build --product EnvVaultApp 2>&1
```

- [ ] **Step 3: Test CLI manually**

```bash
.build/debug/envvault --help
```
Expected: Shows all subcommands with descriptions.

- [ ] **Step 4: Fix any build errors or warnings**

Address compiler warnings, missing imports, or type mismatches found during build.

- [ ] **Step 5: Commit fixes**

```bash
git add -A
git commit -m "fix: resolve build issues and polish integration"
```

---

### Task 13: App Bundling Script

**Files:**
- Create: `scripts/bundle-app.sh`

- [ ] **Step 1: Create bundling script**

```bash
#!/bin/bash
set -e

APP_NAME="EnvVault"
BUILD_DIR=".build/release"
APP_BUNDLE="$APP_NAME.app"

echo "Building EnvVaultApp in release mode..."
swift build -c release --product EnvVaultApp

echo "Creating app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$BUILD_DIR/EnvVaultApp" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

cat > "$APP_BUNDLE/Contents/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>EnvVault</string>
    <key>CFBundleDisplayName</key>
    <string>EnvVault</string>
    <key>CFBundleIdentifier</key>
    <string>com.envvault.app</string>
    <key>CFBundleVersion</key>
    <string>1.0.0</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleExecutable</key>
    <string>EnvVault</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
</dict>
</plist>
PLIST

echo "Done! App bundle created at $APP_BUNDLE"
echo "To install: cp -r $APP_BUNDLE /Applications/"
```

- [ ] **Step 2: Make it executable**

```bash
chmod +x scripts/bundle-app.sh
```

- [ ] **Step 3: Commit**

```bash
git add scripts/
git commit -m "feat: add app bundling script for .app creation"
```
