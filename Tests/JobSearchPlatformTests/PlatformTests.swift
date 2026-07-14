import Foundation
import XCTest

@testable import JobSearchPlatform

final class PlatformTests: XCTestCase {
    func testFilenameSanitizerRejectsTraversalAndReservedCharacters() {
        XCTAssertEqual(FilenameSanitizer.sanitize(" ../CV: 2026?.pdf "), "-CV- 2026-.pdf")
        XCTAssertEqual(FilenameSanitizer.sanitize("..", fallback: "safe"), "safe")
        XCTAssertLessThanOrEqual(FilenameSanitizer.sanitize(String(repeating: "é", count: 100)).utf8.count, 120)
    }

    func testPublicURLSanitizerOnlyAcceptsSafeHTTPSURLs() {
        XCTAssertEqual(
            PublicURLSanitizer.sanitize(" https://Example.com:443/jobs/42#apply ")?.absoluteString,
            "https://example.com/jobs/42"
        )
        XCTAssertNil(PublicURLSanitizer.sanitize("http://example.com"))
        XCTAssertNil(PublicURLSanitizer.sanitize("https://user:secret@example.com"))
        XCTAssertNil(PublicURLSanitizer.sanitize("https://127.0.0.1/jobs"))
        XCTAssertNil(PublicURLSanitizer.sanitize("https://2130706433/jobs"))
        XCTAssertNil(PublicURLSanitizer.sanitize("https://[::ffff:127.0.0.1]/jobs"))
        XCTAssertNil(PublicURLSanitizer.sanitize("https://169.254.169.254/latest/meta-data"))
        XCTAssertNil(PublicURLSanitizer.sanitize("https://192.168.1.5/jobs"))
        XCTAssertEqual(PublicURLSanitizer.sanitize("https://fc.example/jobs")?.host, "fc.example")
    }

    func testHTMLSanitizerRemovesActiveAndRemoteImageContent() throws {
        let dirty =
            #"<script>alert(1)</script><h1 id='x'>Role</h1><img src='https://tracker.test/x'><a href='javascript:alert(2)'>Apply</a>"#
        let clean = try HTMLSanitizer().sanitize(dirty)
        XCTAssertFalse(clean.contains("script"))
        XCTAssertFalse(clean.contains("tracker.test"))
        XCTAssertFalse(clean.contains("javascript:"))
        XCTAssertFalse(clean.contains("id=\"x\""))
        XCTAssertTrue(clean.contains("Role"))
        XCTAssertTrue(clean.contains("noopener"))
    }

    func testRedactorRemovesExplicitAndTokenShapedSecrets() {
        let token = "sk-" + "synthetic_test_value"
        let bearerSecret = "synthetic-bearer-value"
        let message = "Authorization: " + "Bearer " + bearerSecret + "; key=\(token) and custom-value"
        let redacted = SecretRedactor.redact(message, sensitiveValues: ["custom-value"])
        XCTAssertFalse(redacted.contains(bearerSecret))
        XCTAssertFalse(redacted.contains(token))
        XCTAssertFalse(redacted.contains("custom-value"))
        XCTAssertTrue(redacted.contains("<redacted>"))
    }

    func testAtomicRepositoryHashesDeduplicatesAndDoesNotModifySource() async throws {
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let source = temporary.appendingPathComponent("source.txt")
        let managed = temporary.appendingPathComponent("managed", isDirectory: true)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporary) }
        let original = Data("hello".utf8)
        try original.write(to: source)

        let repository = try AtomicFileRepository(rootURL: managed)
        let first = try await repository.importFile(from: source, preferredName: "My/CV.txt")
        let second = try await repository.importFile(from: source, preferredName: "My/CV.txt")
        let renamed = try await repository.importFile(from: source, preferredName: "Renamed.txt")
        XCTAssertEqual(first, second)
        XCTAssertEqual(first.relativePath, renamed.relativePath)
        XCTAssertNotEqual(first.displayName, renamed.displayName)
        XCTAssertEqual(first.sha256, "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824")
        XCTAssertEqual(try Data(contentsOf: source), original)
        let destination = try await repository.fileURL(for: first)
        XCTAssertEqual(try Data(contentsOf: destination), original)
    }

    func testRepositoryRejectsSymbolicLinksAndOversizedFiles() async throws {
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporary) }
        let source = temporary.appendingPathComponent("large")
        try Data(repeating: 1, count: 5).write(to: source)
        let link = temporary.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: source)
        let repository = try AtomicFileRepository(rootURL: temporary.appendingPathComponent("store"), maximumBytes: 4)

        do {
            _ = try await repository.importFile(from: source)
            XCTFail("Expected file-size validation")
        } catch {
            XCTAssertEqual(error as? ManagedFileError, .fileTooLarge(limit: 4))
        }
        do {
            _ = try await repository.importFile(from: link)
            XCTFail("Expected symlink rejection")
        } catch {
            XCTAssertEqual(error as? ManagedFileError, .symbolicLinkRejected)
        }
    }

    func testKeychainRejectsEmptyAccountBeforeAccessingKeychain() async {
        let store = KeychainCredentialStore(service: "tests.\(UUID().uuidString)")
        do {
            try await store.save(Data(), account: "  ")
            XCTFail("Expected validation error")
        } catch {
            XCTAssertEqual(error as? CredentialStoreError, .invalidAccount)
        }
    }
}
