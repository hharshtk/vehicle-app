import XCTest

/// Through the real Files screens: save a backup, restore it over the garage, lose everything and get it back.
@MainActor
final class BackupTests: XCTestCase {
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

  private func button(_ start: String) -> XCUIElement {
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
  }

  private func openSettings(at row: XCUIElement) {
    XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 10))
    app.buttons["Settings"].tap()
    XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    for _ in 0..<8 where !row.isHittable { app.swipeUp() }
    XCTAssertTrue(row.isHittable)
  }

  private func pickTheBackup() {
    let file = app.cells.matching(NSPredicate(format: "label CONTAINS ' backup 20'")).firstMatch
    XCTAssertTrue(file.waitForExistence(timeout: 20))
    file.tap()
    XCTAssertTrue(app.navigationBars["Restore a backup"].waitForExistence(timeout: 15))
    XCTAssertTrue(app.staticTexts["Saved"].waitForExistence(timeout: 10))
  }

  private func restoreAndCheck(_ odometer: String) {
    app.buttons.matching(NSPredicate(format: "label == 'Restore' AND isEnabled == true")).allElementsBoundByIndex.last?.tap()
    XCTAssertTrue(app.staticTexts["Backup restored"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.navigationBars["Restore a backup"].waitForNonExistence(timeout: 5))
    XCTAssertTrue(app.navigationBars["Settings"].waitForNonExistence(timeout: 5))
    XCTAssertEqual(app.buttons["Update odometer"].value as? String, odometer)
  }

  func testABackupBringsEverythingBack() throws {
    app.launch()
    XCTAssertTrue(app.buttons["Update odometer"].waitForExistence(timeout: 10))
    let odometer = try XCTUnwrap(app.buttons["Update odometer"].value as? String)

    openSettings(at: button("Save a backup"))
    button("Save a backup").tap()
    let save = app.buttons["Save"].firstMatch
    XCTAssertTrue(save.waitForExistence(timeout: 20))
    save.tap()
    // A file from an earlier run.
    let replace = app.buttons["Replace"].firstMatch
    if replace.waitForExistence(timeout: 3) { replace.tap() }
    let saved = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Last saved'")).firstMatch
    XCTAssertTrue(saved.waitForExistence(timeout: 15))
    keepScreenshot("backup, saved")

    for _ in 0..<4 where !button("Restore a backup").isHittable { app.swipeUp() }
    button("Restore a backup").tap()
    pickTheBackup()
    keepScreenshot("backup, over the garage")
    restoreAndCheck(odometer)

    openSettings(at: button("Delete all data"))
    button("Delete all data").tap()
    app.buttons["Delete everything"].firstMatch.tap()
    XCTAssertTrue(button("Restore a backup").waitForExistence(timeout: 10))
    keepScreenshot("backup, first run")
    button("Restore a backup").tap()
    pickTheBackup()
    keepScreenshot("backup, on a new phone")
    restoreAndCheck(odometer)
    keepScreenshot("backup, restored")
  }
}
