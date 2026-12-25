import Foundation
import Observation
import VehicleCore

/// Choices that belong to this phone and do not sync.
@MainActor @Observable
public final class Preferences {
  @ObservationIgnored private let defaults: UserDefaults

  public init(_ defaults: UserDefaults = .standard) {
    self.defaults = defaults
    haptics = defaults.object(forKey: Key.haptics) as? Bool ?? true
    lockDocuments = defaults.bool(forKey: Key.lockDocuments)
    remindersOn = defaults.bool(forKey: Key.remindersOn)
    hidReminderOffer = defaults.bool(forKey: Key.hidReminderOffer)
    reminders = defaults.data(forKey: Key.reminders).flatMap { try? JSONDecoder().decode(ReminderSettings.self, from: $0) } ?? ReminderSettings()
    lastBackup = defaults.object(forKey: Key.lastBackup) as? Date
    vehicleOnStage = defaults.string(forKey: Key.vehicleOnStage).flatMap { UUID(uuidString: $0) }
    vehiclesWithoutLoan = Set((defaults.stringArray(forKey: Key.vehiclesWithoutLoan) ?? []).compactMap(UUID.init(uuidString:)))
  }

  var haptics: Bool { didSet { defaults.set(haptics, forKey: Key.haptics) } }
  var lockDocuments: Bool { didSet { defaults.set(lockDocuments, forKey: Key.lockDocuments) } }

  /// Off until the owner turns reminders on and iOS allows them.
  var remindersOn: Bool { didSet { defaults.set(remindersOn, forKey: Key.remindersOn) } }
  /// "Not now" on the offer in Due. Settings still has the switch.
  var hidReminderOffer: Bool { didSet { defaults.set(hidReminderOffer, forKey: Key.hidReminderOffer) } }
  var reminders: ReminderSettings {
    didSet { defaults.set(try? JSONEncoder().encode(reminders), forKey: Key.reminders) }
  }

  /// When the owner last saved a backup.
  var lastBackup: Date? { didSet { defaults.set(lastBackup, forKey: Key.lastBackup) } }

  var vehicleOnStage: UUID? {
    didSet { defaults.set(vehicleOnStage?.uuidString, forKey: Key.vehicleOnStage) }
  }

  /// Garage no longer offers to add a loan to these. The Add button still does.
  var vehiclesWithoutLoan: Set<UUID> {
    didSet { defaults.set(vehiclesWithoutLoan.map(\.uuidString), forKey: Key.vehiclesWithoutLoan) }
  }

  func reset() {
    for key in Key.all { defaults.removeObject(forKey: key) }
    (haptics, lockDocuments, remindersOn, hidReminderOffer) = (true, false, false, false)
    reminders = ReminderSettings()
    lastBackup = nil
    vehicleOnStage = nil
    vehiclesWithoutLoan = []
  }

  private enum Key {
    static let haptics = "haptics"
    static let lockDocuments = "lockDocuments"
    static let remindersOn = "remindersOn"
    static let hidReminderOffer = "hidReminderOffer"
    static let reminders = "reminders"
    static let lastBackup = "lastBackup"
    static let vehicleOnStage = "vehicleOnStage"
    static let vehiclesWithoutLoan = "vehiclesWithoutLoan"
    static let all = [haptics, lockDocuments, remindersOn, hidReminderOffer, reminders, lastBackup, vehicleOnStage, vehiclesWithoutLoan]
  }
}
