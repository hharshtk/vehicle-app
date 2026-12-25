import SQLiteData

/// iCloud sync is switched on in milestone 6. The engine is built here already because creating it
/// checks the schema, so a table that cannot sync fails a test today and not after release.
enum SyncSetup {
  static func makeEngine(for database: any DatabaseWriter, delegate: (any SyncEngineDelegate)? = nil) throws -> SyncEngine {
    try SyncEngine(
      for: database,
      tables: VehicleRow.self, OdometerReadingRow.self, EnergyEntryRow.self, ExpenseRow.self, ServicePlanRow.self,
      ServiceItemRow.self, DocumentRow.self, RecurringPaymentRow.self, PaymentRecordRow.self, LoanRow.self,
      LoanEntryRow.self, AttachmentRow.self,
      AttachmentFileRow.self, CustomCategoryRow.self,
      startImmediately: false,
      delegate: delegate
    )
  }
}
