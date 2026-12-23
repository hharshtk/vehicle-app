import Foundation
import Testing
import VehicleCore

@Suite("Money")
struct MoneyTests {
  @Test(arguments: [("JPY", 0, "1234.5", 1_235), ("INR", 2, "1234.565", 123_457), ("KWD", 3, "1.2345", 1_235)])
  func roundsToTheCurrency(code: String, digits: Int, amount: String, minor: Int) {
    let currency = Currency(code)
    #expect(currency.minorDigits == digits)
    #expect(Money(d(amount), currency).minorUnits == minor)
  }

  @Test func convertsBackWithoutLoss() {
    #expect(Money(minorUnits: 1_235, currency: "KWD").amount == d("1.235"))
    #expect(Money(minorUnits: 500, currency: "JPY").amount == 500)
  }

  @Test func totalsStaySeparate() {
    let totals = CurrencyTotals([Money(10, "INR"), Money(5, "EUR"), Money(2, "INR")])
    #expect(totals.all == [Money(5, "EUR"), Money(12, "INR")])
    #expect(totals["INR"] == Money(12, "INR"))
    #expect(totals["USD"] == Money(0, "USD"))
  }
}

@Suite("Fill entry")
struct FillCalculatorTests {
  @Test func anyTwoGiveTheThird() {
    var fill = FillCalculator(currency: "INR")
    fill.enter(30, for: .quantity)
    #expect(fill.calculated == nil)
    fill.enter(100, for: .unitPrice)
    #expect(fill.total == 3_000)
    #expect(fill.calculated == .total)
  }

  @Test func theLastTwoEditedWin() {
    var fill = FillCalculator(currency: "INR")
    fill.enter(30, for: .quantity)
    fill.enter(100, for: .unitPrice)
    fill.enter(2_000, for: .total)
    #expect(fill.calculated == .quantity)
    #expect(fill.quantity == 20)
    fill.enter(25, for: .quantity)
    #expect(fill.calculated == .unitPrice)
    #expect(fill.unitPrice == 80)
  }

  @Test func prefilledPriceIsTheOldestEdit() {
    var fill = FillCalculator(currency: "INR", lastPrice: d("104.95"))
    #expect(fill.unitPrice == d("104.95"))
    fill.enter(20, for: .quantity)
    #expect(fill.total == 2_099)
    fill.enter(2_000, for: .total)
    #expect(fill.calculated == .unitPrice)
    #expect(fill.unitPrice == 100)
  }

  @Test func clearingAFieldClearsTheCalculatedOne() {
    var fill = FillCalculator(currency: "INR", lastPrice: 100)
    fill.enter(20, for: .quantity)
    fill.enter(nil, for: .quantity)
    #expect(fill.total == nil)
    #expect(fill.quantity == nil)
    #expect(fill.unitPrice == 100)
  }

  @Test func zeroNeverDivides() {
    var fill = FillCalculator(currency: "INR")
    fill.enter(0, for: .quantity)
    fill.enter(500, for: .total)
    #expect(fill.unitPrice == nil)
    #expect(fill.calculated == nil)
  }

  @Test func totalsRoundToTheCurrency() {
    var fill = FillCalculator(currency: "USD", lastPrice: d("3.459"))
    fill.enter(d("11.27"), for: .quantity)
    #expect(fill.total == d("38.98"))
    var yen = FillCalculator(currency: "JPY", lastPrice: 171)
    yen.enter(d("30.55"), for: .quantity)
    #expect(yen.total == 5_224)
  }
}

@Suite("Typed numbers")
struct NumberInputTests {
  @Test(arguments: [
    ("45.2", ".", "45.2"), ("45,2", ".", "45.2"), ("45,2", ",", "45.2"), ("45.2", ",", "45.2"),
    ("1,234.5", ".", "1234.5"), ("1.234,5", ",", "1234.5"), ("1,23,456", ".", "123456"),
    ("45,200", ".", "45200"), ("45.200", ",", "45200"), ("1.459", ".", "1.459"), ("1,459", ",", "1.459"),
    ("0,459", ".", "0.459"), ("45 200", ",", "45200"), ("४५.२", ".", "45.2"), ("٤٥٫٢", ".", "45.2"), (".5", ".", "0.5"),
  ])
  func readsCommaAndPoint(text: String, separator: String, expected: String) {
    #expect(NumberInput.decimal(from: text, decimalSeparator: separator) == d(expected))
  }

  @Test(arguments: ["", "abc", "12a", "-5", ".", "1.2.3,4,5"])
  func rejectsWhatIsNotANumber(text: String) {
    #expect(NumberInput.decimal(from: text, decimalSeparator: ".") == nil)
  }
}
