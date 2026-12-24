import Foundation
import Testing
import VehicleCore
@testable import Features

@MainActor
struct FillDraftTests {
  private let car = Example.car()

  private func draft(_ entries: [EnergyEntry], editing entry: EnergyEntry? = nil, locale: Locale = Example.locale) async -> FillDraft {
    let snapshot = await Example.snapshot(VehicleHistory(vehicle: car, energyEntries: entries))
    return FillDraft(snapshot, editing: entry, context: Example.context(locale), format: Format(locale: locale))
  }

  @Test func aRepeatFillNeedsTwoFields() async throws {
    let draft = await draft([Example.fill(car, "2026-12-01", km: 10_400, liters: 30, price: 104.5, station: "Lake Road")])
    #expect(draft.price == "104.5")
    #expect(draft.station == "Lake Road")
    #expect(draft.isFull)
    #expect(!draft.isReady)

    draft.odometer.text = "10,850"
    draft.type("32", for: .quantity)
    #expect(draft.total == "3344")
    #expect(draft.calculated == .total)

    let entry = try #require(draft.records().first as? EnergyEntry)
    #expect(entry.odometer == .km(10_850))
    #expect(entry.quantity == Quantity(32, .liters))
    #expect(entry.total == Money(3_344, "INR"))
    #expect(entry.calculatedField == .total)
    #expect(entry.moment.localDate == Example.today)
    #expect(draft.records().count == 1)
  }

  @Test func theLastTwoEditedFieldsWin() async {
    let draft = await draft([Example.fill(car, "2026-12-01", km: 10_400, liters: 30)])
    draft.type("30", for: .quantity)
    draft.type("3300", for: .total)
    #expect(draft.price == "110")
    #expect(draft.calculated == .unitPrice)
  }

  @Test func typingIsNeverRewritten() async {
    let draft = await draft([])
    draft.type("32.", for: .quantity)
    #expect(draft.quantity == "32.")
    draft.type("32.50", for: .quantity)
    #expect(draft.quantity == "32.50")
  }

  @Test func acceptsACommaAsTheDecimalSeparator() async throws {
    let german = Locale(identifier: "de_DE")
    let draft = await draft([], locale: german)
    draft.odometer.text = "10.400"
    draft.type("32,5", for: .quantity)
    draft.type("1,859", for: .unitPrice)
    let entry = try #require(draft.records().first as? EnergyEntry)
    #expect(entry.odometer == .km(10_400))
    #expect(entry.quantity.value == Decimal(string: "32.5"))
    #expect(entry.unitPrice == Decimal(string: "1.859"))
    #expect(draft.total == "60,42")
  }

  @Test func editingKeepsTheEntryAndItsPlace() async throws {
    let old = Example.fill(car, "2026-12-01", km: 10_400, liters: 30)
    let draft = await draft([old, Example.fill(car, "2026-12-15", km: 10_900, liters: 31)], editing: old)
    #expect(draft.odometer.text == "10400")
    #expect(draft.quantity == "30")
    #expect(draft.calculated == .total)
    draft.type("31", for: .quantity)
    let entry = try #require(draft.records().first as? EnergyEntry)
    #expect(entry.id == old.id)
    #expect(entry.total == Money(3_100, "INR"))
  }

  @Test func anotherCurrencyDropsThePrice() async {
    let draft = await draft([Example.fill(car, "2026-12-01", km: 10_400, liters: 30)])
    draft.type("20", for: .quantity)
    draft.choose(Currency("EUR"))
    #expect(draft.quantity == "20")
    #expect(draft.price.isEmpty)
    #expect(draft.total.isEmpty)
  }

  @Test func theTankShowsHowFullItIs() async {
    let draft = await draft([])
    #expect(draft.level == 0)
    draft.type("20", for: .quantity)
    #expect(draft.level == 0.5)
    draft.type("400", for: .quantity)
    #expect(draft.level == 1)
  }
}

@MainActor
struct OdometerInputTests {
  private func input(_ text: String) async -> OdometerInput {
    let car = Example.car()
    let snapshot = await Example.snapshot(
      VehicleHistory(vehicle: car, energyEntries: [Example.fill(car, "2026-12-01", km: 10_400, liters: 30)]))
    let input = OdometerInput(snapshot, moment: Example.moment("2026-12-24"), format: Format(locale: Example.locale))
    input.text = text
    return input
  }

  @Test func showsTheDistanceSinceTheLastReading() async {
    let input = await input("10850")
    #expect(input.previous == .km(10_400))
    #expect(input.since == 450)
    #expect(input.isReady)
  }

  @Test func aLowerReadingNeedsAnAnswer() async throws {
    let input = await input("120")
    #expect(input.problem?.isLowerThanEarlier == true)
    #expect(!input.isReady)
    #expect(input.replacement(for: UUID()) == nil)

    input.isReplaced = true
    #expect(input.oldFinal == "10400")
    #expect(input.isReady)
    let record = try #require(input.replacement(for: UUID()))
    #expect(record.kind == .replacement(oldFinal: .km(10_400), newStart: .km(0)))
    #expect(record.moment.date < input.moment.date)
  }

  @Test func theOldOdometerCannotEndBeforeItsLastReading() async {
    let input = await input("120")
    input.isReplaced = true
    input.oldFinal = "10000"
    #expect(!input.isReady)
  }

  @Test func canBeLeftEmptyWhereItIsOptional() async {
    let snapshot = await Example.snapshot(VehicleHistory(vehicle: Example.car()))
    let input = OdometerInput(snapshot, moment: Example.moment("2026-12-24"), isRequired: false, format: Format(locale: Example.locale))
    #expect(input.isReady)
    input.text = "abc"
    #expect(!input.isReady)
  }
}

@MainActor
struct VehicleDraftTests {
  private func draft(_ region: String) -> VehicleDraft {
    let locale = Locale(identifier: region)
    return VehicleDraft(region: RegionDefaults(locale: locale), format: Format(locale: locale))
  }

  @Test func startsWithTheUnitsOfTheRegion() {
    let india = draft("en_IN")
    #expect(india.distanceUnit == .kilometers && india.economyUnit == .kmPerLiter && india.currency == "INR")
    let britain = draft("en_GB")
    #expect(britain.distanceUnit == .miles && britain.volumeUnit == .liters && britain.economyUnit == .mpgUK)
    #expect(draft("de_DE").economyUnit == .litersPer100Km)
    #expect(draft("en_US").economyUnit == .mpgUS)
  }

  @Test func needsOnlyAnOdometer() throws {
    let draft = draft("en_IN")
    #expect(draft.vehicle(at: Example.moment("2026-12-24")) == nil)
    draft.odometer = "41,236"
    let vehicle = try #require(draft.vehicle(at: Example.moment("2026-12-24")))
    #expect(vehicle.name == "Red hatchback")
    #expect(vehicle.startingOdometer == .km(41_236))
  }

  @Test func choosingElectricChangesTheUnits() {
    let draft = draft("en_IN")
    draft.choose(.electric)
    #expect(draft.economyUnit == .kmPerKWh)
    #expect(draft.unit(for: .electric) == .kilowattHours)
  }

  @Test func changingUnitsNeverRewritesAStoredReading() throws {
    let vehicle = Example.car()
    let locale = Example.locale
    let draft = VehicleDraft(vehicle, region: RegionDefaults(locale: locale), format: Format(locale: locale))
    draft.distanceUnit = .miles
    #expect(draft.odometer == "10000")
    #expect(draft.vehicle(at: vehicle.startedAt)?.startingOdometer == .km(10_000))
  }
}
