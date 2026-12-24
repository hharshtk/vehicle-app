import Foundation
import VehicleCore

/// A complete copy of the garage in one JSON file, photos included.
///
/// Every kind of record has its own list, like the tables of a database, so another app can read it as well.
/// Never rename or remove a field: people keep these files for years.
public struct GarageBackup: Sendable {
  public enum ReadError: Error, Equatable { case notABackup, newerVersion }

  public let exportedAt: Date
  public var records: [any VehicleRecord]
  public let files: [UUID: AttachmentFile]

  public var vehicles: [Vehicle] { records.compactMap { $0 as? Vehicle } }
  /// Fill-ups, costs and readings.
  public var entryCount: Int { records.count { $0 is EnergyEntry || $0 is Expense || $0 is OdometerReading } }
  public var documentCount: Int { records.count { $0 is VehicleDocument } }

  fileprivate static let format = "garage-backup"
  fileprivate static let version = 1

  fileprivate struct Header: Codable {
    let format: String
    let version: Int
  }

  fileprivate struct Body: Codable {
    var format = GarageBackup.format
    var version = GarageBackup.version
    let exportedAt: Date
    let vehicles: [Vehicle]
    let odometerReadings: [OdometerReading]
    let energyEntries: [EnergyEntry]
    let expenses: [Expense]
    let serviceItems: [ServiceRecordItem]
    let servicePlans: [ServicePlan]
    let documents: [VehicleDocument]
    let recurringPayments: [RecurringPayment]
    let paymentRecords: [PaymentRecord]
    let customCategories: [CustomCategory]
    let attachments: [Attachment]
    /// Written after the rest, one at a time.
    var files: [File]?
  }

  fileprivate struct File: Codable {
    let attachmentID: UUID
    let file: Data
    let thumbnail: Data?
  }

  public init(_ data: Data) throws {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .custom { decoder in
      let container = try decoder.singleValueContainer()
      let text = try container.decode(String.self)
      guard let date = try? Date(text, strategy: Self.dates) else {
        throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a time: \(text)")
      }
      return date
    }
    guard let header = try? decoder.decode(Header.self, from: data), header.format == Self.format else { throw ReadError.notABackup }
    guard header.version <= Self.version else { throw ReadError.newerVersion }
    guard let body = try? decoder.decode(Body.self, from: data) else { throw ReadError.notABackup }

    exportedAt = body.exportedAt
    records = body.vehicles
    records += body.odometerReadings
    records += body.energyEntries
    records += body.expenses
    records += body.serviceItems
    records += body.servicePlans
    records += body.documents
    records += body.recurringPayments
    records += body.paymentRecords
    records += body.customCategories
    records += body.attachments
    files = Dictionary(
      (body.files ?? []).map { ($0.attachmentID, AttachmentFile(file: $0.file, thumbnail: $0.thumbnail)) }, uniquingKeysWith: { $1 })
  }

  private static let dates = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

  fileprivate static func encoder() -> JSONEncoder {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    encoder.dateEncodingStrategy = .custom { date, encoder in
      // The style cuts off after the millisecond, so half of one makes it round.
      let milliseconds = (date.timeIntervalSince1970 * 1000).rounded()
      var container = encoder.singleValueContainer()
      try container.encode(Date(timeIntervalSince1970: (milliseconds + 0.5) / 1000).formatted(dates))
    }
    return encoder
  }
}

extension GarageBackup.Body {
  init(_ contents: GarageContents, exportedAt: Date) {
    self.exportedAt = exportedAt
    vehicles = contents.vehicles
    odometerReadings = contents.histories.flatMap(\.readings)
    energyEntries = contents.histories.flatMap(\.energyEntries)
    expenses = contents.histories.flatMap(\.expenses)
    serviceItems = contents.histories.flatMap(\.serviceItems)
    servicePlans = contents.histories.flatMap(\.servicePlans)
    documents = contents.documents
    recurringPayments = contents.payments
    paymentRecords = contents.paymentRecords
    customCategories = contents.categories
    attachments = contents.attachments
  }
}

extension GarageStore {
  /// Writes a complete copy to `url`. Photos go one at a time, so they never have to fit in memory together.
  @concurrent
  public func writeBackup(to url: URL, at date: Date = Date()) async throws {
    let contents = try await contents()
    let encoder = GarageBackup.encoder()
    try Data().write(to: url)
    let output = try FileHandle(forWritingTo: url)
    defer { try? output.close() }

    // Opens the object again at its end to add the photos.
    try output.write(contentsOf: encoder.encode(GarageBackup.Body(contents, exportedAt: date)).dropLast())
    try output.write(contentsOf: Data(#","files":["#.utf8))
    var separator = ""
    for attachment in contents.attachments {
      guard let stored = try await file(of: attachment.id) else { continue }
      let file = GarageBackup.File(attachmentID: attachment.id, file: stored.file, thumbnail: stored.thumbnail)
      try output.write(contentsOf: Data(separator.utf8) + encoder.encode(file))
      separator = ","
    }
    try output.write(contentsOf: Data("]}".utf8))
  }

  /// Puts back every record of the backup as it was. Entries that are not in the backup stay.
  public func restore(_ backup: GarageBackup) async throws { try await save(backup.records, files: backup.files) }
}
