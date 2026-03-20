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
