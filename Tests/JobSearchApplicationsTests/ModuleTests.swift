import XCTest
@testable import JobSearchApplications

final class ApplicationsModuleTests: XCTestCase {
    func testApplicationsModuleLoads() {
        _ = JobSearchApplicationsModule.self
    }
}
