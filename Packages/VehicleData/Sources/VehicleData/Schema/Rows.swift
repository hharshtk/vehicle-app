import Foundation
import SQLiteData
import VehicleCore

// The stored form of each VehicleCore model. Canonical columns (kilometres, litres) are written
// for queries and a future backend. Reading always goes back to what the owner typed.

/// Connects a table to the model it stores.
protocol StoredRow: PrimaryKeyedTable, Sendable {
  associatedtype Model: VehicleRecord
  init(_ model: Model)
  func decoded() throws -> Model
}

@Table("vehicles")
struct VehicleRow: StoredRow, Identifiable {
  let id: UUID
  var name: String
  var bodyType: String
  var make: String
  var model: String
  var year: Int?
  var registration: String
  var paintHex: String
  var primaryEnergy: String
  var secondaryEnergy: String?
  var isHybrid: Bool
  var primaryCapacityValue: String?
  var primaryCapacityUnit: String?
  var secondaryCapacityValue: String?
  var secondaryCapacityUnit: String?
  var startingOdometerValue: String
  var startingOdometerUnit: String
  var startingOdometerKilometers: String
  var startedAt: Date
  var startedTimeZone: String
  var expectedMonthlyValue: String?
  var expectedMonthlyUnit: String?
  var distanceUnit: String
  var volumeUnit: String
  var economyUnit: String
  var currency: String
  var bodyModelID: String?
  var archivedAt: Date?
  var createdAt: Date
  var updatedAt: Date
  var deletedAt: Date?

  init(_ vehicle: Vehicle) {
    id = vehicle.id
    name = vehicle.name
    bodyType = vehicle.bodyType.rawValue
    make = vehicle.make
    model = vehicle.model
    year = vehicle.year
    registration = vehicle.registration
    paintHex = vehicle.paintHex
    primaryEnergy = vehicle.primaryEnergy.rawValue
    secondaryEnergy = vehicle.secondaryEnergy?.rawValue
    isHybrid = vehicle.isHybrid
    primaryCapacityValue = vehicle.primaryCapacity.map { DecimalText.encode($0.value) }
    primaryCapacityUnit = vehicle.primaryCapacity?.unit.rawValue
    secondaryCapacityValue = vehicle.secondaryCapacity.map { DecimalText.encode($0.value) }
    secondaryCapacityUnit = vehicle.secondaryCapacity?.unit.rawValue
    startingOdometerValue = DecimalText.encode(vehicle.startingOdometer.value)
    startingOdometerUnit = vehicle.startingOdometer.unit.rawValue
    startingOdometerKilometers = DecimalText.encode(vehicle.startingOdometer.kilometers)
    startedAt = vehicle.startedAt.date
    startedTimeZone = vehicle.startedAt.timeZoneID
    expectedMonthlyValue = vehicle.expectedMonthlyDistance.map { DecimalText.encode($0.value) }
    expectedMonthlyUnit = vehicle.expectedMonthlyDistance?.unit.rawValue
    distanceUnit = vehicle.distanceUnit.rawValue
    volumeUnit = vehicle.volumeUnit.rawValue
    economyUnit = vehicle.economyUnit.rawValue
    currency = vehicle.currency.rawValue
    bodyModelID = vehicle.bodyModelID
    archivedAt = vehicle.archivedAt
    createdAt = vehicle.stamp.createdAt
    updatedAt = vehicle.stamp.updatedAt
    deletedAt = vehicle.stamp.deletedAt
  }

  func decoded() throws -> Vehicle {
    Vehicle(
      id: id, name: name, bodyType: try decode(bodyType, "bodyType"), make: make, model: model, year: year,
      registration: registration, paintHex: paintHex, primaryEnergy: try decode(primaryEnergy, "primaryEnergy"),
      secondaryEnergy: try secondaryEnergy.map { try decode($0, "secondaryEnergy") }, isHybrid: isHybrid,
      primaryCapacity: try decodeQuantity(primaryCapacityValue, primaryCapacityUnit, "primaryCapacity"),
      secondaryCapacity: try decodeQuantity(secondaryCapacityValue, secondaryCapacityUnit, "secondaryCapacity"),
      startingOdometer: try decodeDistance(startingOdometerValue, startingOdometerUnit, "startingOdometer"),
      startedAt: Moment(date: startedAt, timeZoneID: startedTimeZone),
      expectedMonthlyDistance: try decodeDistance(expectedMonthlyValue, expectedMonthlyUnit, "expectedMonthly"),
      distanceUnit: try decode(distanceUnit, "distanceUnit"), volumeUnit: try decode(volumeUnit, "volumeUnit"),
      economyUnit: try decode(economyUnit, "economyUnit"), currency: Currency(currency), bodyModelID: bodyModelID,
      archivedAt: archivedAt, stamp: Stamp(createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt))
  }
}

@Table("odometerReadings")
struct OdometerReadingRow: StoredRow, Identifiable {
  let id: UUID
  var vehicleID: UUID
  var date: Date
  var timeZone: String
  var value: String
  var unit: String
  var kilometers: String
  /// Set only when the odometer was replaced: the last value of the old one.
  var replacedFinalValue: String?
  var replacedFinalUnit: String?
  var createdAt: Date
  var updatedAt: Date
  var deletedAt: Date?

  init(_ reading: OdometerReading) {
    let (shown, oldFinal): (Distance, Distance?) =
      switch reading.kind {
      case .manual(let value): (value, nil)
      case .replacement(let oldFinal, let newStart): (newStart, oldFinal)
      }
    id = reading.id
    vehicleID = reading.vehicleID
    date = reading.moment.date
    timeZone = reading.moment.timeZoneID
    value = DecimalText.encode(shown.value)
    unit = shown.unit.rawValue
    kilometers = DecimalText.encode(shown.kilometers)
    replacedFinalValue = oldFinal.map { DecimalText.encode($0.value) }
    replacedFinalUnit = oldFinal?.unit.rawValue
    createdAt = reading.stamp.createdAt
    updatedAt = reading.stamp.updatedAt
    deletedAt = reading.stamp.deletedAt
  }

  func decoded() throws -> OdometerReading {
    let shown: Distance = try decodeDistance(value, unit, "value")
    let oldFinal: Distance? = try decodeDistance(replacedFinalValue, replacedFinalUnit, "replacedFinal")
    return OdometerReading(
      id: id, vehicleID: vehicleID, moment: Moment(date: date, timeZoneID: timeZone),
      kind: oldFinal.map { .replacement(oldFinal: $0, newStart: shown) } ?? .manual(shown),
      stamp: Stamp(createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt))
  }
}

@Table("energyEntries")
struct EnergyEntryRow: StoredRow, Identifiable {
  let id: UUID
  var vehicleID: UUID
  var date: Date
  var timeZone: String
  var odometerValue: String
  var odometerUnit: String
  var odometerKilometers: String
  var source: String
  var quantityValue: String
  var quantityUnit: String
  var quantityCanonical: String
  var unitPrice: String
  var totalMinorUnits: Int
  var currency: String
  var calculatedField: String?
  var isFull: Bool
  var missedPrevious: Bool
  var station: String
  var note: String
  var createdAt: Date
  var updatedAt: Date
  var deletedAt: Date?
  var stationPlaceID: String?

  init(_ entry: EnergyEntry) {
    id = entry.id
    vehicleID = entry.vehicleID
    date = entry.moment.date
    timeZone = entry.moment.timeZoneID
    odometerValue = DecimalText.encode(entry.odometer.value)
    odometerUnit = entry.odometer.unit.rawValue
    odometerKilometers = DecimalText.encode(entry.odometer.kilometers)
    source = entry.source.rawValue
    quantityValue = DecimalText.encode(entry.quantity.value)
    quantityUnit = entry.quantity.unit.rawValue
    quantityCanonical = DecimalText.encode(entry.quantity.canonical)
    unitPrice = DecimalText.encode(entry.unitPrice)
    totalMinorUnits = entry.total.minorUnits
    currency = entry.total.currency.rawValue
    calculatedField = entry.calculatedField?.rawValue
    isFull = entry.isFull
    missedPrevious = entry.missedPrevious
    station = entry.station
    stationPlaceID = entry.stationPlaceID
    note = entry.note
    createdAt = entry.stamp.createdAt
    updatedAt = entry.stamp.updatedAt
    deletedAt = entry.stamp.deletedAt
  }

  func decoded() throws -> EnergyEntry {
    EnergyEntry(
      id: id, vehicleID: vehicleID, moment: Moment(date: date, timeZoneID: timeZone),
      odometer: try decodeDistance(odometerValue, odometerUnit, "odometer"), source: try decode(source, "source"),
      quantity: Quantity(try DecimalText.decode(quantityValue, "quantity"), try decode(quantityUnit, "quantityUnit")),
      unitPrice: try DecimalText.decode(unitPrice, "unitPrice"),
      total: Money(minorUnits: totalMinorUnits, currency: Currency(currency)),
      calculatedField: try calculatedField.map { try decode($0, "calculatedField") }, isFull: isFull,
      missedPrevious: missedPrevious, station: station, stationPlaceID: stationPlaceID, note: note,
      stamp: Stamp(createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt))
  }
}

@Table("expenses")
struct ExpenseRow: StoredRow, Identifiable {
  let id: UUID
  var vehicleID: UUID
  var date: Date
  var timeZone: String
  var category: String
  var title: String
  var vendor: String
  var amountMinorUnits: Int
  var currency: String
  var odometerValue: String?
  var odometerUnit: String?
  var odometerKilometers: String?
  var warrantyEnds: String?
  var note: String
  var createdAt: Date
  var updatedAt: Date
  var deletedAt: Date?

  init(_ expense: Expense) {
    id = expense.id
    vehicleID = expense.vehicleID
    date = expense.moment.date
    timeZone = expense.moment.timeZoneID
    category = expense.category.rawValue
    title = expense.title
    vendor = expense.vendor
    amountMinorUnits = expense.amount.minorUnits
    currency = expense.amount.currency.rawValue
    odometerValue = expense.odometer.map { DecimalText.encode($0.value) }
    odometerUnit = expense.odometer?.unit.rawValue
    odometerKilometers = expense.odometer.map { DecimalText.encode($0.kilometers) }
    warrantyEnds = expense.warrantyEnds?.description
    note = expense.note
    createdAt = expense.stamp.createdAt
    updatedAt = expense.stamp.updatedAt
    deletedAt = expense.stamp.deletedAt
  }

  func decoded() throws -> Expense {
    Expense(
      id: id, vehicleID: vehicleID, moment: Moment(date: date, timeZoneID: timeZone),
      category: try decode(category, "category"), title: title, vendor: vendor,
      amount: Money(minorUnits: amountMinorUnits, currency: Currency(currency)),
      odometer: try decodeDistance(odometerValue, odometerUnit, "odometer"),
      warrantyEnds: try warrantyEnds.map { try decodeDate($0, "warrantyEnds") }, note: note,
      stamp: Stamp(createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt))
  }
}

@Table("customCategories")
struct CustomCategoryRow: StoredRow, Identifiable {
  let id: UUID
  var name: String
  var symbol: String
  var createdAt: Date
  var updatedAt: Date
  var deletedAt: Date?

  init(_ category: CustomCategory) {
    id = category.id
    name = category.name
    symbol = category.symbol
    createdAt = category.stamp.createdAt
    updatedAt = category.stamp.updatedAt
    deletedAt = category.stamp.deletedAt
  }

  func decoded() throws -> CustomCategory {
    CustomCategory(
      id: id, name: name, symbol: symbol, stamp: Stamp(createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt))
  }
}

@Table("servicePlans")
struct ServicePlanRow: StoredRow, Identifiable {
  let id: UUID
  var vehicleID: UUID
  var item: String
  var customName: String
  var everyDistanceValue: String?
  var everyDistanceUnit: String?
  var everyMonths: Int?
  var startedOn: String
  var startedAtValue: String
  var startedAtUnit: String
  var createdAt: Date
  var updatedAt: Date
  var deletedAt: Date?

  init(_ plan: ServicePlan) {
    id = plan.id
    vehicleID = plan.vehicleID
    item = plan.item.rawValue
    customName = plan.customName
    everyDistanceValue = plan.everyDistance.map { DecimalText.encode($0.value) }
    everyDistanceUnit = plan.everyDistance?.unit.rawValue
    everyMonths = plan.everyMonths
    startedOn = plan.startedOn.description
    startedAtValue = DecimalText.encode(plan.startedAt.value)
    startedAtUnit = plan.startedAt.unit.rawValue
    createdAt = plan.stamp.createdAt
    updatedAt = plan.stamp.updatedAt
    deletedAt = plan.stamp.deletedAt
  }

  func decoded() throws -> ServicePlan {
    ServicePlan(
      id: id, vehicleID: vehicleID, item: try decode(item, "item"), customName: customName,
      everyDistance: try decodeDistance(everyDistanceValue, everyDistanceUnit, "everyDistance"),
      everyMonths: everyMonths, startedOn: try decodeDate(startedOn, "startedOn"),
      startedAt: try decodeDistance(startedAtValue, startedAtUnit, "startedAt"),
      stamp: Stamp(createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt))
  }
}

@Table("serviceItems")
struct ServiceItemRow: StoredRow, Identifiable {
  let id: UUID
  var expenseID: UUID
  var planID: UUID?
  var item: String
  var customName: String
  var createdAt: Date
  var updatedAt: Date
  var deletedAt: Date?

  init(_ record: ServiceRecordItem) {
    id = record.id
    expenseID = record.expenseID
    planID = record.planID
    item = record.item.rawValue
    customName = record.customName
    createdAt = record.stamp.createdAt
    updatedAt = record.stamp.updatedAt
    deletedAt = record.stamp.deletedAt
  }

  func decoded() throws -> ServiceRecordItem {
    ServiceRecordItem(
      id: id, expenseID: expenseID, planID: planID, item: try decode(item, "item"), customName: customName,
      stamp: Stamp(createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt))
  }
}

@Table("documents")
struct DocumentRow: StoredRow, Identifiable {
  let id: UUID
  var vehicleID: UUID
  var type: String
  var title: String
  var provider: String
  var number: String
  var startsOn: String?
  var expiresOn: String?
  var premiumMinorUnits: Int?
  var premiumCurrency: String?
  @Column(as: [Int].JSONRepresentation.self)
  var reminderDays: [Int]
  var note: String
  var createdAt: Date
  var updatedAt: Date
  var deletedAt: Date?

  init(_ document: VehicleDocument) {
    id = document.id
    vehicleID = document.vehicleID
    type = document.type.rawValue
    title = document.title
    provider = document.provider
    number = document.number
    startsOn = document.startsOn?.description
    expiresOn = document.expiresOn?.description
    premiumMinorUnits = document.premium?.minorUnits
    premiumCurrency = document.premium?.currency.rawValue
    reminderDays = document.reminderDays
    note = document.note
    createdAt = document.stamp.createdAt
    updatedAt = document.stamp.updatedAt
    deletedAt = document.stamp.deletedAt
  }

  func decoded() throws -> VehicleDocument {
    var premium: Money?
    if let premiumMinorUnits, let premiumCurrency {
      premium = Money(minorUnits: premiumMinorUnits, currency: Currency(premiumCurrency))
    }
    return VehicleDocument(
      id: id, vehicleID: vehicleID, type: try decode(type, "type"), title: title, provider: provider, number: number,
      startsOn: try startsOn.map { try decodeDate($0, "startsOn") },
      expiresOn: try expiresOn.map { try decodeDate($0, "expiresOn") }, premium: premium, reminderDays: reminderDays,
      note: note, stamp: Stamp(createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt))
  }
}

@Table("recurringPayments")
struct RecurringPaymentRow: StoredRow, Identifiable {
  let id: UUID
  var vehicleID: UUID?
  var payee: String
  var purpose: String
  var category: String
  var amountMinorUnits: Int
  var currency: String
  var frequency: String
  var startsOn: String
  var anchorDay: Int
  var isActive: Bool
  var createdAt: Date
  var updatedAt: Date
  var deletedAt: Date?

  init(_ payment: RecurringPayment) {
    id = payment.id
    vehicleID = payment.vehicleID
    payee = payment.payee
    purpose = payment.purpose
    category = payment.category.rawValue
    amountMinorUnits = payment.amount.minorUnits
    currency = payment.amount.currency.rawValue
    frequency = payment.rule.frequency.rawValue
    startsOn = payment.rule.start.description
    anchorDay = payment.rule.anchorDay
    isActive = payment.isActive
    createdAt = payment.stamp.createdAt
    updatedAt = payment.stamp.updatedAt
    deletedAt = payment.stamp.deletedAt
  }

  func decoded() throws -> RecurringPayment {
    RecurringPayment(
      id: id, vehicleID: vehicleID, payee: payee, purpose: purpose, category: try decode(category, "category"),
      amount: Money(minorUnits: amountMinorUnits, currency: Currency(currency)),
      rule: RecurrenceRule(
        frequency: try decode(frequency, "frequency"), start: try decodeDate(startsOn, "startsOn"),
        anchorDay: anchorDay),
      isActive: isActive, stamp: Stamp(createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt))
  }
}

@Table("paymentRecords")
struct PaymentRecordRow: StoredRow, Identifiable {
  let id: UUID
  var recurringPaymentID: UUID
  var period: String
  var dueOn: String
  var amountMinorUnits: Int
  var currency: String
  var paidOn: String?
  var status: String
  var expenseID: UUID?
  var createdAt: Date
  var updatedAt: Date
  var deletedAt: Date?

  init(_ record: PaymentRecord) {
    id = record.id
    recurringPaymentID = record.recurringPaymentID
    period = record.period
    dueOn = record.dueOn.description
    amountMinorUnits = record.amount.minorUnits
    currency = record.amount.currency.rawValue
    paidOn = record.paidOn?.description
    status = record.status.rawValue
    expenseID = record.expenseID
    createdAt = record.stamp.createdAt
    updatedAt = record.stamp.updatedAt
    deletedAt = record.stamp.deletedAt
  }

  func decoded() throws -> PaymentRecord {
    PaymentRecord(
      recurringPaymentID: recurringPaymentID, period: period, dueOn: try decodeDate(dueOn, "dueOn"),
      amount: Money(minorUnits: amountMinorUnits, currency: Currency(currency)),
      paidOn: try paidOn.map { try decodeDate($0, "paidOn") }, status: try decode(status, "status"),
      expenseID: expenseID, stamp: Stamp(createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt))
  }
}

@Table("loans")
struct LoanRow: StoredRow, Identifiable {
  let id: UUID
  var vehicleID: UUID
  var lender: String
  var principalMinorUnits: Int
  var instalmentMinorUnits: Int
  var currency: String
  var months: Int
  var rate: String
  var calculatedField: String?
  var firstDueOn: String
  var anchorDay: Int
  var isAutomatic: Bool
  var trackedFrom: String
  @Column(as: [String].JSONRepresentation.self)
  var closingSteps: [String]
  var note: String
  var createdAt: Date
  var updatedAt: Date
  var deletedAt: Date?

  init(_ loan: Loan) {
    id = loan.id
    vehicleID = loan.vehicleID
    lender = loan.lender
    principalMinorUnits = loan.principal.minorUnits
    instalmentMinorUnits = loan.instalment.minorUnits
    currency = loan.currency.rawValue
    months = loan.months
    rate = DecimalText.encode(loan.rate)
    calculatedField = loan.calculatedField?.rawValue
    firstDueOn = loan.firstDue.description
    anchorDay = loan.anchorDay
    isAutomatic = loan.isAutomatic
    trackedFrom = loan.trackedFrom.description
    closingSteps = loan.closingSteps.map(\.rawValue).sorted()
    note = loan.note
    createdAt = loan.stamp.createdAt
    updatedAt = loan.stamp.updatedAt
    deletedAt = loan.stamp.deletedAt
  }

  func decoded() throws -> Loan {
    let currency = Currency(currency)
    return Loan(
      id: id, vehicleID: vehicleID, lender: lender, principal: Money(minorUnits: principalMinorUnits, currency: currency),
      instalment: Money(minorUnits: instalmentMinorUnits, currency: currency), months: months, rate: try DecimalText.decode(rate, "rate"),
      calculatedField: try calculatedField.map { try decode($0, "calculatedField") }, firstDue: try decodeDate(firstDueOn, "firstDueOn"),
      anchorDay: anchorDay, isAutomatic: isAutomatic, trackedFrom: try decodeDate(trackedFrom, "trackedFrom"),
      // A step that a newer version added is no reason to refuse the loan.
      closingSteps: Set(closingSteps.compactMap(LoanClosingStep.init(rawValue:))), note: note,
      stamp: Stamp(createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt))
  }
}

@Table("loanEntries")
struct LoanEntryRow: StoredRow, Identifiable {
  let id: UUID
  var loanID: UUID
  var kind: String
  var paidOn: String
  var amountMinorUnits: Int
  var currency: String
  var feeMinorUnits: Int?
  var effect: String
  var period: String?
  var createdAt: Date
  var updatedAt: Date
  var deletedAt: Date?

  init(_ entry: LoanEntry) {
    id = entry.id
    loanID = entry.loanID
    kind = entry.kind.rawValue
    paidOn = entry.on.description
    amountMinorUnits = entry.amount.minorUnits
    currency = entry.amount.currency.rawValue
    feeMinorUnits = entry.fee?.minorUnits
    effect = entry.effect.rawValue
    period = entry.period
    createdAt = entry.stamp.createdAt
    updatedAt = entry.stamp.updatedAt
    deletedAt = entry.stamp.deletedAt
  }

  func decoded() throws -> LoanEntry {
    let currency = Currency(currency)
    return LoanEntry(
      id: id, loanID: loanID, kind: try decode(kind, "kind"), on: try decodeDate(paidOn, "paidOn"),
      amount: Money(minorUnits: amountMinorUnits, currency: currency), fee: feeMinorUnits.map { Money(minorUnits: $0, currency: currency) },
      effect: try decode(effect, "effect"), period: period, stamp: Stamp(createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt))
  }
}

@Table("attachments")
struct AttachmentRow: StoredRow, Identifiable {
  let id: UUID
  var ownerType: String
  var ownerID: UUID
  var fileName: String
  var contentType: String
  var byteCount: Int
  var createdAt: Date
  var updatedAt: Date
  var deletedAt: Date?

  init(_ attachment: Attachment) {
    id = attachment.id
    ownerType = attachment.ownerType.rawValue
    ownerID = attachment.ownerID
    fileName = attachment.fileName
    contentType = attachment.contentType
    byteCount = attachment.byteCount
    createdAt = attachment.stamp.createdAt
    updatedAt = attachment.stamp.updatedAt
    deletedAt = attachment.stamp.deletedAt
  }

  func decoded() throws -> Attachment {
    Attachment(
      id: id, ownerType: try decode(ownerType, "ownerType"), ownerID: ownerID, fileName: fileName,
      contentType: contentType, byteCount: byteCount,
      stamp: Stamp(createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt))
  }
}

/// File bytes live apart from `attachments`, so lists never load them. Syncs as a CloudKit asset.
@Table("attachmentFiles")
struct AttachmentFileRow: Sendable {
  @Column(primaryKey: true)
  let attachmentID: UUID
  var file: Data
  var thumbnail: Data?
}
