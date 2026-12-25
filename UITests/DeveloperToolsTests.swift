import XCTest

/// Making, replacing and removing made-up entries through the real screens.
@MainActor
final class DeveloperToolsTests: XCTestCase {
  private let app = XCUIApplication()

  override func setUp() async throws { continueAfterFailure = false }

  private func keepScreenshot(_ name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  private func text(_ part: String) -> XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
  }

  private func choose(_ scenario: String) {
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Scenario'")).firstMatch.tap()
    let choice = app.buttons[scenario].firstMatch
    XCTAssertTrue(choice.waitForExistence(timeout: 5))
    choice.tap()
    XCTAssertTrue(app.buttons["Replace"].waitForExistence(timeout: 5))
  }

  private func openToolsFromTheStrip() {
    app.buttons["Test garage"].tap()
    XCTAssertTrue(app.navigationBars["Developer Tools"].waitForExistence(timeout: 5))
  }

  func testTheTestGarageComesAndGoes() throws {
    app.launch(garage: "one")
    XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["Test garage"].exists)
    app.buttons["Settings"].tap()
    let tools = app.buttons["Developer Tools"]
    for _ in 0..<8 where !tools.isHittable { app.swipeUp() }
    tools.tap()
    XCTAssertTrue(app.navigationBars["Developer Tools"].waitForExistence(timeout: 5))
    keepScreenshot("developer tools")

    app.buttons["Generate"].tap()
    XCTAssertTrue(app.buttons["Test garage"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.navigationBars["Developer Tools"].waitForNonExistence(timeout: 5))
    XCTAssertTrue(text("Ruby").waitForExistence(timeout: 5))
    sleep(2)
    keepScreenshot("test garage")

    openToolsFromTheStrip()
    choose("Everything overdue")
    app.buttons["Replace"].tap()
    XCTAssertTrue(app.navigationBars["Developer Tools"].waitForNonExistence(timeout: 10))
    XCTAssertTrue(text("Late").waitForExistence(timeout: 5))
    app.tabBars.buttons["Due"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Overdue"].waitForExistence(timeout: 5))
    keepScreenshot("everything overdue")

    // No vehicle means no Settings, so the strip has to be the way out.
    openToolsFromTheStrip()
    choose("First launch")
    app.buttons["Replace"].tap()
    XCTAssertTrue(app.navigationBars["Developer Tools"].waitForNonExistence(timeout: 10))
    XCTAssertTrue(app.buttons["Settings"].waitForNonExistence(timeout: 5))
    keepScreenshot("first launch")

    openToolsFromTheStrip()
    app.buttons["Reset"].tap()
    XCTAssertTrue(app.buttons["Test garage"].waitForNonExistence(timeout: 10))
    XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.navigationBars["Developer Tools"].exists)
    keepScreenshot("back in the own garage")
  }
}
