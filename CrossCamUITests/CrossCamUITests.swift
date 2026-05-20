import XCTest

final class CrossCamUITests: XCTestCase {

    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments.append("--uitesting")
        app.launch()
    }

    override func tearDownWithError() throws {
        app = nil
    }

    // MARK: - Launch

    func testAppLaunches() {
        XCTAssertTrue(app.exists)
    }

    // MARK: - Tab Bar

    func testTabBarHasTwoTabs() {
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 5))
        XCTAssertEqual(tabBar.buttons.count, 2)
    }

    func testRecordTabExists() {
        XCTAssertTrue(app.tabBars.buttons["Record"].waitForExistence(timeout: 5))
    }

    func testClipsTabExists() {
        XCTAssertTrue(app.tabBars.buttons["Clips"].waitForExistence(timeout: 5))
    }

    func testNavigateToClipsTab() {
        let clipsTab = app.tabBars.buttons["Clips"]
        guard clipsTab.waitForExistence(timeout: 5) else {
            XCTFail("Clips tab not found")
            return
        }
        clipsTab.tap()
        XCTAssertTrue(app.navigationBars["Clips"].waitForExistence(timeout: 3))
    }

    func testNavigateBackToRecordTab() {
        app.tabBars.buttons["Clips"].tap()
        app.tabBars.buttons["Record"].tap()
        // Record tab shows the camera preview — no nav bar
        XCTAssertTrue(app.tabBars.buttons["Record"].isSelected)
    }

    // MARK: - Clips List

    func testClipsTabShowsSortPicker() {
        app.tabBars.buttons["Clips"].tap()
        // Picker with Recent / Location / Duration segments
        let picker = app.segmentedControls.firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 3))
    }

    func testClipsTabMapToggle() {
        app.tabBars.buttons["Clips"].tap()
        // Toolbar should have map/list toggle buttons
        XCTAssertTrue(app.toolbars.firstMatch.waitForExistence(timeout: 3))
    }
}
