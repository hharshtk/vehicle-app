import Foundation
import Testing
import VehicleCore
@testable import Features

struct FormatTests {
  private let india = Format(locale: Example.locale)

  @Test func moneyDropsEmptyDecimals() {
    #expect(india.money(Money(3_120, "INR")) == "₹3,120")
    #expect(india.money(Money(Decimal(string: "3120.50")!, "INR")) == "₹3,120.50")
    #expect(Format(locale: Locale(identifier: "ja_JP")).money(Money(1_200, "JPY")).contains("1,200"))
  }

  @Test func neverAddsCurrencies() {
    let totals = CurrencyTotals([Money(100, "INR"), Money(5, "EUR")])
    #expect(india.money(totals, main: "INR") == "₹100 + €5")
  }

  @Test func symbolsHaveNoDigits() {
    #expect(india.symbol("INR") == "₹")
    #expect(Format(locale: Locale(identifier: "de_DE")).symbol("EUR") == "€")
    #expect(Format(locale: Locale(identifier: "ar_EG")).symbol("KWD").contains { $0.isNumber } == false)
  }

  @Test func daysLeaveOutThisYear() {
    #expect(india.day(CalendarDate("2026-12-12")!, today: Example.today) == "12 Dec")
    #expect(india.day(CalendarDate("2025-12-12")!, today: Example.today) == "12 Dec 2025")
  }
}
