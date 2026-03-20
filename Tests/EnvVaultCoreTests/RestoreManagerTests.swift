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
