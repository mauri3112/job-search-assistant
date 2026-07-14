import Foundation
import XCTest
@testable import JobSearchDiscovery

final class JobDeduplicatorTests: XCTestCase {
    func testCanonicalURLAndFingerprintDeduplicateJobs() {
        let first = JobIdentity(
            canonicalURL: URL(string: "https://example.com/job/1?utm_source=x")!,
            title: "Research Engineer", company: "Example Labs", location: "Berlin"
        )
        let second = JobIdentity(
            canonicalURL: URL(string: "https://example.com/job/1")!,
            title: "Other", company: "Other", location: "Other"
        )
        XCTAssertTrue(JobDeduplicator().matches(first, second))

        let third = JobIdentity(
            canonicalURL: URL(string: "https://jobs.example.org/abc")!,
            title: "research-engineer", company: "EXAMPLE LABS", location: "Bérlin"
        )
        XCTAssertTrue(JobDeduplicator().matches(first, third))
    }
}

