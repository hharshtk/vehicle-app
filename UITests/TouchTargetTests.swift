import XCTest

/// Every button must be large enough for a thumb. SwiftUI gives a button the size of its label, whatever frame is around it.
@MainActor
final class TouchTargetTests: XCTestCase {
  private let app = XCUIApplication()

  /// The names and sizes of buttons that are too small. Bars, keyboards and system pickers are Apple's own.
  private func tooSmall(on screen: [String]) -> [String] {
    app.launchArguments = ["-garage", "sample", "-AppleLanguages", "(en)", "-AppleLocale", "en_IN"] + screen
    app.launch()
    XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 10))
    sleep(1)
    var found: [String] = []
    func look(at element: any XCUIElementSnapshot) {
      guard ![.navigationBar, .tabBar, .toolbar, .keyboard, .datePicker, .searchField, .segmentedControl, .map].contains(element.elementType) else { return }
      if element.elementType == .button, element.identifier != "SheetGrabber", min(element.frame.width, element.frame.height) < 43.5 {
        found.append("\(screen.joined(separator: " ")): \(element.label) \(Int(element.frame.width))×\(Int(element.frame.height))")
      }
      element.children.forEach(look)
    }
    if let root = try? app.snapshot() { look(at: root) }
    return found
  }

  func testEveryButtonIsLargeEnough() throws {
    let screens = [
      [], ["-tab", "log"], ["-tab", "log", "-log", "raw"], ["-tab", "stats"], ["-tab", "due"], ["-tab", "due", "-open", "document"], ["-tab", "due", "-open", "plan"],
      ["-tab", "due", "-open", "payment"], ["-sheet", "vehicle"], ["-sheet", "plate"], ["-sheet", "fuel"], ["-sheet", "stations", "-select", "Hill"], ["-sheet", "stations", "-location", "refused"],
      ["-sheet", "fuel", "-choosing", "YES"], ["-sheet", "service"], ["-sheet", "payment"],
      ["-sheet", "newDocument"], ["-sheet", "newPlan"], ["-sheet", "settings"],
    ]
    let found = screens.flatMap(tooSmall)
    XCTAssertTrue(found.isEmpty, "\n" + found.joined(separator: "\n"))
  }
}
