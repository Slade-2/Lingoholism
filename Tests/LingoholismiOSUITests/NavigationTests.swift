import XCTest

final class NavigationTests: XCTestCase {
    @MainActor private func makeApp() throws -> XCUIApplication {
        #if !targetEnvironment(simulator)
        throw XCTSkip("This navigation harness requires the simulator's isolated data route.")
        #endif
        let app=XCUIApplication(),root=FileManager.default.temporaryDirectory.appendingPathComponent("Lingoholism-Navigation-"+UUID().uuidString)
        app.launchArguments=["--isolated-ui-tests"];app.launchEnvironment["LINGO_UI_TEST_ROOT"]=root.path
        addTeardownBlock { @MainActor in app.terminate();try? FileManager.default.removeItem(at:root) }
        return app
    }
    @MainActor func testFiveTabsSettingsAndBack() throws {
        let app=try makeApp();app.launch()
        for tab in ["Home","Library","Learn","Vocabulary","Review"] {
            let button=app.tabBars.buttons[tab]
            XCTAssertTrue(button.waitForExistence(timeout:5));button.tap()
            let settings=app.buttons["设置"]
            XCTAssertTrue(settings.waitForExistence(timeout:5));settings.tap()
            XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout:5))
            let done=app.navigationBars["设置"].buttons["完成"]
            XCTAssertTrue(done.exists);done.tap()
            XCTAssertTrue(app.buttons["设置"].waitForExistence(timeout:5))
            XCTAssertTrue(button.isSelected,"Done must keep the original tab selected")
            app.buttons["设置"].tap()
            XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout:5))
            app.navigationBars.buttons.element(boundBy:0).tap()
            XCTAssertTrue(app.buttons["设置"].waitForExistence(timeout:5))
            XCTAssertTrue(button.isSelected,"Back must keep the original tab selected")
        }
    }
    @MainActor func testBundledDictionaryThroughRealUI() throws {
        let app=try makeApp();app.launch();app.tabBars.buttons["Vocabulary"].tap()
        app.buttons["添加单词"].tap()
        let input=app.textFields["英文单词或短语"]
        XCTAssertTrue(input.waitForExistence(timeout:5));input.tap();input.typeText("ran")
        XCTAssertTrue(app.staticTexts["run"].waitForExistence(timeout:15))
        app.buttons["关闭"].tap()
        XCTAssertTrue(app.buttons["添加单词"].waitForExistence(timeout:5))
    }
}
