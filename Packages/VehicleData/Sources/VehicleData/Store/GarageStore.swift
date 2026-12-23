import Foundation
import VehicleCore

public struct AttachmentFile: Hashable, Sendable {
  public var file: Data
  public var thumbnail: Data?

  public init(file: Data, thumbnail: Data? = nil) {
    self.file = file
    self.thumbnail = thumbnail
  }
}

/// How the app reads and writes. Screens depend on this and never on the database.
public protocol GarageStore: Sendable {
  /// Every vehicle that is not deleted, archived ones included, oldest first.
  func vehicles() async throws -> [Vehicle]
  /// `nil` when the vehicle does not exist or is deleted.
  func history(of vehicleID: UUID) async throws -> VehicleHistory?
  func histories() async throws -> [VehicleHistory]

  func documents(of vehicleID: UUID) async throws -> [VehicleDocument]
  func recurringPayments() async throws -> [RecurringPayment]
  func paymentRecords(of recurringPaymentID: UUID) async throws -> [PaymentRecord]
  func attachments(of ownerID: UUID) async throws -> [Attachment]
  func file(of attachmentID: UUID) async throws -> AttachmentFile?

  /// Adds or updates records together: either all are saved or none.
  func save(_ records: [any VehicleRecord]) async throws
  func save(_ attachment: Attachment, file: AttachmentFile) async throws

  /// Hides records and their attachments. `restore` brings back exactly what this hid.
  func delete(_ records: [any VehicleRecord]) async throws
  func restore(_ records: [any VehicleRecord]) async throws

  /// Removes what was deleted long ago. Run it once at launch.
  func purgeDeleted() async throws
}
