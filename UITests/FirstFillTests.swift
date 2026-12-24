import XCTest

/// The path everyone takes first: describe a vehicle, add two fill-ups, close the app and find it all again.
@MainActor
final class FirstFillTests: XCTestCase {
  private let app = XCUIApplication()

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-garage", "disk", "-AppleLanguages", "(en)", "-AppleLocale", "en_IN"]
  }

  private func type(_ text: String, into field: String) {
    let field = app.textFields[field].firstMatch
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    field.tap()
    field.typeText(text)
  }

  private func keepScreenshot(_ name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  func testFromFirstRunToMileageAndBack() throws {
    app.launchArguments += ["-reset", "YES"]
    app.launch()
    XCTAssertTrue(app.staticTexts["What do you drive?"].waitForExistence(timeout: 10))
    app.buttons["Sedan"].tap()
    app.buttons["Next"].tap()
    XCTAssertTrue(app.staticTexts["Which colour is it?"].waitForExistence(timeout: 5))
    app.buttons["Blue"].tap()
    app.buttons["Next"].tap()
    XCTAssertTrue(app.staticTexts["What does it run on?"].waitForExistence(timeout: 5))
    // Going back keeps every choice.
    app.buttons["Back"].tap()
    XCTAssertTrue(app.buttons["Blue"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Blue"].isSelected)
    app.buttons["Next"].tap()
    XCTAssertTrue(app.buttons["Petrol"].waitForExistence(timeout: 5))
    app.buttons["Next"].tap()
    type("41200", into: "Odometer now")
    keepScreenshot("1 details")
    app.buttons["Add to garage"].tap()

    let first = app.buttons["Add first fill-up"]
    XCTAssertTrue(first.waitForExistence(timeout: 5))
    keepScreenshot("2 empty garage")
    first.tap()
    type("41236", into: "Odometer")
    type("30", into: "Litres")
    type("3000", into: "Total")
    keepScreenshot("3 first fill")
    app.buttons["Save fill-up"].tap()
    // The garage answers with its headlights and the new figures. The words are for VoiceOver only.
    XCTAssertTrue(app.buttons["Save fill-up"].waitForNonExistence(timeout: 5))
    let progress = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH '1 of 2 full tanks'")).firstMatch
    XCTAssertTrue(progress.waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["Fill-up saved"].exists)

    // A repeat fill: the price is known, so two fields are enough and nothing needs scrolling.
    app.buttons["Add"].firstMatch.tap()
    let odometer = app.textFields["Odometer"].firstMatch
    XCTAssertTrue(odometer.waitForExistence(timeout: 5))
    odometer.typeText("41686")
    app.buttons["Next"].tap()
    app.textFields["Litres"].firstMatch.typeText("30")
    XCTAssertTrue(app.buttons["Save fill-up"].isHittable)
    keepScreenshot("4 second fill")
    app.buttons["Save fill-up"].tap()

    let mileage = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '15.0'")).firstMatch
    XCTAssertTrue(mileage.waitForExistence(timeout: 5))
    keepScreenshot("5 mileage")

    app.terminate()
    app.launchArguments.removeAll { ["-reset", "YES"].contains($0) }
    app.launch()
    XCTAssertTrue(mileage.waitForExistence(timeout: 10), "A restart must not lose anything")
    app.buttons["Log"].firstMatch.tap()
    XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Fill-up'")).count, 2)
    keepScreenshot("6 after restart")
  }
}
