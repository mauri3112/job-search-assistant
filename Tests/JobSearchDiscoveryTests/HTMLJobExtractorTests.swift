import Foundation
import XCTest

@testable import JobSearchDiscovery

final class HTMLJobExtractorTests: XCTestCase {
    func testExtractsJSONLDJobPosting() throws {
        let html = """
            <html><head><link rel="canonical" href="https://example.com/jobs/123?utm_source=test">
            <script type="application/ld+json">
            {"@type":"JobPosting","title":"Research Engineer","description":"<p>Build reliable systems.</p>",
             "hiringOrganization":{"name":"Example Labs"},"jobLocation":{"address":{"addressLocality":"Berlin","addressCountry":"DE"}},
             "datePosted":"2026-07-01","validThrough":"2026-08-01","employmentType":"FULL_TIME","identifier":{"value":"123"}}
            </script></head><body><h1>Research Engineer</h1></body></html>
            """
        let url = URL(string: "https://example.com/jobs/123")!
        let result = try StaticHTMLJobExtractor().extract(from: JobPage(requestedURL: url, finalURL: url, html: html))
        XCTAssertEqual(result.title, "Research Engineer")
        XCTAssertEqual(result.company, "Example Labs")
        XCTAssertEqual(result.location, "Berlin, DE")
        XCTAssertEqual(result.externalJobID, "123")
        XCTAssertTrue(result.appearsToBeJob)
    }

    func testCareerLinkDiscoveryFiltersPrivacyAndLogin() throws {
        let html = """
            <a href="/jobs/1">Software Engineer</a>
            <a href="/privacy">Privacy</a>
            <a href="/login/jobs">Login</a>
            """
        let links = try CareerPageLinkDiscoverer().discoverLinks(
            in: html, baseURL: URL(string: "https://example.com/careers")!
        )
        XCTAssertEqual(links.map(\.absoluteString), ["https://example.com/jobs/1"])
    }
}
