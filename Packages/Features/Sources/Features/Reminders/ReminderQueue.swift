import Foundation
import UserNotifications
import VehicleCore

enum ReminderPermission: Sendable { case notAsked, allowed, denied }

/// Where reminders wait until their day. Tests replace it.
protocol ReminderQueue: Sendable {
  func permission() async -> ReminderPermission
  /// Shows the system's question the first time.
  func askPermission() async -> Bool
  /// Swaps every waiting reminder for these. One that was put off until tomorrow, or that is still on the lock screen,
  /// stays while its topic is open.
  func replace(with requests: [ReminderRequest], openTopics: Set<String>) async
  func postpone(_ request: ReminderRequest, to day: CalendarDate) async
}

struct SystemReminderQueue: ReminderQueue {
  static let postponed = "again-"

  private var center: UNUserNotificationCenter { .current() }

  func permission() async -> ReminderPermission {
    switch await center.notificationSettings().authorizationStatus {
    case .notDetermined: .notAsked
    case .denied: .denied
    default: .allowed
    }
  }

  func askPermission() async -> Bool { (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false }

  func replace(with requests: [ReminderRequest], openTopics: Set<String>) async {
    func isOpen(_ request: UNNotificationRequest) -> Bool {
      ReminderPayload(request.content.userInfo).map { openTopics.contains($0.topic) } ?? false
    }
    let wanted = Set(requests.map(\.id))
    let waiting = await center.pendingNotificationRequests()
    center.removePendingNotificationRequests(
      withIdentifiers: waiting.filter { $0.identifier.hasPrefix(Self.postponed) ? !isOpen($0) : !wanted.contains($0.identifier) }.map(\.identifier))
    let shown = await center.deliveredNotifications().map(\.request)
    center.removeDeliveredNotifications(withIdentifiers: shown.filter { !isOpen($0) }.map(\.identifier))
    // Adding one with a known identifier replaces it.
    for request in requests { await add(request, id: request.id, on: request.day) }
  }

  func postpone(_ request: ReminderRequest, to day: CalendarDate) async { await add(request, id: Self.postponed + request.id, on: day) }

  private func add(_ request: ReminderRequest, id: String, on day: CalendarDate) async {
    let content = UNMutableNotificationContent()
    content.title = request.title
    content.body = request.body
    content.sound = .default
    content.categoryIdentifier = request.action.rawValue
    content.userInfo = ReminderPayload(request).userInfo
    // No time zone, so it is 9:00 wherever the phone is that day.
    let time = DateComponents(year: day.year, month: day.month, day: day.day, hour: ReminderPlanner.hour)
    try? await center.add(
      UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: time, repeats: false)))
  }
}

/// What a notification carries, to know what it was about when it is answered.
struct ReminderPayload: Sendable {
  let id: String
  let topic: String
  let title: String
  let body: String
  let action: ReminderRequest.Action
  let subjectID: UUID
  let period: String?

  init(_ request: ReminderRequest) {
    (id, topic, title, body, action) = (request.id, request.topic, request.title, request.body, request.action)
    (subjectID, period) = (request.subjectID, request.period)
  }

  init?(_ info: [AnyHashable: Any]) {
    guard let id = info["id"] as? String, let topic = info["topic"] as? String, let title = info["title"] as? String,
      let body = info["body"] as? String, let action = (info["action"] as? String).flatMap(ReminderRequest.Action.init(rawValue:)),
      let subject = (info["subject"] as? String).flatMap(UUID.init(uuidString:))
    else { return nil }
    (self.id, self.topic, self.title, self.body, self.action, subjectID) = (id, topic, title, body, action, subject)
    period = info["period"] as? String
  }

  var userInfo: [String: String] {
    var info = ["id": id, "topic": topic, "title": title, "body": body, "action": action.rawValue, "subject": subjectID.uuidString]
    info["period"] = period
    return info
  }

  func request(on day: CalendarDate) -> ReminderRequest {
    ReminderRequest(id: id, topic: topic, title: title, body: body, day: day, action: action, subjectID: subjectID, period: period)
  }
}
