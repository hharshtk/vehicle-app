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

  public func contents() async throws -> GarageContents {
    try await database.read { db in
      let vehicles = try VehicleRow.where { $0.deletedAt.is(nil) }.order { ($0.createdAt, $0.id) }.fetchAll(db)
        .map { try $0.decoded() }
      let readings = try OdometerReadingRow.where { $0.deletedAt.is(nil) }.order(by: \.date).fetchAll(db)
        .map { try $0.decoded() }
      let entries = try EnergyEntryRow.where { $0.deletedAt.is(nil) }.order(by: \.date).fetchAll(db).map { try $0.decoded() }
      let expenses = try ExpenseRow.where { $0.deletedAt.is(nil) }.order(by: \.date).fetchAll(db).map { try $0.decoded() }
      let items = try ServiceItemRow.where { $0.deletedAt.is(nil) }.order(by: \.createdAt).fetchAll(db)
        .map { try $0.decoded() }
      let plans = try ServicePlanRow.where { $0.deletedAt.is(nil) }.order(by: \.createdAt).fetchAll(db)
        .map { try $0.decoded() }

      let readingsOf = Dictionary(grouping: readings, by: \.vehicleID)
      let entriesOf = Dictionary(grouping: entries, by: \.vehicleID)
      let expensesOf = Dictionary(grouping: expenses, by: \.vehicleID)
      let itemsOf = Dictionary(grouping: items, by: \.expenseID)
      let plansOf = Dictionary(grouping: plans, by: \.vehicleID)
      let histories = vehicles.map { vehicle in
        let expenses = expensesOf[vehicle.id] ?? []
        return VehicleHistory(
          vehicle: vehicle, readings: readingsOf[vehicle.id] ?? [], energyEntries: entriesOf[vehicle.id] ?? [],
          expenses: expenses, serviceItems: expenses.flatMap { itemsOf[$0.id] ?? [] }, servicePlans: plansOf[vehicle.id] ?? [])
      }

      // Records of a deleted vehicle are not deleted themselves, so leave them out here.
      let known = Set(vehicles.map(\.id))
      let payments = try RecurringPaymentRow.where { $0.deletedAt.is(nil) }.order(by: \.createdAt).fetchAll(db)
        .map { try $0.decoded() }.filter { $0.vehicleID.map(known.contains) ?? true }
      let paymentIDs = Set(payments.map(\.id))
      let loans = try LoanRow.where { $0.deletedAt.is(nil) }.order(by: \.createdAt).fetchAll(db)
        .map { try $0.decoded() }.filter { known.contains($0.vehicleID) }
      let loanIDs = Set(loans.map(\.id))
      return GarageContents(
        histories: histories,
        documents: try DocumentRow.where { $0.deletedAt.is(nil) }.order(by: \.createdAt).fetchAll(db)
          .map { try $0.decoded() }.filter { known.contains($0.vehicleID) },
        payments: payments,
        paymentRecords: try PaymentRecordRow.where { $0.deletedAt.is(nil) }.order(by: \.dueOn).fetchAll(db)
          .map { try $0.decoded() }.filter { paymentIDs.contains($0.recurringPaymentID) },
        loans: loans,
        loanEntries: try LoanEntryRow.where { $0.deletedAt.is(nil) }.order(by: \.paidOn).fetchAll(db)
          .map { try $0.decoded() }.filter { loanIDs.contains($0.loanID) },
        categories: try CustomCategoryRow.where { $0.deletedAt.is(nil) }.order(by: \.name).fetchAll(db)
          .map { try $0.decoded() },
        attachments: try AttachmentRow.where { $0.deletedAt.is(nil) }.order(by: \.createdAt).fetchAll(db)
          .map { try $0.decoded() })
    }
  }

  public func file(of attachmentID: UUID) async throws -> AttachmentFile? {
    try await database.read { db in
      try AttachmentFileRow.where { $0.attachmentID.eq(attachmentID) }.fetchOne(db)
        .map { AttachmentFile(file: $0.file, thumbnail: $0.thumbnail) }
    }
  }

  // MARK: Writing

  public func save(_ records: [any VehicleRecord], files: [UUID: AttachmentFile]) async throws {
    let now = now()
    try await database.write { db in
      // Checks the links between records at the end, so they may come in any order.
      try #sql("PRAGMA defer_foreign_keys = ON").execute(db)
      for record in records { try Self.upsert(record, at: now, db) }
      for (attachmentID, file) in files {
        let row = AttachmentFileRow(attachmentID: attachmentID, file: file.file, thumbnail: file.thumbnail)
        try AttachmentFileRow.upsert { AttachmentFileRow.Draft(row) }.execute(db)
      }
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
    case let model as CustomCategory: try write(model, as: CustomCategoryRow.self)
    case let model as ServicePlan: try write(model, as: ServicePlanRow.self)
    case let model as ServiceRecordItem: try write(model, as: ServiceItemRow.self)
    case let model as VehicleDocument: try write(model, as: DocumentRow.self)
    case let model as RecurringPayment: try write(model, as: RecurringPaymentRow.self)
    case let model as PaymentRecord: try write(model, as: PaymentRecordRow.self)
    case let model as Loan: try write(model, as: LoanRow.self)
    case let model as LoanEntry: try write(model, as: LoanEntryRow.self)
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
    case is CustomCategory: CustomCategoryRow.tableName
    case is ServicePlan: ServicePlanRow.tableName
    case is ServiceRecordItem: ServiceItemRow.tableName
    case is VehicleDocument: DocumentRow.tableName
    case is RecurringPayment: RecurringPaymentRow.tableName
    case is PaymentRecord: PaymentRecordRow.tableName
    case is Loan: LoanRow.tableName
    case is LoanEntry: LoanEntryRow.tableName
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
      try LoanEntryRow.where { $0.deletedAt < records }.delete().execute(db)
      try LoanRow.where { $0.deletedAt < records }.delete().execute(db)
      try PaymentRecordRow.where { $0.deletedAt < records }.delete().execute(db)
      try RecurringPaymentRow.where { $0.deletedAt < records }.delete().execute(db)
      try DocumentRow.where { $0.deletedAt < records }.delete().execute(db)
      try ServiceItemRow.where { $0.deletedAt < records }.delete().execute(db)
      try ServicePlanRow.where { $0.deletedAt < records }.delete().execute(db)
      try ExpenseRow.where { $0.deletedAt < records }.delete().execute(db)
      try EnergyEntryRow.where { $0.deletedAt < records }.delete().execute(db)
      try OdometerReadingRow.where { $0.deletedAt < records }.delete().execute(db)
      try CustomCategoryRow.where { $0.deletedAt < records }.delete().execute(db)
      try VehicleRow.where { $0.deletedAt < records }.delete().execute(db)
    }
  }

  public func deleteEverything() async throws {
    try await database.write { db in
      // Removing a vehicle or a payment removes what belongs to it.
      try AttachmentRow.delete().execute(db)
      try RecurringPaymentRow.delete().execute(db)
      try VehicleRow.delete().execute(db)
      try CustomCategoryRow.delete().execute(db)
    }
  }
}
