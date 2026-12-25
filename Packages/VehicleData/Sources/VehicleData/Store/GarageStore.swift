import Foundation
import VehicleCore

public struct AttachmentFile: Hashable, Codable, Sendable {
  public var file: Data
  public var thumbnail: Data?

  public init(file: Data, thumbnail: Data? = nil) {
    self.file = file
    self.thumbnail = thumbnail
  }
}

/// Everything that is not deleted, read in one go so it always fits together.
///
/// Photos and PDFs are listed without their bytes. Ask for those one at a time.
public struct GarageContents: Sendable {
  /// Archived vehicles included, oldest first.
  public var histories: [VehicleHistory]
  public var documents: [VehicleDocument]
  public var payments: [RecurringPayment]
  public var paymentRecords: [PaymentRecord]
  public var loans: [Loan]
  public var loanEntries: [LoanEntry]
  public var categories: [CustomCategory]
  public var attachments: [Attachment]

  public init(
    histories: [VehicleHistory] = [], documents: [VehicleDocument] = [], payments: [RecurringPayment] = [],
    paymentRecords: [PaymentRecord] = [], loans: [Loan] = [], loanEntries: [LoanEntry] = [], categories: [CustomCategory] = [], attachments: [Attachment] = []
  ) {
    self.histories = histories
    self.documents = documents
    self.payments = payments
    self.paymentRecords = paymentRecords
    self.loans = loans
    self.loanEntries = loanEntries
    self.categories = categories
    self.attachments = attachments
  }

  public var vehicles: [Vehicle] { histories.map(\.vehicle) }
}

/// How the app reads and writes. Screens depend on this and never on the database.
public protocol GarageStore: Sendable {
  func contents() async throws -> GarageContents
  func file(of attachmentID: UUID) async throws -> AttachmentFile?

  /// Adds or updates records together, in any order: either all are saved or none.
  ///
  /// - Parameter files: Photos and PDFs by the ID of their attachment.
  func save(_ records: [any VehicleRecord], files: [UUID: AttachmentFile]) async throws

  /// Hides records and their attachments. `restore` brings back exactly what this hid.
  func delete(_ records: [any VehicleRecord]) async throws
  func restore(_ records: [any VehicleRecord]) async throws

  /// Removes what was deleted long ago. Run it once at launch.
  func purgeDeleted() async throws
  /// Removes everything at once, with no way back.
  func deleteEverything() async throws
}

extension GarageStore {
  public func save(_ records: [any VehicleRecord]) async throws { try await save(records, files: [:]) }

  public func save(_ attachment: Attachment, file: AttachmentFile) async throws {
    try await save([attachment], files: [attachment.id: file])
  }
}
