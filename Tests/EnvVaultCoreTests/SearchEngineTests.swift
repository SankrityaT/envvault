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
