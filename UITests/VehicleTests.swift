import XCTest

@MainActor
final class VehicleTests: XCTestCase {
  private let app = XCUIApplication()

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-garage", "sample", "-AppleLanguages", "(en)", "-AppleLocale", "en_IN"]
  }

  private func keepScreenshot(_ name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  func testAVehicleCanBeEdited() throws {
    app.launchArguments += ["-sheet", "vehicle"]
    app.launch()
    XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 10))
    app.buttons["Edit"].tap()
    let name = app.textFields["Name"].firstMatch
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    keepScreenshot("edit vehicle, top")
    app.swipeUp()
    keepScreenshot("edit vehicle, end")
    app.swipeDown()

    name.tap()
    name.typeText("My ")
    app.buttons["Save"].tap()
    XCTAssertTrue(app.navigationBars["My Ruby"].waitForExistence(timeout: 5))
  }

  func testUnitsCanBeChangedInSettings() throws {
    app.launchArguments += ["-sheet", "settings"]
    app.launch()
    let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ruby' AND label CONTAINS 'INR'")).firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.tap()
    XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 5))
    keepScreenshot("units")
    app.buttons["Save"].tap()
    XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 5))
    keepScreenshot("settings")
  }
}
