import Foundation
import SQLiteData
import VehicleCore

public struct SQLiteGarageStore: GarageStore {
  let database: any DatabaseWriter
  private let now: @Sendable () -> Date

  /// Deleted records are kept this long, then removed for good.
  static let keepDeletedFor: TimeInterval = 30 * 86_400
  /// Files take iCloud space, so they go soon after Undo is no longer offered.
  static let keepDeletedFilesFor: TimeInterval = 60

  init(database: any DatabaseWriter, now: @escaping @Sendable () -> Date) throws {
    self.database = database
    self.now = now
    try Migrations.run(on: database)
  }

  /// Opens the database at `url`, creating or upgrading it if needed. Do not call on the main thread.
  public static func open(at url: URL, now: @escaping @Sendable () -> Date = { Date() }) throws -> SQLiteGarageStore {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    return try SQLiteGarageStore(database: DatabasePool(path: url.path(percentEncoded: false)), now: now)
  }

  /// A database that lives only in memory, for previews, samples and tests.
  public static func inMemory(now: @escaping @Sendable () -> Date = { Date() }) throws -> SQLiteGarageStore {
    try SQLiteGarageStore(database: DatabaseQueue(), now: now)
  }

  // MARK: Reading

  public func vehicles() async throws -> [Vehicle] {
    try await database.read { db in
      try VehicleRow.where { $0.deletedAt.is(nil) }.order { ($0.createdAt, $0.id) }.fetchAll(db).map { try $0.decoded() }
    }
  }

  public func history(of vehicleID: UUID) async throws -> VehicleHistory? {
    try await database.read { db in
      guard let row = try VehicleRow.where({ $0.id.eq(vehicleID) && $0.deletedAt.is(nil) }).fetchOne(db) else { return nil }
      return try Self.history(of: row, db)
    }
  }

  public func histories() async throws -> [VehicleHistory] {
    try await database.read { db in
      try VehicleRow.where { $0.deletedAt.is(nil) }.order { ($0.createdAt, $0.id) }.fetchAll(db)
        .map { try Self.history(of: $0, db) }
    }
  }

  private static func history(of row: VehicleRow, _ db: Database) throws -> VehicleHistory {
    let id = row.id
    let expenses = ExpenseRow.where { $0.vehicleID.eq(id) && $0.deletedAt.is(nil) }
    return VehicleHistory(
      vehicle: try row.decoded(),
      readings: try OdometerReadingRow.where { $0.vehicleID.eq(id) && $0.deletedAt.is(nil) }.order(by: \.date)
        .fetchAll(db).map { try $0.decoded() },
      energyEntries: try EnergyEntryRow.where { $0.vehicleID.eq(id) && $0.deletedAt.is(nil) }.order(by: \.date)
        .fetchAll(db).map { try $0.decoded() },
      expenses: try expenses.order(by: \.date).fetchAll(db).map { try $0.decoded() },
      serviceItems: try ServiceItemRow.where { $0.deletedAt.is(nil) && $0.expenseID.in(expenses.select(\.id)) }
        .order(by: \.createdAt).fetchAll(db).map { try $0.decoded() },
      servicePlans: try ServicePlanRow.where { $0.vehicleID.eq(id) && $0.deletedAt.is(nil) }.order(by: \.createdAt)
        .fetchAll(db).map { try $0.decoded() })
  }

  public func documents(of vehicleID: UUID) async throws -> [VehicleDocument] {
    try await database.read { db in
      try DocumentRow.where { $0.vehicleID.eq(vehicleID) && $0.deletedAt.is(nil) }.order(by: \.createdAt)
        .fetchAll(db).map { try $0.decoded() }
    }
  }

  public func recurringPayments() async throws -> [RecurringPayment] {
    try await database.read { db in
      try RecurringPaymentRow.where { $0.deletedAt.is(nil) }.order(by: \.createdAt).fetchAll(db).map { try $0.decoded() }
    }
  }

  public func paymentRecords(of recurringPaymentID: UUID) async throws -> [PaymentRecord] {
    try await database.read { db in
      try PaymentRecordRow.where { $0.recurringPaymentID.eq(recurringPaymentID) && $0.deletedAt.is(nil) }
        .order(by: \.dueOn).fetchAll(db).map { try $0.decoded() }
    }
  }

  public func attachments(of ownerID: UUID) async throws -> [Attachment] {
    try await database.read { db in
      try AttachmentRow.where { $0.ownerID.eq(ownerID) && $0.deletedAt.is(nil) }.order(by: \.createdAt)
        .fetchAll(db).map { try $0.decoded() }
    }
  }

  public func file(of attachmentID: UUID) async throws -> AttachmentFile? {
    try await database.read { db in
      try AttachmentFileRow.where { $0.attachmentID.eq(attachmentID) }.fetchOne(db)
        .map { AttachmentFile(file: $0.file, thumbnail: $0.thumbnail) }
    }
  }

  // MARK: Writing

  public func save(_ records: [any VehicleRecord]) async throws {
    let now = now()
    try await database.write { db in
      for record in records { try Self.upsert(record, at: now, db) }
    }
  }

  public func save(_ attachment: Attachment, file: AttachmentFile) async throws {
    let now = now()
    try await database.write { db in
      try Self.upsert(attachment, at: now, db)
      let row = AttachmentFileRow(attachmentID: attachment.id, file: file.file, thumbnail: file.thumbnail)
      try AttachmentFileRow.upsert { AttachmentFileRow.Draft(row) }.execute(db)
    }
  }

  private static func upsert(_ record: any VehicleRecord, at now: Date, _ db: Database) throws {
    func write<Model: VehicleRecord, Row: StoredRow>(_ model: Model, as _: Row.Type) throws where Row.Model == Model {
      var model = model
      if model.stamp.isUnsaved { model.stamp.createdAt = now }
      model.stamp.updatedAt = now
      let row = Row(model)
      try Row.upsert { Row.Draft(row) }.execute(db)
    }
    switch record {
    case let model as Vehicle: try write(model, as: VehicleRow.self)
    case let model as OdometerReading: try write(model, as: OdometerReadingRow.self)
    case let model as EnergyEntry: try write(model, as: EnergyEntryRow.self)
    case let model as Expense: try write(model, as: ExpenseRow.self)
    case let model as ServicePlan: try write(model, as: ServicePlanRow.self)
    case let model as ServiceRecordItem: try write(model, as: ServiceItemRow.self)
    case let model as VehicleDocument: try write(model, as: DocumentRow.self)
    case let model as RecurringPayment: try write(model, as: RecurringPaymentRow.self)
    case let model as PaymentRecord: try write(model, as: PaymentRecordRow.self)
    case let model as Attachment: try write(model, as: AttachmentRow.self)
    default: preconditionFailure("No table for \(type(of: record))")
    }
  }

  // MARK: Deleting

  public func delete(_ records: [any VehicleRecord]) async throws {
    let now = now()
    try await database.write { db in
      for record in records {
        let (table, id) = (Self.table(of: record), record.id)
        try #sql(
          """
          UPDATE \(quote: table) SET "deletedAt" = \(bind: now), "updatedAt" = \(bind: now)
          WHERE "id" = \(bind: id) AND "deletedAt" IS NULL
          """
        ).execute(db)
        try #sql(
          """
          UPDATE "attachments" SET "deletedAt" = \(bind: now), "updatedAt" = \(bind: now)
          WHERE "ownerID" = \(bind: id) AND "deletedAt" IS NULL
          """
        ).execute(db)
      }
    }
  }

  public func restore(_ records: [any VehicleRecord]) async throws {
    let now = now()
    try await database.write { db in
      for record in records {
        let (table, id) = (Self.table(of: record), record.id)
        // Only the attachments that went at the same moment come back.
        try #sql(
          """
          UPDATE "attachments" SET "deletedAt" = NULL, "updatedAt" = \(bind: now)
          WHERE "ownerID" = \(bind: id)
          AND "deletedAt" = (SELECT "deletedAt" FROM \(quote: table) WHERE "id" = \(bind: id))
          """
        ).execute(db)
        try #sql(
          #"UPDATE \#(quote: table) SET "deletedAt" = NULL, "updatedAt" = \#(bind: now) WHERE "id" = \#(bind: id)"#
        ).execute(db)
      }
    }
  }

  private static func table(of record: any VehicleRecord) -> String {
    switch record {
    case is Vehicle: VehicleRow.tableName
    case is OdometerReading: OdometerReadingRow.tableName
    case is EnergyEntry: EnergyEntryRow.tableName
    case is Expense: ExpenseRow.tableName
    case is ServicePlan: ServicePlanRow.tableName
    case is ServiceRecordItem: ServiceItemRow.tableName
    case is VehicleDocument: DocumentRow.tableName
    case is RecurringPayment: RecurringPaymentRow.tableName
    case is PaymentRecord: PaymentRecordRow.tableName
    case is Attachment: AttachmentRow.tableName
    default: preconditionFailure("No table for \(type(of: record))")
    }
  }

  public func purgeDeleted() async throws {
    let files: Date? = now().addingTimeInterval(-Self.keepDeletedFilesFor)
    let records: Date? = now().addingTimeInterval(-Self.keepDeletedFor)
    try await database.write { db in
      try AttachmentFileRow
        .where { $0.attachmentID.in(AttachmentRow.where { $0.deletedAt < files }.select(\.id)) }
        .delete().execute(db)

      // Attachments have no foreign key to their owner, so those of a removed vehicle go first.
      // Anything else without an owner is left alone: its owner may still be arriving from iCloud.
      let vehicles = VehicleRow.where { $0.deletedAt < records }.select(\.id)
      try AttachmentRow.where {
        $0.ownerID.in(vehicles)
          || $0.ownerID.in(EnergyEntryRow.where { $0.vehicleID.in(vehicles) }.select(\.id))
          || $0.ownerID.in(ExpenseRow.where { $0.vehicleID.in(vehicles) }.select(\.id))
          || $0.ownerID.in(DocumentRow.where { $0.vehicleID.in(vehicles) }.select(\.id))
      }.delete().execute(db)

      try AttachmentRow.where { $0.deletedAt < records }.delete().execute(db)
      try PaymentRecordRow.where { $0.deletedAt < records }.delete().execute(db)
      try RecurringPaymentRow.where { $0.deletedAt < records }.delete().execute(db)
      try DocumentRow.where { $0.deletedAt < records }.delete().execute(db)
      try ServiceItemRow.where { $0.deletedAt < records }.delete().execute(db)
      try ServicePlanRow.where { $0.deletedAt < records }.delete().execute(db)
      try ExpenseRow.where { $0.deletedAt < records }.delete().execute(db)
      try EnergyEntryRow.where { $0.deletedAt < records }.delete().execute(db)
      try OdometerReadingRow.where { $0.deletedAt < records }.delete().execute(db)
      try VehicleRow.where { $0.deletedAt < records }.delete().execute(db)
    }
  }
}
