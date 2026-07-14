import Foundation
import XCTest

@testable import JobSearchDiscovery

final class URLCanonicalizerTests: XCTestCase {
    func testCanonicalizerRemovesTrackingAndSortsQuery() throws {
        let input = try XCTUnwrap(URL(string: "HTTPS://Example.COM/jobs/42/?utm_source=x&b=2&a=1#top"))
        XCTAssertEqual(
            URLCanonicalizer().canonicalize(input)?.absoluteString,
            "https://example.com/jobs/42?a=1&b=2"
        )
    }

    func testPublicPolicyBlocksPrivateAndInsecureURLs() throws {
        XCTAssertThrowsError(try PublicURLPolicy().validate(URL(string: "http://example.com")!))
        XCTAssertThrowsError(try PublicURLPolicy().validate(URL(string: "https://127.0.0.1/jobs")!))
        XCTAssertNoThrow(try PublicURLPolicy().validate(URL(string: "https://example.com/jobs")!))
    }
}
