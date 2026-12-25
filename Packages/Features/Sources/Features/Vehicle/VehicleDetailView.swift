import DesignSystem
import SwiftUI
import VehicleCore

/// Everything about one vehicle: what it has cost, what it needs and its papers.
struct VehicleDetailView: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var form: UpkeepForm?
  @State private var path: [Upkeep] = []
  @State private var isEditing = false
  @State private var isEditingPlate = false
  @State private var isDeleting = false
  let vehicleID: UUID

  var body: some View {
    NavigationStack(path: $path) {
      if let snapshot = model.vehicle(vehicleID) {
        ScrollView {
          VStack(spacing: 0) {
            stage(snapshot)
            VStack(spacing: Spacing.xl) {
              CostSummary(snapshot: snapshot)
              loans(snapshot)
              plans(snapshot)
              documents(snapshot)
              payments(snapshot)
              specifications(snapshot)
              ending(snapshot)
            }
            .padding(.horizontal, Spacing.margin)
            .padding(.vertical, Spacing.m)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
          }
        }
        .background(Palette.canvas.color.ignoresSafeArea())
        .navigationTitle(snapshot.vehicle.name)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: Upkeep.self) { UpkeepDetailView(upkeep: $0) }
        .toolbar {
          CloseButton()
          ToolbarItem(placement: .topBarTrailing) { Button("Edit") { isEditing = true } }
        }
        .sheet(isPresented: $isEditing) { VehicleEditView(vehicle: snapshot.vehicle) }
        .sheet(isPresented: $isEditingPlate) { PlateSheet(vehicleID: vehicleID) }
      }
    }
    .upkeepForms($form)
  }

  private func stage(_ snapshot: VehicleSnapshot) -> some View {
    CarStageView(
      look: snapshot.look, active: !isEditing && !isEditingPlate && form == nil && path.isEmpty, onPlateTap: { isEditingPlate = true }
    )
      .frame(height: 220)
      .accessibilityElement()
      .accessibilityLabel("\(snapshot.vehicle.name), \(snapshot.vehicle.bodyType.name)")
  }

  // MARK: Sections

  private func loans(_ snapshot: VehicleSnapshot) -> some View {
    DetailSection(title: "Loan", add: "Add loan", empty: "See what is left, when it ends and what paying extra would save.") {
      form = .newLoan(snapshot.vehicle)
    } rows: {
      ForEach(snapshot.loans) { report in LoanRow(report: report) { path.append(.loan(report.id)) } }
    }
  }

  private func plans(_ snapshot: VehicleSnapshot) -> some View {
    DetailSection(title: "Service plan", add: "Plan a service", empty: "Oil, tyres, brakes: get told before they are due.") {
      form = .newPlan(snapshot.vehicle)
    } rows: {
      ForEach(model.garage.items(of: snapshot).filter { if case .service = $0.subject { true } else { false } }) { item in
        DueRow(item: item, showsVehicle: false, form: $form) { path.append(item.upkeep) }
      }
    }
  }

  private func documents(_ snapshot: VehicleSnapshot) -> some View {
    DetailSection(title: "Documents", add: "Add document", empty: "Insurance, registration and tests, with a photo of each.") {
      form = .newDocument(snapshot.vehicle, .insurance)
    } rows: {
      ForEach(snapshot.documents) { document in
        LinkRow(
          title: document.name, detail: document.expiresOn.map { DueText.sentence(DueText.ends($0.days(since: model.context.today))) } ?? document.provider,
          isUrgent: document.expiresOn.map { $0 < model.context.today } ?? false, symbol: document.type.symbol, color: Palette.documents
        ) { path.append(.document(document.id)) }
      }
    }
  }

  private func payments(_ snapshot: VehicleSnapshot) -> some View {
    DetailSection(title: "Recurring payments", add: "Add payment", empty: "A cleaner, a parking space, a membership.") {
      form = .newPayment(snapshot.vehicle)
    } rows: {
      ForEach(model.contents.payments.filter { $0.vehicleID == snapshot.id }) { payment in
        let style = model.style(.expense(payment.category))
        LinkRow(
          title: payment.payee,
          detail: payment.isActive ? "\(model.format.money(payment.amount)) · \(payment.rule.frequency.name)" : String(localized: "Stopped"),
          symbol: style.symbol, color: style.color
        ) { path.append(.payment(payment.id)) }
      }
    }
  }

  private func specifications(_ snapshot: VehicleSnapshot) -> some View {
    let vehicle = snapshot.vehicle
    let year = vehicle.year.map { String($0) }
    return VStack(alignment: .leading, spacing: Spacing.xs) {
      Text("Specifications").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
      FactsCard(
        facts: [
          EntryDetailView.Fact(String(localized: "Make and model"), [vehicle.make, vehicle.model, year ?? ""].filter { !$0.isEmpty }.joined(separator: " ")),
          EntryDetailView.Fact(String(localized: "Type"), vehicle.bodyType.name),
          EntryDetailView.Fact(
            String(localized: "Runs on"),
            vehicle.isHybrid
              ? String(localized: "\(vehicle.energySources.map(\.name).formatted(.list(type: .and))), hybrid")
              : vehicle.energySources.map(\.name).formatted(.list(type: .and))),
          EntryDetailView.Fact(String(localized: "Registration"), vehicle.registration),
          EntryDetailView.Fact(
            vehicle.primaryEnergy == .electric ? String(localized: "Battery") : String(localized: "Tank"), vehicle.primaryCapacity.map(model.format.quantity)),
          EntryDetailView.Fact(String(localized: "Started at"), model.format.distance(vehicle.startingOdometer)),
        ].compactMap(\.self))
    }
  }

  private func ending(_ snapshot: VehicleSnapshot) -> some View {
    VStack(spacing: Spacing.xs) {
      Button(snapshot.vehicle.archivedAt == nil ? "Archive \(snapshot.vehicle.name)" : "Bring back \(snapshot.vehicle.name)") {
        Task { await model.setArchived(snapshot.vehicle, snapshot.vehicle.archivedAt == nil, closing: dismiss) }
      }
      .buttonStyle(.quiet)
      Button("Delete \(snapshot.vehicle.name)", role: .destructive) { isDeleting = true }.buttonStyle(.quiet(Palette.overdue))
    }
    .frame(maxWidth: .infinity)
    .confirmationDialog("Delete \(snapshot.vehicle.name)?", isPresented: $isDeleting, titleVisibility: .visible) {
      if snapshot.vehicle.archivedAt == nil {
        Button("Archive instead") { Task { await model.setArchived(snapshot.vehicle, true, closing: dismiss) } }
      }
      Button("Delete vehicle and \(snapshot.log.count) entries", role: .destructive) {
        dismiss()
        Task { await model.delete([snapshot.vehicle], notice: String(localized: "\(snapshot.vehicle.name) deleted")) }
      }
    } message: {
      Text("Archiving hides it and keeps its history. Deleting removes everything about it.")
    }
  }
}

extension GarageSnapshot {
  func items(of snapshot: VehicleSnapshot) -> [DueItem] { due.filter { $0.vehicleID == snapshot.id } }
}

extension GarageModel {
  func setArchived(_ vehicle: Vehicle, _ isArchived: Bool, closing sheet: DismissAction? = nil) async {
    var changed = vehicle
    changed.archivedAt = isArchived ? context.now() : nil
    await save(
      [changed], notice: isArchived ? String(localized: "\(vehicle.name) archived") : String(localized: "\(vehicle.name) is back in the garage"),
      undo: { await self.save([vehicle]) }, closing: sheet)
  }
}

/// What the vehicle has cost since it joined the garage.
private struct CostSummary: View {
  @Environment(GarageModel.self) private var model
  let snapshot: VehicleSnapshot

  var body: some View {
    let vehicle = snapshot.vehicle
    let running = snapshot.analysis.runningCost()
    let driven = snapshot.analysis.kilometers(in: nil)
    VStack(alignment: .leading, spacing: Spacing.m) {
      VStack(alignment: .leading, spacing: Spacing.xxs) {
        Text("Total cost since \(model.format.fullDay(vehicle.startedAt.localDate))").font(.subheadline).foregroundStyle(Palette.secondaryText.color)
        Text(model.format.money(snapshot.analysis.spend(), main: vehicle.currency))
          .heroFigure()
          .lineLimit(1)
          .minimumScaleFactor(0.4)
      }
      .accessibilityElement(children: .combine)
      AdaptiveRow {
        if driven > 0 { figure("Distance", model.format.distance(driven, in: vehicle.distanceUnit)) }
        if let running, running.total.minorUnits > 0 {
          figure(vehicle.distanceUnit == .miles ? "Per mile" : "Per kilometre", model.format.costPerDistance(running, in: vehicle.distanceUnit))
        }
      }
      if let running, !running.excluded.isEmpty {
        Text("Leaves out \(running.excluded.map(model.format.money).formatted(.list(type: .and)))")
          .font(.footnote)
          .foregroundStyle(Palette.secondaryText.color)
      }
      if !loans.isEmpty {
        Text("Does not count \(loans.map(model.format.money).formatted(.list(type: .and))) paid on the loan")
          .font(.footnote)
          .foregroundStyle(Palette.secondaryText.color)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// Kept apart, because it buys the vehicle and does not run it.
  private var loans: [Money] { CurrencyTotals(snapshot.loans.flatMap { [$0.paid, $0.fees] }).all.filter { $0.minorUnits > 0 } }

  private func figure(_ title: LocalizedStringKey, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(title).font(.footnote).foregroundStyle(Palette.secondaryText.color)
      Text(value).font(.headline).monospacedDigit()
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

/// Rows under a title, with a button to add one.
private struct DetailSection<Rows: View>: View {
  let title: LocalizedStringKey
  let add: LocalizedStringKey
  let empty: LocalizedStringKey
  let onAdd: () -> Void
  @ViewBuilder let rows: Rows

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.xs) {
      HStack {
        Text(title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
        Spacer()
        Button(add, systemImage: "plus", action: onAdd)
          .labelStyle(.iconOnly)
          .font(.headline)
          .buttonStyle(.quiet)
          // The symbol lines up with the edge of the page. The touch area reaches a little past it.
          .padding(.trailing, -Spacing.s)
      }
      Group(subviews: rows) { subviews in
        if subviews.isEmpty {
          Button(action: onAdd) {
            Text(empty)
              .font(.subheadline)
              .foregroundStyle(Palette.secondaryText.color)
              .multilineTextAlignment(.leading)
              .frame(maxWidth: .infinity, minHeight: minimumTouchTarget, alignment: .topLeading)
              .contentShape(.rect)
          }
          .buttonStyle(.plain)
        } else {
          VStack(spacing: Spacing.xs) {
            ForEach(subviews) { row in
              if row.id != subviews.first?.id { Hairline() }
              row
            }
          }
        }
      }
    }
  }
}

struct LinkRow: View {
  let title: String
  let detail: String
  var isUrgent = false
  let symbol: String
  let color: ThemeColor
  let open: () -> Void

  var body: some View {
    Button(action: open) { LinkLabel(title: title, detail: detail, isUrgent: isUrgent, symbol: symbol, color: color) }.buttonStyle(.plain)
  }
}

/// How a row that leads somewhere looks.
struct LinkLabel: View {
  let title: String
  let detail: String
  var isUrgent = false
  let symbol: String
  let color: ThemeColor

  var body: some View {
    HStack(spacing: Spacing.s) {
      Image(systemName: symbol).font(.title3).foregroundStyle(color.color).frame(minWidth: 36)
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.body.weight(.medium))
        if !detail.isEmpty {
          Text(detail)
            .font(.footnote.weight(isUrgent ? .semibold : .regular))
            .foregroundStyle(isUrgent ? Palette.overdue.color : Palette.secondaryText.color)
        }
      }
      .multilineTextAlignment(.leading)
      Spacer(minLength: 0)
      Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Palette.secondaryText.color).accessibilityHidden(true)
    }
    .frame(minHeight: minimumTouchTarget)
    .contentShape(.rect)
  }
}
