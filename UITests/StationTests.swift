import XCTest

/// Finding a pump and choosing it for a fill-up, with fixed sample pumps instead of the network.
@MainActor
final class StationTests: XCTestCase {
  private let app = XCUIApplication()

  override func setUp() async throws { continueAfterFailure = false }

  private func open(_ arguments: String...) {
    app.launchArguments = ["-garage", "sample", "-AppleLanguages", "(en)", "-AppleLocale", "en_IN"] + arguments
    app.launch()
  }

  private func row(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch }
  private var station: XCUIElement { app.buttons["station"].firstMatch }

  private func keepScreenshot(_ name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  private func typeFill() {
    let odometer = app.textFields["Odometer"].firstMatch
    XCTAssertTrue(odometer.waitForExistence(timeout: 10))
    odometer.typeText("54000")
    app.buttons["Next"].tap()
    app.textFields["Litres"].firstMatch.typeText("21")
  }

  /// Drags the form up, starting above the keyboard, until the whole row is clear of the Save bar.
  private func reachStation() {
    let save = app.buttons["Save fill-up"]
    XCTAssertTrue(station.waitForExistence(timeout: 5))
    for _ in 0..<4 where station.frame.maxY > save.frame.minY {
      let start = app.textFields["total"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
      start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -160)))
    }
    XCTAssertLessThanOrEqual(station.frame.maxY, save.frame.minY)
    XCTAssertTrue(station.isHittable)
  }

  func testPickingAPumpKeepsWhatWasTyped() throws {
    open("-sheet", "fuel")
    typeFill()
    let price = app.textFields["unitPrice"].firstMatch.value as? String
    let total = app.textFields["total"].firstMatch.value as? String
    reachStation()
    station.tap()

    let mill = row("Old Mill Service Station")
    XCTAssertTrue(mill.waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Use this pump"].exists, "The last station is on the map, so it starts selected")
    let last = row("Hill Stop")
    XCTAssertTrue(last.isSelected)
    sleep(1)
    XCTAssertLessThanOrEqual(last.frame.maxY, app.buttons["Use this pump"].frame.minY, "The button does not cover it")
    // Half hidden before the tap or not, the chosen row ends up above the button.
    let garden = row("Garden Gate Fuels")
    if garden.exists, garden.isHittable {
      garden.tap()
      sleep(1)
      XCTAssertLessThanOrEqual(garden.frame.maxY, app.buttons["Use this pump"].frame.minY)
    }
    mill.tap()
    XCTAssertTrue(mill.isSelected)
    sleep(1)
    XCTAssertLessThanOrEqual(mill.frame.maxY, app.buttons["Use this pump"].frame.minY, "The button does not cover the chosen row")
    keepScreenshot("chosen in the picker")
    app.buttons["Use this pump"].tap()

    XCTAssertTrue(app.buttons["Use this pump"].waitForNonExistence(timeout: 5))
    XCTAssertTrue(station.label.contains("Old Mill Service Station"))
    XCTAssertEqual(app.textFields["Odometer"].firstMatch.value as? String, "54000")
    XCTAssertEqual(app.textFields["quantity"].firstMatch.value as? String, "21")
    XCTAssertEqual(app.textFields["unitPrice"].firstMatch.value as? String, price)
    XCTAssertEqual(app.textFields["total"].firstMatch.value as? String, total)
    keepScreenshot("back in the form")
    app.buttons["Save fill-up"].tap()
    XCTAssertTrue(app.buttons["Save fill-up"].waitForNonExistence(timeout: 5))
    app.buttons["Log"].firstMatch.tap()
    let saved = app.buttons.matching(NSPredicate(format: "label CONTAINS '21 L' OR label CONTAINS '21\u{00A0}L'")).firstMatch
    XCTAssertTrue(saved.waitForExistence(timeout: 5))
    XCTAssertTrue(saved.label.contains("Old Mill Service Station"))
  }

  /// A repeat fill needs the same two fields as before, and the station can be left out.
  func testSavingWithNoPump() throws {
    open("-sheet", "fuel")
    typeFill()
    XCTAssertTrue(app.buttons["Save fill-up"].isHittable, "Nothing needs scrolling")
    XCTAssertTrue(app.buttons["Save fill-up"].isEnabled)
    reachStation()
    app.buttons["Remove pump"].tap()
    XCTAssertTrue(app.buttons["Remove pump"].waitForNonExistence(timeout: 5))
    XCTAssertTrue(station.label.contains("Optional"))
    app.buttons["Save fill-up"].tap()
    XCTAssertTrue(app.buttons["Save fill-up"].waitForNonExistence(timeout: 5))
    app.buttons["Log"].firstMatch.tap()
    let saved = app.buttons.matching(NSPredicate(format: "label CONTAINS '21 L' OR label CONTAINS '21\u{00A0}L'")).firstMatch
    XCTAssertTrue(saved.waitForExistence(timeout: 5))
    for name in ["Hill Stop", "Lake Road", "Ring Road"] { XCTAssertFalse(saved.label.contains(name)) }
  }

  /// The real prompt of iOS: not when the form opens, only with the map. After a no, everything else still works.
  func testRefusingTheLocation() throws {
    app.resetAuthorizationStatus(for: .location)
    open("-sheet", "fuel", "-location", "live")
    XCTAssertTrue(app.textFields["Odometer"].firstMatch.waitForExistence(timeout: 10))
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let refuse = springboard.alerts.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Don'")).firstMatch
    XCTAssertFalse(refuse.waitForExistence(timeout: 2), "Add does not ask")
    app.textFields["Odometer"].firstMatch.typeText("54000")
    reachStation()
    station.tap()
    XCTAssertTrue(refuse.waitForExistence(timeout: 10), "The map asks")
    keepScreenshot("the question")
    refuse.tap()

    XCTAssertTrue(app.staticTexts["The app cannot see your location."].waitForExistence(timeout: 10))
    XCTAssertTrue(app.buttons["Settings"].firstMatch.exists)
    keepScreenshot("refused")
    let search = app.searchFields.firstMatch
    search.tap()
    search.typeText("Cubbon Park\n")
    XCTAssertTrue(row("Lake Road Fuels").waitForExistence(timeout: 5))
    keepScreenshot("found by name")

    app.buttons["Type a name instead"].tap()
    let name = app.alerts.textFields.firstMatch
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    let old = name.value as? String ?? ""
    name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + "Village pump")
    app.alerts.buttons["Use this name"].tap()
    XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
    XCTAssertTrue(station.waitForExistence(timeout: 5))
    XCTAssertTrue(station.label.contains("Village pump"))
    XCTAssertFalse(station.label.contains("On the map"))
    XCTAssertEqual(app.textFields["Odometer"].firstMatch.value as? String, "54000")
  }

  func testFillingUpAtAPumpFromTheGarage() throws {
    open()
    let nearby = app.buttons["Nearby pumps"].firstMatch
    XCTAssertTrue(nearby.waitForExistence(timeout: 10))
    nearby.tap()
    let lake = row("Lake Road Fuels")
    XCTAssertTrue(lake.waitForExistence(timeout: 5))
    XCTAssertTrue(lake.label.contains("You paid"), "The last price is in the row")
    XCTAssertFalse(app.buttons["Fill up here"].exists)
    lake.tap()
    XCTAssertTrue(app.buttons["Directions"].waitForExistence(timeout: 5))
    app.buttons["Fill up here"].tap()
    XCTAssertTrue(app.buttons["Save fill-up"].waitForExistence(timeout: 5))
    reachStation()
    XCTAssertTrue(station.label.contains("Lake Road Fuels"))
    XCTAssertTrue(station.label.contains("Last time"))
  }

  func testAPinSelectsItsRowAndMovingTheMapOffersASearch() throws {
    open("-sheet", "stations")
    let hill = row("Hill Stop")
    XCTAssertTrue(hill.waitForExistence(timeout: 10))
    sleep(2)
    let map = app.descendants(matching: .any)["map"].firstMatch
    // The visible part of the map, below the search field, is 6 km high with the owner in the middle.
    let top = app.searchFields.firstMatch.frame.maxY + 4
    let scale = (map.frame.maxY - top) / 6
    let pin = CGVector(dx: map.frame.midX - 1.1 * scale, dy: (top + map.frame.maxY) / 2 - 1.5 * scale - 18)
    app.coordinate(withNormalizedOffset: .zero).withOffset(pin).tap()
    XCTAssertTrue(app.buttons["Fill up here"].waitForExistence(timeout: 5))
    XCTAssertTrue(hill.isSelected)
    keepScreenshot("a pin and its row")

    XCTAssertFalse(app.buttons["Search this area"].exists, "The app moved the map itself")
    let middle = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: map.frame.midX, dy: map.frame.midY + 60))
    // Pumps are loaded a little beyond the edges, so the offer comes after more than a small move.
    for _ in 0..<3 { middle.withOffset(CGVector(dx: 100, dy: 0)).press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: -150, dy: 0))) }
    let again = app.buttons["Search this area"]
    XCTAssertTrue(again.waitForExistence(timeout: 5))
    keepScreenshot("search this area")
    again.tap()
    XCTAssertTrue(again.waitForNonExistence(timeout: 5))
  }

  func testZoomingOutBringsMorePumps() throws {
    open("-sheet", "stations")
    XCTAssertTrue(row("Hill Stop").waitForExistence(timeout: 10))
    sleep(2)
    let list = app.scrollViews.firstMatch
    list.swipeUp()
    XCTAssertFalse(row("Northern Cross").exists)
    app.descendants(matching: .any)["map"].firstMatch.pinch(withScale: 0.3, velocity: -1)
    for _ in 0..<4 where !row("Northern Cross").waitForExistence(timeout: 2) { list.swipeUp() }
    XCTAssertTrue(row("Northern Cross").exists)
    XCTAssertTrue(row("Ring Road Fuels").exists, "The ones from before stay")
    keepScreenshot("zoomed out")
  }

  func testAnElectricVehicleSaysCharger() throws {
    open("-vehicle", "Big Blue")
    let nearby = app.buttons["Nearby chargers"].firstMatch
    XCTAssertTrue(nearby.waitForExistence(timeout: 10))
    nearby.tap()
    XCTAssertTrue(row("Mall charger").waitForExistence(timeout: 5))
    row("Mall charger").tap()
    XCTAssertTrue(app.buttons["Charge here"].waitForExistence(timeout: 5))
    let words = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'pump' OR label CONTAINS[c] 'fill-up'"))
    XCTAssertEqual(words.allElementsBoundByIndex.filter(\.isHittable).map(\.label), [])
    keepScreenshot("chargers")
  }
}
