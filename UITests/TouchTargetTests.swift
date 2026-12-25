import XCTest

/// Every button must be large enough for a thumb. SwiftUI gives a button the size of its label, whatever frame is around it.
@MainActor
final class TouchTargetTests: XCTestCase {
  private let app = XCUIApplication()

  /// The names and sizes of buttons that are too small. Bars, keyboards and system pickers are Apple's own.
  private func tooSmall(on screen: [String], garage: String = "sample") -> [String] {
    app.launchArguments = ["-garage", garage, "-AppleLanguages", "(en)", "-AppleLocale", "en_IN"] + screen
    app.launch()
    XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 10))
    sleep(1)
    var found: [String] = []
    func look(at element: any XCUIElementSnapshot) {
      guard ![.navigationBar, .tabBar, .toolbar, .keyboard, .datePicker, .searchField, .segmentedControl, .map].contains(element.elementType) else { return }
      // The bar with word suggestions above the keyboard, which is not part of the keyboard's own element.
      guard element.identifier != "SystemInputAssistantView" else { return }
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
    let found = screens.flatMap { tooSmall(on: $0) }
    XCTAssertTrue(found.isEmpty, "\n" + found.joined(separator: "\n"))
  }

  func testEveryButtonOfALoanIsLargeEnough() throws {
    let screens = [
      [], ["-sheet", "loan"], ["-sheet", "addLoan"], ["-sheet", "loan", "-scroll", "1"], ["-tab", "due", "-open", "loanSchedule"], ["-sheet", "newLoan"], ["-sheet", "payExtra"],
      ["-sheet", "matchBalance"], ["-vehicle", "Torque", "-sheet", "loan"],
    ]
    let found = screens.flatMap { tooSmall(on: $0, garage: "loans") }
    XCTAssertTrue(found.isEmpty, "\n" + found.joined(separator: "\n"))
  }
}
