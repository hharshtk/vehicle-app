import BackgroundTasks
import Foundation
import Observation
import UserNotifications
import VehicleCore

/// Keeps the queue of notifications in step with what is due, and answers their buttons.
@MainActor @Observable
final class ReminderCenter {
  /// Must match the identifier in Info.plist.
  nonisolated static var refreshTask: String { "\(Bundle.main.bundleIdentifier ?? "app").reminders" }

  private(set) var permission = ReminderPermission.notAsked
  @ObservationIgnored private let queue: any ReminderQueue
  @ObservationIgnored private var refill: Task<Void, Never>?

  init(queue: any ReminderQueue) { self.queue = queue }

  func checkPermission() async { permission = await queue.permission() }

  /// Asks iOS the first time. Returns whether reminders can be shown.
  func ask() async -> Bool {
    let isAllowed = await queue.askPermission()
    permission = isAllowed ? .allowed : .denied
    return isAllowed
  }

  /// Queues the nearest reminders. Quick changes one after another lead to one refill.
  func update(_ garage: GarageSnapshot, _ contents: ReminderContents, _ preferences: Preferences, _ context: AppContext, _ format: Format) {
    refill?.cancel()
    let isOn = preferences.remindersOn
    let requests = isOn ? Self.requests(garage, contents, preferences.reminders, context.moment, format) : []
    let open =
      isOn
      ? ReminderPlanner.openTopics(
        due: garage.due, payments: contents.payments, records: contents.records, loans: garage.vehicles.flatMap(\.loans), today: context.today)
      : []
    refill = Task {
      guard !Task.isCancelled else { return }
      await queue.replace(with: requests, openTopics: open)
    }
  }

  func finishUpdate() async { await refill?.value }

  static func requests(
    _ garage: GarageSnapshot, _ contents: ReminderContents, _ settings: ReminderSettings, _ now: Moment, _ format: Format
  ) -> [ReminderRequest] {
    let names = Dictionary(garage.vehicles.map { ($0.id, $0.vehicle.name) }, uniquingKeysWith: { first, _ in first })
    // Payments of archived vehicles do not remind anyone.
    let payments = contents.payments.filter { $0.vehicleID.map { names[$0] != nil } ?? true }
    return ReminderPlanner.plan(
      due: garage.due, payments: payments, records: contents.records, loans: garage.vehicles.flatMap(\.loans), now: now, settings: settings)
      .map { ReminderRequest($0, vehicle: $0.vehicleID.flatMap { names[$0] }, format: format) }
  }

  func postpone(_ payload: ReminderPayload, today: CalendarDate) async {
    let tomorrow = today.adding(days: 1)
    await queue.postpone(payload.request(on: tomorrow), to: tomorrow)
  }

  /// Lets iOS wake the app about once a day, so the queue never runs dry.
  nonisolated static func scheduleBackgroundRefresh(after now: Date) {
    let request = BGAppRefreshTaskRequest(identifier: refreshTask)
    request.earliestBeginDate = now.addingTimeInterval(20 * 3600)
    try? BGTaskScheduler.shared.submit(request)
  }
}

struct ReminderContents: Sendable {
  let payments: [RecurringPayment]
  let records: [PaymentRecord]
}

/// Receives answers to notifications, also when the app was not running.
final class NotificationResponder: NSObject, UNUserNotificationCenterDelegate {
  enum Button: String { case paid, done, tomorrow }

  private let answer: @MainActor @Sendable (ReminderPayload, Button?) async -> Void

  init(answer: @escaping @MainActor @Sendable (ReminderPayload, Button?) async -> Void) {
    self.answer = answer
    super.init()
  }

  func register() {
    let center = UNUserNotificationCenter.current()
    center.delegate = self
    let paid = UNNotificationAction(identifier: Button.paid.rawValue, title: String(localized: "Mark as paid"))
    // Opens the app: the reading and the cost are worth a few seconds.
    let done = UNNotificationAction(identifier: Button.done.rawValue, title: String(localized: "Mark as done"), options: .foreground)
    let tomorrow = UNNotificationAction(identifier: Button.tomorrow.rawValue, title: String(localized: "Remind me tomorrow"))
    center.setNotificationCategories([
      UNNotificationCategory(identifier: ReminderRequest.Action.payment.rawValue, actions: [paid, tomorrow], intentIdentifiers: []),
      UNNotificationCategory(identifier: ReminderRequest.Action.service.rawValue, actions: [done, tomorrow], intentIdentifiers: []),
      UNNotificationCategory(identifier: ReminderRequest.Action.document.rawValue, actions: [tomorrow], intentIdentifiers: []),
      UNNotificationCategory(identifier: ReminderRequest.Action.loan.rawValue, actions: [tomorrow], intentIdentifiers: []),
    ])
  }

  func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
    -> UNNotificationPresentationOptions
  { [.banner, .list, .sound] }

  /// Not the `async` version of this method: that one finishes on another thread, and then iOS ends the app.
  func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let payload = ReminderPayload(response.notification.request.content.userInfo)
    let button = Button(rawValue: response.actionIdentifier)
    nonisolated(unsafe) let finish = completionHandler  // Called once, on the main thread.
    Task { @MainActor [answer] in
      if let payload { await answer(payload, button) }
      finish()
    }
  }
}
