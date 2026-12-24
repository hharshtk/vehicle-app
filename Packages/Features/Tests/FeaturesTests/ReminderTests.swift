import Foundation
import Testing
import VehicleCore
@testable import Features

/// Stands in for iOS, so the tests show no notification and ask for no permission.
private actor FakeQueue: ReminderQueue {
  let allows: Bool
  private(set) var timesAsked = 0
  private(set) var waiting: [ReminderRequest] = []
  private(set) var postponed: [ReminderRequest] = []

  init(allows: Bool = true) { self.allows = allows }

  func permission() async -> ReminderPermission { timesAsked == 0 ? .notAsked : allows ? .allowed : .denied }

  func askPermission() async -> Bool {
    timesAsked += 1
    return allows
  }

  func replace(with requests: [ReminderRequest], openTopics: Set<String>) async {
    waiting = requests
    postponed.removeAll { !openTopics.contains($0.topic) }
  }

  func postpone(_ request: ReminderRequest, to day: CalendarDate) async { postponed.append(request) }
}

@MainActor
struct ReminderTests {
  private let car = Example.car()
  private let queue = FakeQueue()

  private var insurance: VehicleDocument {
    VehicleDocument(vehicleID: car.id, type: .insurance, provider: "Safe Drive", number: "PN-998877", expiresOn: CalendarDate("2027-01-05"))
  }

  private var cleaner: RecurringPayment {
    RecurringPayment(
      vehicleID: car.id, payee: "Ravi", purpose: "Car cleaning", category: .cleaning, amount: Money(600, "INR"),
      rule: RecurrenceRule(frequency: .monthly, start: CalendarDate("2026-12-24")!, anchorDay: 24))
  }

  private func model(_ records: [any VehicleRecord], on queue: FakeQueue) async throws -> GarageModel {
    let model = try await Example.model([car] + records, notifications: queue)
    await model.reminders.finishUpdate()
    return model
  }

  @Test func nothingIsAskedOrQueuedUntilTheOwnerTurnsThemOn() async throws {
    let model = try await model([insurance], on: queue)
    #expect(await queue.timesAsked == 0)
    #expect(await queue.waiting.isEmpty)

    #expect(await model.turnOnReminders())
    await model.reminders.finishUpdate()
    #expect(await queue.timesAsked == 1)
    // 30 days before has passed.
    #expect(await queue.waiting.map(\.day) == [CalendarDate("2026-12-29"), CalendarDate("2027-01-04")])
  }

  @Test func aRefusalLeavesThemOffAndTheAppWorks() async throws {
    let queue = FakeQueue(allows: false)
    let model = try await model([insurance], on: queue)
    #expect(await model.turnOnReminders() == false)
    await model.reminders.finishUpdate()
    #expect(!model.preferences.remindersOn)
    #expect(model.reminders.permission == .denied)
    #expect(await queue.waiting.isEmpty)
    #expect(model.garage.due.count == 1)
  }

  @Test func aDocumentNumberNeverReachesANotification() async throws {
    let model = try await model([insurance], on: queue)
    await model.turnOnReminders()
    await model.reminders.finishUpdate()
    let waiting = await queue.waiting
    #expect(waiting.first?.title == "Insurance ends in 7 days")
    #expect(waiting.first?.body == "Ruby · 5 January 2027")
    let everything = waiting.map { "\($0) \(ReminderPayload($0).userInfo)" }.joined()
    #expect(!everything.contains("998877"))
  }

  @Test func paidOnTheNotificationAddsTheExpenseAndMovesOn() async throws {
    let model = try await model([cleaner], on: queue)
    await model.turnOnReminders()
    let payment = try #require(model.contents.payments.first)
    let period = try #require(model.garage.due.first?.period)
    let request = ReminderRequest(
      id: "payment", topic: "payment-\(payment.id)-\(period.name)", title: "", body: "", day: Example.today, action: .payment,
      subjectID: payment.id, period: period.name)

    await model.answer(ReminderPayload(request), .paid)
    #expect(model.contents.histories.first?.expenses.map(\.amount) == [Money(600, "INR")])
    #expect(model.garage.due.first?.dueOn == CalendarDate("2027-01-24"))
    #expect(await queue.waiting.first?.day == CalendarDate("2027-01-24"))

    // The same notification on a second device, answered later.
    await model.answer(ReminderPayload(request), .paid)
    #expect(model.contents.histories.first?.expenses.count == 1)
  }

  @Test func aReminderPutOffIsGoneOncePaid() async throws {
    let model = try await model([cleaner], on: queue)
    await model.turnOnReminders()
    let payment = try #require(model.contents.payments.first)
    let period = try #require(model.garage.due.first?.period)
    let request = ReminderRequest(
      id: "payment", topic: "payment-\(payment.id)-\(period.name)", title: "Ravi", body: "", day: Example.today, action: .payment,
      subjectID: payment.id, period: period.name)

    await model.answer(ReminderPayload(request), .tomorrow)
    await model.refresh()
    await model.reminders.finishUpdate()
    #expect(await queue.postponed.map(\.day) == [CalendarDate("2026-12-25")])

    await model.pay(payment, period)
    await model.reminders.finishUpdate()
    #expect(await queue.postponed.isEmpty)
  }

  @Test func deletingEverythingEmptiesTheQueue() async throws {
    let model = try await model([insurance, cleaner], on: queue)
    await model.turnOnReminders()
    await model.reminders.finishUpdate()
    let first = try #require(await queue.waiting.first)
    await model.answer(ReminderPayload(first), .tomorrow)
    #expect(await model.deleteEverything())
    await model.reminders.finishUpdate()
    #expect(await queue.waiting.isEmpty)
    #expect(await queue.postponed.isEmpty)
    #expect(!model.preferences.remindersOn)
  }

  @Test func doneOnTheNotificationOpensTheForm() async throws {
    let plan = ServicePlan(
      vehicleID: car.id, item: .oil, everyMonths: 3, startedOn: CalendarDate("2026-10-01")!, startedAt: .km(10_000))
    let model = try await model([plan], on: queue)
    let request = ReminderRequest(id: "s", topic: "s", title: "", body: "", day: Example.today, action: .service, subjectID: plan.id)
    await model.answer(ReminderPayload(request), .done)
    guard case .done(let opened) = model.opened else { return #expect(Bool(false), "Nothing was opened") }
    #expect(opened.id == plan.id)
  }

  @Test func whatIOSHandsBackIsReadCorrectly() throws {
    let request = ReminderRequest(
      id: "a", topic: "t", title: "Ravi", body: "Ruby", day: Example.today, action: .payment, subjectID: UUID(), period: "2026-12")
    let payload = try #require(ReminderPayload(ReminderPayload(request).userInfo))
    #expect(payload.request(on: Example.today) == request)
    #expect(ReminderPayload(["id": "a"]) == nil)
  }
}
