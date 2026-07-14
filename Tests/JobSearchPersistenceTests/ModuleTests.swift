import XCTest
@testable import JobSearchPersistence

final class PersistenceModuleTests: XCTestCase {
    func testPersistenceModuleLoads() {
        _ = JobSearchPersistenceModule.self
    }
}
