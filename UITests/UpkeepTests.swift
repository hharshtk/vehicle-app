import XCTest

/// The one action on each row of Due, through the real buttons and with the sample garage.
@MainActor
final class UpkeepTests: XCTestCase {
  private let app = XCUIApplication()

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-garage", "sample", "-tab", "due", "-AppleLanguages", "(en)", "-AppleLocale", "en_IN"]
    app.launch()
    XCTAssertTrue(app.staticTexts["Overdue"].waitForExistence(timeout: 10))
  }

  private func text(_ start: String) -> XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
  }

  private func keepScreenshot(_ name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  func testPaidMovesOnAndCanBeUndone() throws {
    let row = text("Ravi, ₹600 · in")
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    let before = row.label
    app.buttons["Paid"].firstMatch.tap()
    // Undo goes after 5 seconds, so nothing slow comes before it.
    let undo = app.buttons["Undo"].firstMatch
    XCTAssertTrue(undo.waitForExistence(timeout: 5))
    undo.tap()
    XCTAssertTrue(text(before).waitForExistence(timeout: 5), "The payment is due again")
    XCTAssertFalse(app.alerts.firstMatch.exists)

    app.buttons["Paid"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Ravi paid"].waitForExistence(timeout: 5))
    XCTAssertFalse(text(before).exists)
    keepScreenshot("paid")
    app.buttons["Log"].firstMatch.tap()
    XCTAssertTrue(text("Car cleaning, Cleaning").waitForExistence(timeout: 5))
    keepScreenshot("in the log")
  }

  func testDoneSavesTheServiceAndStartsThePlanAgain() throws {
    app.buttons["Done"].firstMatch.tap()
    let amount = app.textFields["Amount"].firstMatch
    XCTAssertTrue(amount.waitForExistence(timeout: 5))
    amount.tap()
    amount.typeText("950")
    keepScreenshot("service form")
    app.buttons["Save service"].tap()
    XCTAssertTrue(app.staticTexts["Service saved"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Overdue"].waitForNonExistence(timeout: 5))
    keepScreenshot("nothing overdue")
  }

  /// Entries open here as well, so their buttons have to work here too.
  func testAnEntryInThePlansHistoryCanBeEdited() throws {
    app.launchArguments += ["-open", "plan"]
    app.launch()
    let service = app.buttons.matching(NSPredicate(format: "label CONTAINS 'City Garage'")).firstMatch
    XCTAssertTrue(app.staticTexts["History"].waitForExistence(timeout: 10))
    for _ in 0..<3 where !service.isHittable { app.swipeUp() }
    service.tap()
    app.buttons["Actions"].firstMatch.tap()
    app.buttons["Edit"].firstMatch.tap()
    let save = app.buttons["Save changes"]
    XCTAssertTrue(save.waitForExistence(timeout: 5))
    keepScreenshot("edit from the history")
    save.tap()
    XCTAssertTrue(save.waitForNonExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["History"].waitForExistence(timeout: 5))
  }

  func testANewDocumentAppearsInDue() throws {
    app.buttons["Add"].firstMatch.tap()
    app.buttons["Document"].firstMatch.tap()
    let registration = app.buttons["Registration"].firstMatch
    XCTAssertTrue(registration.waitForExistence(timeout: 5))
    registration.tap()
    XCTAssertFalse(app.buttons["Save document"].isEnabled)
    // One element for the row and its button, as VoiceOver reads it.
    app.buttons.matching(NSPredicate(format: "label CONTAINS 'Add date'")).firstMatch.tap()
    app.buttons["Save document"].tap()
    XCTAssertTrue(app.staticTexts["Registration saved"].waitForExistence(timeout: 5))
    // It ends in a year, so it is at the end of the list.
    for _ in 0..<5 where !text("Registration").exists { app.swipeUp() }
    XCTAssertTrue(text("Registration").exists)
    keepScreenshot("new document")
  }
}
