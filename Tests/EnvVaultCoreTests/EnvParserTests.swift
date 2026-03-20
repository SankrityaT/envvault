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

    func testBackslashContinuation() {
        let input = "LONG=hello\\\nworld"
        let result = EnvParser.parse(input)
        XCTAssertEqual(result[0].key, "LONG")
        XCTAssertEqual(result[0].value, "helloworld")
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
