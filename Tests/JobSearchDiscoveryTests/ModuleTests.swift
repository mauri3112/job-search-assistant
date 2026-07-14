import XCTest
@testable import JobSearchDiscovery

final class DiscoveryModuleTests: XCTestCase {
    func testDiscoveryModuleLoads() {
        _ = JobSearchDiscoveryModule.self
    }
}
