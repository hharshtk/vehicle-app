import XCTest

/// The 3D stage with real touches: turning, resetting, scrolling past it and the number plate.
@MainActor
final class StageTests: XCTestCase {
  private let app = XCUIApplication()

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-garage", "sample", "-AppleLanguages", "(en)", "-AppleLocale", "en_IN"]
    app.launch()
    XCTAssertTrue(stage.waitForExistence(timeout: 10))
    // The first model on a fresh simulator compiles its shaders.
    sleep(4)
  }

  private var stage: XCUIElement { app.buttons["Stage"].firstMatch }
  private var view: String { stage.value as? String ?? "" }
  private let start = "Seen from the front left"

  private func keepScreenshot(_ name: String) {
    // The app's own screenshot is cut off in landscape.
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  private func waitForView(_ passes: @escaping (String) -> Bool, _ message: String) {
    let done = expectation(for: NSPredicate { _, _ in MainActor.assumeIsolated { passes(self.view) } }, evaluatedWith: nil)
    XCTAssertEqual(XCTWaiter().wait(for: [done], timeout: 6), .completed, "\(message): \(view)")
  }

  private func drag(from: CGVector, to: CGVector) {
    stage.coordinate(withNormalizedOffset: from).press(forDuration: 0.05, thenDragTo: stage.coordinate(withNormalizedOffset: to))
  }

  private var back: XCUIElement { app.buttons["Back to the overview"].firstMatch }

  private func bringForward() {
    stage.tap()
    XCTAssertTrue(back.waitForExistence(timeout: 5), "A tap brings the vehicle forward")
    sleep(1)
  }

  func testATapBringsTheVehicleForwardAndTheButtonPutsItBack() throws {
    let place = stage.frame
    let odometer = app.buttons["Update odometer"].firstMatch
    XCTAssertTrue(odometer.isHittable)
    XCTAssertEqual(place.midX, app.frame.maxX, accuracy: app.frame.width * 0.05, "It stands at the right edge")
    XCTAssertGreaterThan(place.maxX, app.frame.maxX * 1.3, "Part of it is beyond the screen")
    keepScreenshot("overview")
    bringForward()
    XCTAssertEqual(stage.frame.midX, app.frame.midX, accuracy: 2)
    XCTAssertEqual(stage.frame.width, app.frame.width, accuracy: 2, "All of it is on screen")
    XCTAssertFalse(odometer.exists && odometer.isHittable, "The figures make room")
    XCTAssertTrue(app.tabBars.firstMatch.isHittable)
    keepScreenshot("forward")

    app.buttons["Vehicle details"].tap()
    XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 5))
    app.buttons["Close"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Edit"].waitForNonExistence(timeout: 5))

    drag(from: CGVector(dx: 0.8, dy: 0.5), to: CGVector(dx: 0.2, dy: 0.5))
    waitForView({ $0 != self.start }, "A drag turns the vehicle")
    back.tap()
    XCTAssertTrue(back.waitForNonExistence(timeout: 5))
    waitForView({ $0 == self.start }, "It goes back the way it came")
    sleep(1)
    XCTAssertEqual(stage.frame.midX, place.midX, accuracy: 2)
    XCTAssertEqual(stage.frame.midY, place.midY, accuracy: 2)
    XCTAssertTrue(odometer.isHittable)
    keepScreenshot("back in the overview")
  }

  /// On a large phone the overview fits the screen. Larger text makes it scroll.
  private func openWithLargerText() {
    app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]
    app.launch()
    XCTAssertTrue(stage.waitForExistence(timeout: 10))
    sleep(2)
  }

  func testAScrolledPageGoesToTheTopFirst() throws {
    openWithLargerText()
    let before = stage.frame.minY
    drag(from: CGVector(dx: 0.5, dy: 0.7), to: CGVector(dx: 0.5, dy: 0.4))
    XCTAssertLessThan(stage.frame.minY, before - 20)
    bringForward()
    XCTAssertEqual(stage.frame.midX, app.frame.midX, accuracy: 2)
    XCTAssertGreaterThan(stage.frame.minY, 0)
    XCTAssertTrue(app.frame.contains(stage.frame))
  }

  func testItFitsInLandscape() throws {
    XCUIDevice.shared.orientation = .landscapeLeft
    defer { XCUIDevice.shared.orientation = .portrait }
    sleep(2)
    XCTAssertGreaterThan(stage.frame.midX, app.frame.midX)
    keepScreenshot("landscape")
    bringForward()
    XCTAssertEqual(stage.frame.midX, app.frame.midX, accuracy: 2)
    XCTAssertTrue(app.buttons["Vehicle details"].isHittable)
    keepScreenshot("landscape forward")
    back.tap()
    XCTAssertTrue(back.waitForNonExistence(timeout: 5))
  }

  func testTheVehicleTurnsBesideTheFigures() throws {
    // Only the first half of the stage is on screen.
    drag(from: CGVector(dx: 0.45, dy: 0.6), to: CGVector(dx: 0.1, dy: 0.6))
    waitForView({ $0 != self.start }, "A drag turns the vehicle")
    XCTAssertFalse(back.exists, "A drag is not a tap")
    keepScreenshot("turned in the overview")
  }

  func testDragTurnsAndDoubleTapResets() throws {
    XCTAssertEqual(view, start)
    bringForward()
    drag(from: CGVector(dx: 0.8, dy: 0.5), to: CGVector(dx: 0.2, dy: 0.5))
    waitForView({ $0 != self.start }, "A drag turns the vehicle")
    keepScreenshot("turned")
    stage.pinch(withScale: 1.8, velocity: 2)
    keepScreenshot("closer")
    stage.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).doubleTap()
    waitForView({ $0 == self.start }, "A double tap goes back")
    XCTAssertFalse(app.buttons["Edit"].exists, "A double tap does not open the details")
    keepScreenshot("reset")
  }

  func testButtonsTurnTheVehicleAllTheWayRound() throws {
    bringForward()
    var seen: Set<String> = [view]
    for _ in 0..<7 {
      let before = view
      app.buttons["Turn right"].tap()
      waitForView({ $0 != before }, "Each tap shows the next side")
      seen.insert(view)
    }
    XCTAssertEqual(seen.count, 8)
  }

  func testAVerticalDragScrollsThePage() throws {
    openWithLargerText()
    let before = stage.frame.minY
    drag(from: CGVector(dx: 0.5, dy: 0.8), to: CGVector(dx: 0.5, dy: 0.1))
    XCTAssertLessThan(stage.frame.minY, before - 40)
    XCTAssertEqual(view, start)
  }

  func testThePlateIsAddedFromTheStage() throws {
    bringForward()
    app.buttons["Add number plate"].tap()
    let field = app.textFields["Registration"].firstMatch
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    field.typeText("KA 01 AB 1234")
    keepScreenshot("typing the plate")
    app.buttons["Save"].tap()
    let plate = app.buttons["Edit number plate"].firstMatch
    XCTAssertTrue(plate.waitForExistence(timeout: 5))
    XCTAssertEqual(plate.value as? String, "KA 01 AB 1234")
    XCTAssertTrue(stage.label.contains("KA 01 AB 1234"), "VoiceOver reads the plate")
    sleep(1)
    keepScreenshot("plate on the vehicle")

    // The plate itself opens the same sheet.
    stage.coordinate(withNormalizedOffset: CGVector(dx: 0.21, dy: 0.68)).tap()
    XCTAssertTrue(field.waitForExistence(timeout: 5), "A tap on the plate edits it")
    XCTAssertEqual(field.value as? String, "KA 01 AB 1234")
  }
}
