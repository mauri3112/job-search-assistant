import XCTest
@testable import JobSearchDomain

final class DomainModuleTests: XCTestCase {
    func testDomainSchemaStartsAtOne() {
        XCTAssertEqual(JobSearchDomainModule.schemaVersion, 1)
    }
}
