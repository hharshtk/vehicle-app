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

  private func openToolsFromTheButton() {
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

    openToolsFromTheButton()
    choose("Everything overdue")
    app.buttons["Replace"].tap()
    XCTAssertTrue(app.navigationBars["Developer Tools"].waitForNonExistence(timeout: 10))
    XCTAssertTrue(text("Late").waitForExistence(timeout: 5))
    app.tabBars.buttons["Due"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Overdue"].waitForExistence(timeout: 5))
    keepScreenshot("everything overdue")

    // No vehicle means no Settings, so the button has to be the way out.
    openToolsFromTheButton()
    choose("First launch")
    app.buttons["Replace"].tap()
    XCTAssertTrue(app.navigationBars["Developer Tools"].waitForNonExistence(timeout: 10))
    XCTAssertTrue(app.buttons["Settings"].waitForNonExistence(timeout: 5))
    keepScreenshot("first launch")

    openToolsFromTheButton()
    app.buttons["Reset"].tap()
    XCTAssertTrue(app.buttons["Test garage"].waitForNonExistence(timeout: 10))
    XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.navigationBars["Developer Tools"].exists)
    keepScreenshot("back in the own garage")
  }

  /// The test garage has to behave like the real app, so nothing may move or be covered for good.
  func testTheButtonIsOutOfTheWay() throws {
    app.launch(garage: "sample")
    let settings = app.buttons["Settings"]
    XCTAssertTrue(settings.waitForExistence(timeout: 10))
    let place = settings.frame
    settings.tap()
    let tools = app.buttons["Developer Tools"]
    for _ in 0..<8 where !tools.isHittable { app.swipeUp() }
    tools.tap()
    app.buttons["Generate"].tap()
    let button = app.buttons["Test garage"]
    XCTAssertTrue(button.waitForExistence(timeout: 10))
    XCTAssertTrue(settings.waitForExistence(timeout: 5))
    XCTAssertEqual(settings.frame, place, "The screen is where it is in the own garage")
    sleep(2)
    for tab in ["Log", "Stats", "Due", "Garage"] {
      let item = app.tabBars.buttons[tab].firstMatch
      XCTAssertTrue(item.isHittable, tab)
      item.tap()
      sleep(1)
      keepScreenshot("button on \(tab)")
    }

    let before = button.frame
    let start = button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 250, dy: -300)))
    sleep(1)
    XCTAssertFalse(app.navigationBars["Developer Tools"].exists, "Dragging does not open it")
    XCTAssertGreaterThan(button.frame.minX, app.frame.midX)
    XCTAssertLessThan(button.frame.minY, before.minY - 200)
    XCTAssertGreaterThanOrEqual(button.frame.width, 44)
    keepScreenshot("button after a drag")

    // The real app's own controls still work, and a sheet covers the button.
    settings.tap()
    XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    XCTAssertFalse(button.isHittable)
    app.buttons["Close"].firstMatch.tap()
    XCTAssertTrue(app.navigationBars["Settings"].waitForNonExistence(timeout: 5))
    button.tap()
    XCTAssertTrue(app.navigationBars["Developer Tools"].waitForExistence(timeout: 5))
  }
}
