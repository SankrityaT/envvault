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
