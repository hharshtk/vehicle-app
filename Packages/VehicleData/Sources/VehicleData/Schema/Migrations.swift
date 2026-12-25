import Foundation
import SQLiteData

/// Numbered migrations. Once a version has shipped, never edit it: add a new one.
///
/// Rules that iCloud sync depends on, checked by `SchemaTests`:
/// - no unique constraints or compound keys, and nothing renamed or removed after release
/// - every required column has a default, so records from older app versions still arrive
enum Migrations {
  static func run(on database: any DatabaseWriter) throws {
    var migrator = DatabaseMigrator()
    migrator.registerMigration("v1") { db in
      for statement in v1 { try #sql("\(raw: statement)").execute(db) }
    }
    migrator.registerMigration("v2") { db in
      for statement in v2 { try #sql("\(raw: statement)").execute(db) }
    }
    migrator.registerMigration("v3") { db in
      for statement in v3 { try #sql("\(raw: statement)").execute(db) }
    }
    try migrator.migrate(database)
  }

  private static let key = #""id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid())"#
  private static let text = "TEXT NOT NULL ON CONFLICT REPLACE DEFAULT ''"
  private static let zero = "INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0"
  private static let decimal = "TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '0'"
  private static let stamps = """
    "createdAt" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '1970-01-01 00:00:00.000',
    "updatedAt" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '1970-01-01 00:00:00.000',
    "deletedAt" TEXT
    """

  private static func fallback(_ value: String) -> String { "TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '\(value)'" }

  private static func parent(_ table: String) -> String {
    #"TEXT NOT NULL REFERENCES "\#(table)"("id") ON DELETE CASCADE"#
  }

  private static let v1: [String] = [
    """
    CREATE TABLE "vehicles" (
      \(key),
      "name" \(text),
      "bodyType" \(fallback("hatchback")),
      "make" \(text),
      "model" \(text),
      "year" INTEGER,
      "registration" \(text),
      "paintHex" \(fallback("#8A9099")),
      "primaryEnergy" \(fallback("petrol")),
      "secondaryEnergy" TEXT,
      "isHybrid" \(zero),
      "primaryCapacityValue" TEXT,
      "primaryCapacityUnit" TEXT,
      "secondaryCapacityValue" TEXT,
      "secondaryCapacityUnit" TEXT,
      "startingOdometerValue" \(decimal),
      "startingOdometerUnit" \(fallback("km")),
      "startingOdometerKilometers" \(decimal),
      "startedAt" \(fallback("1970-01-01 00:00:00.000")),
      "startedTimeZone" \(fallback("GMT")),
      "expectedMonthlyValue" TEXT,
      "expectedMonthlyUnit" TEXT,
      "distanceUnit" \(fallback("km")),
      "volumeUnit" \(fallback("L")),
      "economyUnit" \(fallback("kmPerLiter")),
      "currency" \(fallback("USD")),
      "bodyModelID" TEXT,
      "archivedAt" TEXT,
      \(stamps)
    ) STRICT
    """,
    """
    CREATE TABLE "odometerReadings" (
      \(key),
      "vehicleID" \(parent("vehicles")),
      "date" \(fallback("1970-01-01 00:00:00.000")),
      "timeZone" \(fallback("GMT")),
      "value" \(decimal),
      "unit" \(fallback("km")),
      "kilometers" \(decimal),
      "replacedFinalValue" TEXT,
      "replacedFinalUnit" TEXT,
      \(stamps)
    ) STRICT
    """,
    """
    CREATE TABLE "energyEntries" (
      \(key),
      "vehicleID" \(parent("vehicles")),
      "date" \(fallback("1970-01-01 00:00:00.000")),
      "timeZone" \(fallback("GMT")),
      "odometerValue" \(decimal),
      "odometerUnit" \(fallback("km")),
      "odometerKilometers" \(decimal),
      "source" \(fallback("petrol")),
      "quantityValue" \(decimal),
      "quantityUnit" \(fallback("L")),
      "quantityCanonical" \(decimal),
      "unitPrice" \(decimal),
      "totalMinorUnits" \(zero),
      "currency" \(fallback("USD")),
      "calculatedField" TEXT,
      "isFull" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 1,
      "missedPrevious" \(zero),
      "station" \(text),
      "note" \(text),
      \(stamps)
    ) STRICT
    """,
    """
    CREATE TABLE "expenses" (
      \(key),
      "vehicleID" \(parent("vehicles")),
      "date" \(fallback("1970-01-01 00:00:00.000")),
      "timeZone" \(fallback("GMT")),
      "category" \(fallback("service")),
      "title" \(text),
      "vendor" \(text),
      "amountMinorUnits" \(zero),
      "currency" \(fallback("USD")),
      "odometerValue" TEXT,
      "odometerUnit" TEXT,
      "odometerKilometers" TEXT,
      "warrantyEnds" TEXT,
      "note" \(text),
      \(stamps)
    ) STRICT
    """,
    """
    CREATE TABLE "customCategories" (
      \(key),
      "name" \(text),
      "symbol" \(fallback("tag.fill")),
      \(stamps)
    ) STRICT
    """,
    """
    CREATE TABLE "servicePlans" (
      \(key),
      "vehicleID" \(parent("vehicles")),
      "item" \(fallback("custom")),
      "customName" \(text),
      "everyDistanceValue" TEXT,
      "everyDistanceUnit" TEXT,
      "everyMonths" INTEGER,
      "startedOn" \(fallback("1970-01-01")),
      "startedAtValue" \(decimal),
      "startedAtUnit" \(fallback("km")),
      \(stamps)
    ) STRICT
    """,
    """
    CREATE TABLE "serviceItems" (
      \(key),
      "expenseID" \(parent("expenses")),
      "planID" TEXT REFERENCES "servicePlans"("id") ON DELETE SET NULL,
      "item" \(fallback("custom")),
      "customName" \(text),
      \(stamps)
    ) STRICT
    """,
    """
    CREATE TABLE "documents" (
      \(key),
      "vehicleID" \(parent("vehicles")),
      "type" \(fallback("other")),
      "title" \(text),
      "provider" \(text),
      "number" \(text),
      "startsOn" TEXT,
      "expiresOn" TEXT,
      "premiumMinorUnits" INTEGER,
      "premiumCurrency" TEXT,
      "reminderDays" \(fallback("[30,7,1]")),
      "note" \(text),
      \(stamps)
    ) STRICT
    """,
    """
    CREATE TABLE "recurringPayments" (
      \(key),
      "vehicleID" TEXT REFERENCES "vehicles"("id") ON DELETE CASCADE,
      "payee" \(text),
      "purpose" \(text),
      "category" \(fallback("cleaning")),
      "amountMinorUnits" \(zero),
      "currency" \(fallback("USD")),
      "frequency" \(fallback("monthly")),
      "startsOn" \(fallback("1970-01-01")),
      "anchorDay" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 1,
      "isActive" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 1,
      \(stamps)
    ) STRICT
    """,
    """
    CREATE TABLE "paymentRecords" (
      \(key),
      "recurringPaymentID" \(parent("recurringPayments")),
      "period" \(text),
      "dueOn" \(fallback("1970-01-01")),
      "amountMinorUnits" \(zero),
      "currency" \(fallback("USD")),
      "paidOn" TEXT,
      "status" \(fallback("due")),
      "expenseID" TEXT REFERENCES "expenses"("id") ON DELETE SET NULL,
      \(stamps)
    ) STRICT
    """,
    """
    CREATE TABLE "attachments" (
      \(key),
      "ownerType" \(fallback("expense")),
      "ownerID" \(text),
      "fileName" \(text),
      "contentType" \(text),
      "byteCount" \(zero),
      \(stamps)
    ) STRICT
    """,
    """
    CREATE TABLE "attachmentFiles" (
      "attachmentID" TEXT PRIMARY KEY NOT NULL REFERENCES "attachments"("id") ON DELETE CASCADE,
      "file" BLOB NOT NULL,
      "thumbnail" BLOB
    ) STRICT
    """,
    #"CREATE INDEX "odometerReadings_vehicle" ON "odometerReadings"("vehicleID", "date")"#,
    #"CREATE INDEX "energyEntries_vehicle" ON "energyEntries"("vehicleID", "date")"#,
    #"CREATE INDEX "expenses_vehicle" ON "expenses"("vehicleID", "date")"#,
    #"CREATE INDEX "servicePlans_vehicle" ON "servicePlans"("vehicleID")"#,
    #"CREATE INDEX "serviceItems_expense" ON "serviceItems"("expenseID")"#,
    #"CREATE INDEX "serviceItems_plan" ON "serviceItems"("planID")"#,
    #"CREATE INDEX "documents_vehicle" ON "documents"("vehicleID")"#,
    #"CREATE INDEX "recurringPayments_vehicle" ON "recurringPayments"("vehicleID")"#,
    #"CREATE INDEX "paymentRecords_payment" ON "paymentRecords"("recurringPaymentID")"#,
    #"CREATE INDEX "paymentRecords_expense" ON "paymentRecords"("expenseID")"#,
    #"CREATE INDEX "attachments_owner" ON "attachments"("ownerID")"#,
  ]

  /// The pump of a fill-up in Apple Maps. Only the ID: Apple's terms do not allow storing other map data.
  private static let v2: [String] = [
    #"ALTER TABLE "energyEntries" ADD COLUMN "stationPlaceID" TEXT"#
  ]

  /// Loans, and what was paid on them besides the instalments the bank takes by itself.
  private static let v3: [String] = [
    """
    CREATE TABLE "loans" (
      \(key),
      "vehicleID" \(parent("vehicles")),
      "lender" \(text),
      "principalMinorUnits" \(zero),
      "instalmentMinorUnits" \(zero),
      "currency" \(fallback("USD")),
      "months" \(zero),
      "rate" \(decimal),
      "calculatedField" TEXT,
      "firstDueOn" \(fallback("1970-01-01")),
      "anchorDay" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 1,
      "isAutomatic" \(zero),
      "trackedFrom" \(fallback("1970-01-01")),
      "closingSteps" \(fallback("[]")),
      "note" \(text),
      \(stamps)
    ) STRICT
    """,
    """
    CREATE TABLE "loanEntries" (
      \(key),
      "loanID" \(parent("loans")),
      "kind" \(fallback("extra")),
      "paidOn" \(fallback("1970-01-01")),
      "amountMinorUnits" \(zero),
      "currency" \(fallback("USD")),
      "feeMinorUnits" INTEGER,
      "effect" \(fallback("shorter")),
      "period" TEXT,
      \(stamps)
    ) STRICT
    """,
    #"CREATE INDEX "loans_vehicle" ON "loans"("vehicleID")"#,
    #"CREATE INDEX "loanEntries_loan" ON "loanEntries"("loanID")"#,
  ]
}
