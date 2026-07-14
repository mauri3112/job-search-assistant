import XCTest
@testable import JobSearchAssistant

final class AppSmokeTests: XCTestCase {
    func testBrandingIsCentralized() {
        XCTAssertEqual(Branding.productName, "Job Search Assistant")
    }
}

