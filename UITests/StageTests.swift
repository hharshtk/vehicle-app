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
  private let start = "Seen from the front right"

  private func keepScreenshot(_ name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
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

  func testDragTurnsAndDoubleTapResets() throws {
    XCTAssertEqual(view, start)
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
    let before = stage.frame.minY
    drag(from: CGVector(dx: 0.5, dy: 0.8), to: CGVector(dx: 0.5, dy: 0.1))
    XCTAssertLessThan(stage.frame.minY, before - 40)
    XCTAssertEqual(view, start)
  }

  func testThePlateIsAddedFromTheStage() throws {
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
    stage.coordinate(withNormalizedOffset: CGVector(dx: 0.81, dy: 0.72)).tap()
    XCTAssertTrue(field.waitForExistence(timeout: 5), "A tap on the plate edits it")
    XCTAssertEqual(field.value as? String, "KA 01 AB 1234")
  }
}
