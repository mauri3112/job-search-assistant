import XCTest

final class AppLaunchTests: XCTestCase {
    func testAppLaunches() {
        let app = XCUIApplication()
        app.launchArguments.append("--ui-testing")
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
    }
}

