import XCTest

/// A loan from the first number to the last payment, through the real buttons.
@MainActor
final class LoanTests: XCTestCase {
  private let app = XCUIApplication()

  override func setUp() async throws { continueAfterFailure = false }

  private func element(_ part: String) -> XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
  }

  private func reach(_ element: XCUIElement) {
    for _ in 0..<8 where !element.isHittable { app.swipeUp() }
  }

  private func keepScreenshot(_ name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  func testANewLoanNeedsThreeNumbers() throws {
    app.launch(garage: "sample")
    // One tap from Garage.
    let offer = app.buttons["Add loan"].firstMatch
    XCTAssertTrue(offer.waitForExistence(timeout: 10))
    keepScreenshot("offer in Garage")
    offer.tap()
    let amount = app.textFields["How much did you borrow?"].firstMatch
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    amount.typeText("800000")
    app.buttons["Next"].tap()
    app.textFields["EMI"].firstMatch.typeText("16607")
    XCTAssertFalse(app.buttons["Save loan"].isEnabled)
    app.buttons["Next"].tap()
    app.textFields["Number of EMIs"].firstMatch.typeText("60")
    XCTAssertTrue(app.textFields["Interest a year, calculated"].waitForExistence(timeout: 5))
    XCTAssertEqual(app.textFields["Interest a year, calculated"].value as? String, "9")
    keepScreenshot("new loan")
    app.buttons["Save loan"].tap()
    XCTAssertTrue(app.staticTexts["Loan saved"].waitForExistence(timeout: 5))
    let loan = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Loan'")).firstMatch
    XCTAssertTrue(loan.waitForExistence(timeout: 5))
    reach(loan)
    loan.tap()
    XCTAssertTrue(element("Left to pay").waitForExistence(timeout: 5))
    keepScreenshot("its page")
  }

  func testTheOfferCanBeSentAway() throws {
    app.launch(garage: "sample")
    let offer = app.buttons["Add loan"].firstMatch
    XCTAssertTrue(offer.waitForExistence(timeout: 10))
    app.buttons["This vehicle has no loan"].firstMatch.tap()
    XCTAssertTrue(offer.waitForNonExistence(timeout: 5))
    app.buttons["Add"].firstMatch.tap()
    app.buttons["Loan"].firstMatch.tap()
    XCTAssertTrue(app.textFields["How much did you borrow?"].waitForExistence(timeout: 5))
  }

  func testPayingByHandCanBeUndone() throws {
    app.launch(garage: "loans", ["-vehicle", "Hopper", "-tab", "due", "-open", "loan"])
    let paid = app.buttons["Mark as paid"]
    XCTAssertTrue(paid.waitForExistence(timeout: 10))
    XCTAssertTrue(element("late").exists)
    paid.tap()
    let undo = app.buttons["Undo"].firstMatch
    XCTAssertTrue(undo.waitForExistence(timeout: 5))
    XCTAssertFalse(element("late").exists)
    undo.tap()
    XCTAssertTrue(element("late").waitForExistence(timeout: 5))
  }

  func testAnExtraPaymentIsTriedOutAndSaved() throws {
    app.launch(garage: "loans", ["-tab", "due", "-open", "loan"])
    XCTAssertTrue(element("Left to pay").waitForExistence(timeout: 10))
    let before = element("Left to pay").label
    let chip = app.buttons["₹50,000"].firstMatch
    reach(chip)
    chip.tap()
    XCTAssertTrue(element("of interest").waitForExistence(timeout: 5))
    keepScreenshot("tried out")
    let done = app.buttons["I paid this"]
    reach(done)
    done.tap()
    let save = app.buttons["Save payment"]
    XCTAssertTrue(save.waitForExistence(timeout: 5))
    keepScreenshot("extra payment")
    save.tap()
    XCTAssertTrue(app.staticTexts["Extra payment saved"].waitForExistence(timeout: 5))
    for _ in 0..<8 where !element("Left to pay").isHittable { app.swipeDown() }
    XCTAssertNotEqual(element("Left to pay").label, before)
  }

  func testThePaidOffLoanHasAListOfWhatIsLeftToDo() throws {
    app.launch(garage: "loans", ["-vehicle", "Torque", "-sheet", "loan"])
    let step = element("Tell your insurer")
    XCTAssertTrue(step.waitForExistence(timeout: 10))
    reach(step)
    XCTAssertFalse(step.isSelected)
    step.tap()
    XCTAssertTrue(step.wait(for: \.isSelected, toEqual: true, timeout: 5))
    keepScreenshot("paid off")
  }
}
