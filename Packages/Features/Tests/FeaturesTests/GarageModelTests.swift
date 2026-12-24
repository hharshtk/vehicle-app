import Foundation
import Testing
import VehicleCore
@testable import Features

@MainActor
struct GarageModelTests {
  private let car = Example.car()

  private func cleaner(_ vehicle: UUID?) -> RecurringPayment {
    RecurringPayment(
      vehicleID: vehicle, payee: "Ravi", category: .cleaning, amount: Money(600, "INR"),
      rule: RecurrenceRule(frequency: .monthly, start: CalendarDate("2026-12-31")!, anchorDay: 31))
  }

  @Test func undoAfterPayingPutsEverythingBack() async throws {
    let payment = cleaner(car.id)
    let model = try await Example.model([car, payment])
    let period = try #require(model.garage.due.first?.period)
    await model.pay(payment, period)
    #expect(model.garage.vehicles[0].log.count == 1)
    #expect(model.garage.due.first?.dueOn == CalendarDate("2027-01-31"))

    let notice = try #require(model.notice)
    #expect(notice.text == "Ravi paid")
    await model.undo(notice)
    #expect(model.garage.vehicles[0].log.isEmpty)
    #expect(model.garage.due.first?.dueOn == CalendarDate("2026-12-31"))
    #expect(model.notice == nil)
  }

  @Test func undoKeepsAnAmountThatWasChangedBefore() async throws {
    let payment = cleaner(car.id)
    let model = try await Example.model([car, payment])
    let usual = try #require(model.garage.due.first?.period)
    await model.save([payment.change(usual, to: Money(450, "INR"))])
    let changed = try #require(model.garage.due.first?.period)
    #expect(changed.amount == Money(450, "INR"))

    await model.pay(payment, changed)
    await model.undo(try #require(model.notice))
    #expect(model.garage.due.first?.period == changed)
  }

  @Test func payingAgainAfterUndoWorks() async throws {
    let payment = cleaner(car.id)
    let model = try await Example.model([car, payment])
    let period = try #require(model.garage.due.first?.period)
    await model.pay(payment, period)
    await model.undo(try #require(model.notice))
    await model.pay(payment, period)
    #expect(model.garage.vehicles[0].log.count == 1)
    #expect(model.records(of: payment).map(\.status) == [.paid])
  }

  @Test func skippingSpendsNothing() async throws {
    let payment = cleaner(car.id)
    let model = try await Example.model([car, payment])
    await model.skip(payment, try #require(model.garage.due.first?.period))
    #expect(model.garage.vehicles[0].log.isEmpty)
    #expect(model.garage.due.first?.dueOn == CalendarDate("2027-01-31"))
  }

  @Test func deletingAnEntryCanBeUndone() async throws {
    let fills = [
      Example.fill(car, "2026-12-01", km: 10_400, liters: 30), Example.fill(car, "2026-12-15", km: 10_850, liters: 30),
    ]
    let model = try await Example.model([car] + fills)
    #expect(model.current?.analysis.mileage.latest?.economy?.value(in: .kmPerLiter) == 15)
    await model.delete([fills[1]], notice: "Fill-up deleted")
    #expect(model.current?.log.count == 1)
    #expect(model.current?.analysis.mileage.latest == nil)
    await model.undo(try #require(model.notice))
    #expect(model.current?.analysis.mileage.latest?.economy?.value(in: .kmPerLiter) == 15)
  }

  @Test func anArchivedVehicleLeavesTheGarageAndComesBack() async throws {
    let document = VehicleDocument(vehicleID: car.id, type: .insurance, expiresOn: CalendarDate("2027-01-05"))
    let model = try await Example.model([car, document])
    await model.setArchived(car, true)
    #expect(model.vehicles.isEmpty)
    #expect(model.garage.due.isEmpty)
    #expect(model.garage.archived.count == 1)
    await model.undo(try #require(model.notice))
    #expect(model.vehicles.count == 1)
    #expect(model.garage.due.count == 1)
  }

  @Test func deletingAVehicleTakesItsPapersAlongAndUndoBringsThemBack() async throws {
    let document = VehicleDocument(vehicleID: car.id, type: .insurance, expiresOn: CalendarDate("2027-01-05"))
    let fill = Example.fill(car, "2026-12-01", km: 10_400, liters: 30)
    let model = try await Example.model([car, document, fill, cleaner(car.id)])
    await model.delete([car], notice: "Ruby deleted")
    #expect(model.vehicles.isEmpty)
    #expect(model.garage.due.isEmpty)
    await model.undo(try #require(model.notice))
    #expect(model.current?.log.count == 1)
    #expect(model.garage.due.count == 2)
  }

  @Test func aGarageThatDoesNotOpenSaysSoAndCanBeTriedAgain() async throws {
    let attempts = Attempts()
    let model = GarageModel(context: Example.context(), preferences: Example.preferences(), notifications: SilentQueue()) {
      if await attempts.next() == 1 { throw CocoaError(.fileReadCorruptFile) }
      return try await Example.store([Example.car()])
    }
    await model.start()
    #expect(model.phase == .failed)
    await model.start()
    #expect(model.phase == .ready)
    #expect(model.vehicles.count == 1)
  }
}

private actor Attempts {
  private var count = 0
  func next() -> Int {
    count += 1
    return count
  }
}
