import XCTest
@testable import EnvVaultCore

final class VaultStoreTests: XCTestCase {
    var store: VaultStore!
    var tempDir: String!
    var keychainService: String!

    override func setUp() {
        super.setUp()
        tempDir = NSTemporaryDirectory() + "envvault-test-\(UUID().uuidString)"
        try! FileManager.default.createDirectory(atPath: tempDir, withIntermediateDirectories: true)
        keychainService = "com.envvault.test.\(UUID().uuidString)"
        store = VaultStore(vaultPath: tempDir, keychain: KeychainManager(service: keychainService))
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

        let store2 = VaultStore(vaultPath: tempDir, keychain: KeychainManager(service: keychainService))
        let entries = try store2.getEntries(for: project.id)
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries[0].value, "pg://localhost")
    }
}
