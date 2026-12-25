import XCTest

/// The two views of the log, with the sample garage.
@MainActor
final class JourneyTests: XCTestCase {
  private let app = XCUIApplication()

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-garage", "sample", "-tab", "log", "-AppleLanguages", "(en)", "-AppleLocale", "en_IN"]
    app.launch()
    XCTAssertTrue(app.segmentedControls.buttons["Journey"].waitForExistence(timeout: 10))
  }

  private func button(_ start: String) -> XCUIElement {
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
  }

  private func text(_ part: String) -> XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
  }

  private func keepScreenshot(_ name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  func testJourneyIsFirstAndTheRawLogIsStillThere() throws {
    XCTAssertTrue(app.segmentedControls.buttons["Journey"].isSelected)
    XCTAssertTrue(button("Fill-up, ").waitForExistence(timeout: 5))
    XCTAssertTrue(text("Distance driven").exists)
    XCTAssertFalse(button("Charge").exists, "One vehicle at a time")

    app.segmentedControls.buttons["Raw log"].tap()
    XCTAssertTrue(button("Charge").waitForExistence(timeout: 5), "Every vehicle")
    app.segmentedControls.buttons["Journey"].tap()
    XCTAssertTrue(button("Fill-up, ").waitForExistence(timeout: 5))
  }

  func testADriveOpensAndCloses() throws {
    let drive = app.buttons.matching(NSPredicate(format: "label CONTAINS 'further per litre than the'")).firstMatch
    XCTAssertTrue(drive.waitForExistence(timeout: 5))
    let height = drive.frame.height
    drive.tap()
    sleep(1)
    XCTAssertGreaterThan(drive.frame.height, height + 40)
    keepScreenshot("open drive")
    drive.tap()
    sleep(1)
    XCTAssertEqual(drive.frame.height, height, accuracy: 1)
    XCTAssertFalse(app.buttons["Edit"].exists, "It is not an entry, so nothing else opens")
  }

  func testChangingTheVehicle() throws {
    app.buttons["Ruby"].firstMatch.tap()
    app.buttons["Big Blue"].firstMatch.tap()
    XCTAssertTrue(button("Charge, ").waitForExistence(timeout: 5))
    XCTAssertFalse(button("Fill-up, ").exists)
    keepScreenshot("electric")
    // Ruby has fines, Big Blue has none.
    app.buttons["Filter"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Cleaning"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["Fines"].exists)
  }

  func testSearchAndFilter() throws {
    app.buttons["Filter"].firstMatch.tap()
    app.buttons["Service"].firstMatch.tap()
    XCTAssertTrue(button("Oil change").waitForExistence(timeout: 5))
    XCTAssertTrue(button("Fill-up, ").waitForNonExistence(timeout: 5))
    keepScreenshot("filtered")
    app.buttons["All"].firstMatch.tap()
    XCTAssertTrue(button("Fill-up, ").waitForExistence(timeout: 5))
    let search = app.searchFields.firstMatch
    if !search.exists { app.buttons["Search"].firstMatch.tap() }
    XCTAssertTrue(search.waitForExistence(timeout: 5))
    search.tap()
    search.typeText("Hill")
    XCTAssertTrue(text("Hill Stop").waitForExistence(timeout: 5))
    XCTAssertTrue(text("Lake Road").waitForNonExistence(timeout: 5))
    XCTAssertFalse(text("Distance driven").exists, "Two refills with a hidden one between them have no leg")
    keepScreenshot("found")
  }

  func testDeletingAndUndoingARefill() throws {
    let refill = button("Fill-up, ")
    XCTAssertTrue(refill.waitForExistence(timeout: 5))
    let label = refill.label
    refill.swipeLeft()
    app.buttons["Delete"].firstMatch.tap()
    let undo = app.buttons["Undo"].firstMatch
    XCTAssertTrue(undo.waitForExistence(timeout: 5))
    undo.tap()
    XCTAssertTrue(app.buttons[label].waitForExistence(timeout: 5))
    app.buttons[label].tap()
    XCTAssertTrue(text("Full tank").waitForExistence(timeout: 5))
  }

  /// A refill takes its leg with it, so more than one row goes. The list once crashed on that, but not every time.
  func testDeletingAgainAndAgain() throws {
    XCTAssertTrue(button("Fill-up, ").waitForExistence(timeout: 5))
    for start in ["Fill-up, ", "Tolls, ", "Fill-up, ", "Fill-up, ", "Parking, ", "Fill-up, "] {
      let row = button(start)
      let label = row.label
      row.swipeLeft()
      app.buttons["Delete"].firstMatch.tap()
      let undo = app.buttons["Undo"].firstMatch
      XCTAssertTrue(undo.waitForExistence(timeout: 5))
      // Undo goes after 5 seconds, so nothing slow comes before it.
      undo.tap()
      XCTAssertTrue(app.buttons[label].waitForExistence(timeout: 5))
    }
    let last = button("Fill-up, ").label
    app.buttons[last].swipeLeft()
    app.buttons["Delete"].firstMatch.tap()
    XCTAssertTrue(app.buttons[last].waitForNonExistence(timeout: 5))
  }

  /// With the only entry, the start of the line goes as well.
  func testDeletingTheOnlyEntry() throws {
    app.terminate()
    app.launchArguments[1] = "one"
    app.launch()
    let refill = button("Fill-up, ")
    XCTAssertTrue(refill.waitForExistence(timeout: 10))
    sleep(1)  // The page has only just appeared.
    refill.swipeLeft()
    app.buttons["Delete"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Undo"].firstMatch.waitForExistence(timeout: 5))
    app.buttons["Undo"].firstMatch.tap()
    XCTAssertTrue(button("Fill-up, ").waitForExistence(timeout: 5))
  }

  func testEverythingThatCannotBeMeasured() throws {
    app.terminate()
    app.launchArguments[1] = "gaps"
    app.launch()
    XCTAssertTrue(text("A fill-up was not logged").waitForExistence(timeout: 10))
    XCTAssertTrue(text("The odometer readings do not match").exists)
    keepScreenshot("gaps")
    for _ in 0..<4 where !text("Efficiency and cost cover 2 fill-ups").exists { app.swipeUp() }
    XCTAssertTrue(text("Efficiency and cost cover 2 fill-ups").exists)
    app.swipeUp()
    XCTAssertTrue(text("Your journey starts").waitForExistence(timeout: 5))
    keepScreenshot("gaps, older")

    app.buttons["Typo"].firstMatch.tap()
    app.buttons["Both"].firstMatch.tap()
    XCTAssertTrue(text("Two fuels share one odometer").waitForExistence(timeout: 5))
    XCTAssertFalse(text("Fuel efficiency").exists)
    keepScreenshot("two fuels")
    app.buttons["Both"].firstMatch.tap()
    app.buttons["New"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Add first entry"].waitForExistence(timeout: 5))
    keepScreenshot("nothing yet")
  }
}
