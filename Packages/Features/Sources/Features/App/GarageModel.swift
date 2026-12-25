import DesignSystem
import Foundation
import Observation
import OSLog
import SwiftUI
import VehicleCore
import VehicleData

/// The app's state. Screens read from it and send every change through it.
@MainActor @Observable
public final class GarageModel {
  enum Phase: Equatable { case loading, ready, failed }

  /// A short message at the bottom, with Undo when there is something to take back.
  struct Notice: Identifiable, Equatable {
    let id = UUID()
    let text: String
    var undo: (@MainActor () async -> Void)?

    static func == (a: Notice, b: Notice) -> Bool { a.id == b.id }
  }

  enum Destination { case due, done(ServicePlan) }

  private(set) var phase = Phase.loading
  private(set) var contents = GarageContents()
  private(set) var garage = GarageSnapshot()
  private(set) var notice: Notice?
  private(set) var haptic: HapticEvent?
  /// Goes up with every load, so screens know when to work something out again.
  private(set) var revision = 0
  /// Where a tapped notification leads. The tabs open it and set it back to `nil`.
  var opened: Destination?
  /// Shown as an alert when something could not be saved.
  var saveFailed = false

  let context: AppContext
  let preferences: Preferences
  let format: Format
  let reminders: ReminderCenter
  let lights = StageLights()
  /// The map and the location. Used only while a screen with the map is open.
  let stations: StationServices

  @ObservationIgnored private let openStore: @Sendable () async throws -> any GarageStore
  @ObservationIgnored private var store: (any GarageStore)?
  @ObservationIgnored private var starting: Task<Void, Never>?
  /// iOS keeps only a weak reference to it.
  @ObservationIgnored var notificationResponder: NotificationResponder?
  @ObservationIgnored private var loadCount = 0
  @ObservationIgnored private let log = Logger(subsystem: "garage", category: "model")

  init(
    context: AppContext = AppContext(), preferences: Preferences = Preferences(), notifications: any ReminderQueue = SystemReminderQueue(),
    stations: StationServices = .apple,
    openStore: @escaping @Sendable () async throws -> any GarageStore
  ) {
    reminders = ReminderCenter(queue: notifications)
    self.context = context
    self.preferences = preferences
    self.openStore = openStore
    self.stations = stations
    format = Format(locale: context.locale)
  }

  // MARK: Loading

  /// A notification can start the app without a screen, so this may be called from two places at once.
  func start() async {
    guard store == nil else { return }
    let task = starting ?? Task { await open() }
    starting = task
    await task.value
    starting = nil
  }

  private func open() async {
    phase = .loading
    do {
      let store = try await openStore()
      self.store = store
      try await load()
      phase = .ready
      await reminders.checkPermission()
      try await store.purgeDeleted()
    } catch {
      log.error("Could not open the garage: \(error)")
      store = nil
      phase = .failed
    }
  }

  /// Also runs when the app comes back, because the day may have changed.
  func refresh() async {
    guard store != nil else { return }
    await reminders.checkPermission()
    do { try await load() } catch { log.error("Could not reload: \(error)") }
  }

  private func load() async throws {
    guard let store else { return }
    loadCount += 1
    let number = loadCount
    let contents = try await store.contents()
    let garage = await GarageSnapshot.make(contents, today: context.today, timeZone: context.timeZone())
    guard number == loadCount else { return }  // A newer load has started.
    self.contents = contents
    self.garage = garage
    revision += 1
    updateReminders()
  }

  // MARK: Reminders

  /// Fills the queue again. Runs after every change, because a new reading moves the estimated dates too.
  func updateReminders() {
    let contents = ReminderContents(payments: contents.payments, records: contents.paymentRecords)
    reminders.update(garage, contents, preferences, context, format)
  }

  /// iOS asks for permission here and nowhere else.
  @discardableResult
  func turnOnReminders() async -> Bool {
    preferences.remindersOn = await reminders.ask()
    updateReminders()
    return preferences.remindersOn
  }

  func turnOffReminders() {
    preferences.remindersOn = false
    updateReminders()
  }

  /// Runs about once a day while the app is closed.
  public func refreshInBackground() async {
    if store == nil { await start() } else { await refresh() }
    await reminders.finishUpdate()
  }

  func answer(_ payload: ReminderPayload, _ button: NotificationResponder.Button?) async {
    await start()
    switch button {
    case .tomorrow: await reminders.postpone(payload, today: context.today)
    case .paid:
      // It may have been paid in the app in the meantime.
      guard let payment = payment(payload.subjectID),
        let period = payment.openPeriods(contents.paymentRecords, through: context.today.adding(days: 31)).first(where: { $0.name == payload.period })
      else { return }
      await pay(payment, period)
      await reminders.finishUpdate()
    case .done: opened = plan(payload.subjectID).map { .done($0) }
    case nil: opened = .due
    }
  }

  // MARK: Reading

  var vehicles: [VehicleSnapshot] { garage.vehicles }

  /// The vehicle on stage, which new entries start with.
  var current: VehicleSnapshot? {
    vehicles.first { $0.id == preferences.vehicleOnStage } ?? vehicles.first
  }

  func vehicle(_ id: UUID?) -> VehicleSnapshot? { (garage.vehicles + garage.archived).first { $0.id == id } }

  func attachments(of ownerID: UUID) -> [Attachment] { contents.attachments.filter { $0.ownerID == ownerID } }

  func file(of attachment: Attachment) async -> AttachmentFile? { try? await store?.file(of: attachment.id) }

  func style(_ item: LogItem) -> CategoryStyle {
    if case .energy(let entry) = item { return .energy(entry.source) }
    return style(item.kind)
  }

  func style(_ kind: EntryKind) -> CategoryStyle {
    switch kind {
    case .energy: current?.vehicle.primaryEnergy == .electric ? .charge : .fuel
    case .reading: .odometer
    case .expense(.custom(let id)):
      contents.categories.first { $0.id == id }.map { .custom($0.name, symbol: $0.symbol) } ?? .expense(.custom(id))
    case .expense(let category): .expense(category)
    }
  }

  // MARK: Changing

  /// Saves records together, then updates every screen.
  ///
  /// - Parameters:
  ///   - undo: Offered for 5 seconds next to the notice.
  ///   - onStage: The vehicle these records are for is on screen behind the sheet. It answers with its headlights, and
  ///     only VoiceOver gets the words.
  ///   - sheet: Closed as soon as the records are stored. The screen behind it updates once it can be seen, so the
  ///     change is not missed.
  /// - Returns: `false` when nothing was saved. An alert says so.
  @discardableResult
  func save(
    _ records: [any VehicleRecord], photo: PhotoChange? = nil, notice text: String? = nil, haptic: Haptic? = nil,
    undo: (@MainActor () async -> Void)? = nil, onStage: Bool = false, closing sheet: DismissAction? = nil
  ) async -> Bool {
    await change { store in
      try await store.save(records)
      try await photo?.apply(to: store)
    } then: {
      if let haptic, !onStage { self.haptic = HapticEvent(haptic) }
      if let sheet {
        sheet()
        try? await Task.sleep(for: .seconds(Motion.move.duration))
      }
      if onStage {
        lights.flash()
        if let haptic { self.haptic = HapticEvent(haptic) }
        if let text { announce(text) }
      } else if let text {
        show(Notice(text: text, undo: undo))
      }
    }
  }

  func delete(_ records: [any VehicleRecord], notice text: String) async {
    await change { try await $0.delete(records) } then: {
      show(Notice(text: text) { await self.change { try await $0.restore(records) } })
    }
  }

  /// Takes back records that were just added, and puts back what they replaced.
  func takeBack(_ added: [any VehicleRecord], restoring earlier: [any VehicleRecord] = []) async {
    await change { store in
      try await store.delete(added)
      if !earlier.isEmpty { try await store.save(earlier) }
    }
  }

  func undo(_ notice: Notice) async {
    dismissNotice()
    await notice.undo?()
  }

  func deleteEverything() async -> Bool {
    let done = await change { try await $0.deleteEverything() }
    if done { preferences.reset() }
    return done
  }

  @discardableResult
  private func change(
    _ work: @Sendable (any GarageStore) async throws -> Void, then finish: () async -> Void = {}
  ) async -> Bool {
    guard let store else { return false }
    do {
      try await work(store)
      await finish()
      try await load()
      return true
    } catch {
      log.error("Could not save: \(error)")
      haptic = HapticEvent(.warning)
      saveFailed = true
      return false
    }
  }

  // MARK: Notices

  func show(_ notice: Notice) {
    self.notice = notice
    announce(notice.text)
    Task {
      try? await Task.sleep(for: .seconds(5))
      if self.notice == notice { dismissNotice() }
    }
  }

  func dismissNotice() { notice = nil }

  private func announce(_ text: String) { AccessibilityNotification.Announcement(text).post() }
}
