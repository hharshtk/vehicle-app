import Foundation
import SQLiteData
import Testing
@testable import VehicleData

func count(_ table: String, _ store: SQLiteGarageStore) async throws -> Int {
  try await store.database.read { db in
    try #sql("SELECT count(*) FROM \(quote: table)", as: Int.self).fetchOne(db) ?? 0
  }
}

@Suite("Schema")
struct SchemaTests {
  struct Column: Hashable {
    let table: String
    let name: String
    let isRequired: Bool
    let hasDefault: Bool
    let isKey: Bool
  }

  func columns() async throws -> [Column] {
    try await SQLiteGarageStore.inMemory().database.read { db in
      let rows = try #sql(
        """
        SELECT m."name", c."name", c."notnull", c."dflt_value" IS NOT NULL, c."pk"
        FROM "sqlite_master" m JOIN pragma_table_info(m."name") c
        WHERE m."type" = 'table' AND m."name" NOT LIKE 'grdb_%' AND m."name" NOT LIKE 'sqlite_%'
        """, as: (String, String, Bool, Bool, Int).self
      ).fetchAll(db)
      return rows.map { Column(table: $0.0, name: $0.1, isRequired: $0.2, hasDefault: $0.3, isKey: $0.4 > 0) }
    }
  }

  /// Sync needs a real file: every in-memory database shares one bookkeeping database.
  func withSync(_ body: (SQLiteGarageStore) async throws -> Void) async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "\(UUID())")
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = try SQLiteGarageStore.open(at: folder.appending(path: "garage.sqlite"))
    let engine = try SyncSetup.makeEngine(for: store.database)  // Throws if a table cannot sync.
    try await body(store)
    withExtendedLifetime(engine) {}
  }

  @Test func syncEngineAcceptsEveryTable() async throws {
    try await withSync { store in
      let vehicles = try await store.vehicles()
      #expect(vehicles.isEmpty)
    }
  }

  @Test func theStoreStillWorksWithSyncInstalled() async throws {
    try await withSync { store in
      let vehicle = car()
      try await store.save([vehicle, fill(vehicle)])
      try await store.delete([vehicle])
      let afterDelete = try await store.vehicles()
      #expect(afterDelete.isEmpty)
      try await store.restore([vehicle])
      let restored = try await store.history(of: vehicle.id)
      #expect(restored?.energyEntries.count == 1)
    }
  }

  /// A record from an older version arrives without the newer columns. It must not be rejected.
  @Test func requiredColumnsHaveDefaults() async throws {
    let links: Set = ["vehicleID", "expenseID", "recurringPaymentID", "loanID", "attachmentID", "file"]
    let missing = try await columns().filter { $0.isRequired && !$0.hasDefault && !links.contains($0.name) }
    #expect(missing.isEmpty)
  }

  @Test func everyRecordHasAnIDAndStamps() async throws {
    let byTable = Dictionary(grouping: try await columns(), by: \.table)
    #expect(byTable.count == 14)
    for (table, columns) in byTable where table != "attachmentFiles" {
      let names = Set(columns.map(\.name))
      #expect(names.isSuperset(of: ["id", "createdAt", "updatedAt", "deletedAt"]), "\(table)")
      #expect(columns.filter(\.isKey).map(\.name) == ["id"], "\(table)")
    }
  }

  /// CloudKit keeps these names for itself.
  @Test func noColumnUsesAReservedName() async throws {
    let reserved: Set = [
      "creationDate", "creatorUserRecordID", "etag", "lastModifiedUserRecordID", "modificationDate",
      "modifiedByDevice", "recordChangeTag", "recordID", "recordType",
    ]
    #expect(try await columns().filter { reserved.contains($0.name) }.isEmpty)
  }

  /// Phones on an older version still sync, so what came after version 1 may be missing.
  @Test func newerColumnsAreOptional() async throws {
    let link = try #require(try await columns().first { $0.table == "energyEntries" && $0.name == "stationPlaceID" })
    #expect(!link.isRequired)
  }

  @Test func migratingTwiceIsSafe() throws {
    let store = try SQLiteGarageStore.inMemory()
    #expect(throws: Never.self) { try Migrations.run(on: store.database) }
  }
}
