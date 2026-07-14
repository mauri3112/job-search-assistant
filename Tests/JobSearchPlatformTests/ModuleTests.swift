import XCTest
@testable import JobSearchPlatform

final class PlatformModuleTests: XCTestCase {
    func testPlatformModuleLoads() {
        _ = JobSearchPlatformModule.self
    }
}
