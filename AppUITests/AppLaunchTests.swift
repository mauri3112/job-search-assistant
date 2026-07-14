import XCTest

@MainActor
final class AppLaunchTests: XCTestCase {
    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments.append("--ui-testing")
        app.launch()
        return app
    }

    func testAppLaunches() {
        let app = launchApp()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Professional profile"].waitForExistence(timeout: 5))
    }

    func testPrimaryNavigationAndSettingsControls() {
        let app = launchApp()

        app.buttons["sidebar.Settings"].click()
        XCTAssertTrue(app.otherElements["settings.view"].waitForExistence(timeout: 3))

        app.secureTextFields["settings.apiKey"].click()
        app.secureTextFields["settings.apiKey"].typeText("sk-ui-test-value")
        app.buttons["settings.apiKey.save"].click()
        XCTAssertTrue(app.staticTexts["API key stored in Keychain"].waitForExistence(timeout: 2))

        app.staticTexts["sidebar.Job Search"].click()
        XCTAssertTrue(app.buttons["search.run"].waitForExistence(timeout: 3))
    }

    func testProfileScanReviewFlow() {
        let app = launchApp()

        app.buttons["profile.scan"].click()
        XCTAssertTrue(app.buttons["profile.scan.confirm"].waitForExistence(timeout: 2))
        app.buttons["profile.scan.confirm"].click()
        XCTAssertTrue(app.buttons["profile.patch.apply"].waitForExistence(timeout: 5))
        app.buttons["profile.patch.apply"].click()
        XCTAssertTrue(app.otherElements["inline.banner"].waitForExistence(timeout: 2))
    }

    func testPrepareFilesFlowIsReachable() {
        let app = launchApp()

        app.staticTexts["sidebar.Job Search"].click()
        XCTAssertTrue(app.buttons["job.prepare"].waitForExistence(timeout: 3))
        app.buttons["job.prepare"].click()
        XCTAssertTrue(app.otherElements["application.preparation"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["application.build"].exists)
    }
}
