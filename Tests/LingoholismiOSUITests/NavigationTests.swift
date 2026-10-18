import XCTest

final class NavigationTests: XCTestCase {
    @MainActor func testFiveTabsSettingsAndBack() throws {
        let app=XCUIApplication();app.launch()
        for tab in ["Home","Library","Learn","Vocabulary","Review"] {
            let button=app.tabBars.buttons[tab]
            XCTAssertTrue(button.waitForExistence(timeout:5));button.tap()
            let settings=app.buttons["个人设置"]
            XCTAssertTrue(settings.waitForExistence(timeout:5));settings.tap()
            XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout:5))
            app.navigationBars.buttons.element(boundBy:0).tap()
            XCTAssertTrue(app.buttons["个人设置"].waitForExistence(timeout:5))
        }
    }
    @MainActor func testBundledDictionaryThroughRealUI() throws {
        let app=XCUIApplication();app.launch();app.tabBars.buttons["Vocabulary"].tap()
        app.buttons["查词验证 · ECDICT"].tap()
        let input=app.textFields["英文单词或短语"]
        XCTAssertTrue(input.waitForExistence(timeout:5));input.tap();input.typeText("ran")
        app.buttons["查询"].tap()
        XCTAssertTrue(app.staticTexts["run"].waitForExistence(timeout:15))
        app.navigationBars.buttons.element(boundBy:0).tap()
        XCTAssertTrue(app.buttons["查词验证 · ECDICT"].waitForExistence(timeout:5))
    }
}
