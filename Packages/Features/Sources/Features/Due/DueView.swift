import DesignSystem
import SwiftUI
import VehicleCore

/// Everything that will need the owner, most urgent first. Each row has one action.
struct DueView: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var form: UpkeepForm?
  @State private var path: [Upkeep] = []

  var body: some View {
    NavigationStack(path: $path) {
      Group {
        if model.garage.due.isEmpty { empty } else { list }
      }
      .background(Palette.background.color)
      .navigationTitle("Due")
      .toolbarTitleDisplayMode(.inlineLarge)
      .navigationDestination(for: Upkeep.self) { upkeep in
        if case .loanSchedule = upkeep {
          UpkeepDetailView(upkeep: upkeep)
        } else {
          UpkeepDetailView(upkeep: upkeep).zooms(from: ZoomID(tab: .due, item: "\(upkeep)"))
        }
      }
      .toolbar {
        if let vehicle = model.current?.vehicle {
          ToolbarItem(placement: .topBarTrailing) { AddUpkeepMenu(vehicle: vehicle, form: $form) }
        }
      }
    }
    .upkeepForms($form)
    #if DEBUG
      .onAppear { if path.isEmpty { path = Self.openedFromLaunchArguments(model) } }
    #endif
  }

  private var list: some View {
    List {
      section(.overdue)
      section(.week)
      // After what is urgent, so it never pushes a late service off the screen.
      ReminderOffer()
      section(.month)
      section(.later)
    }
    .listStyle(.plain)
    .contentMargins(.top, 0, for: .scrollContent)
    .garageForm()
    .animation(Motion.move.animation(reduceMotion: reduceMotion), value: model.garage.due.map(\.dueOn))
  }

  @ViewBuilder private func section(_ urgency: DueItem.Urgency) -> some View {
    let items = model.garage.due.filter { $0.urgency == urgency }
    if !items.isEmpty {
      Section {
        ForEach(items) { item in
          DueRow(item: item, form: $form) { path.append(item.upkeep) }
            .zoomSource(ZoomID(tab: .due, item: "\(item.upkeep)"))
            .plainRow()
        }
      } header: {
        header(urgency)
      }
    }
  }

  @ViewBuilder private func header(_ urgency: DueItem.Urgency) -> some View {
    Group {
      switch urgency {
      case .overdue: Label("Overdue", systemImage: "exclamationmark.circle.fill").foregroundStyle(Palette.overdue.color)
      case .week: Text("Next 7 days")
      case .month: Text("Next 30 days")
      case .later: Text("Later")
      }
    }
    .font(.subheadline.weight(.semibold))
    .foregroundStyle(Palette.textSecondary.color)
    .textCase(nil)
    .listRowInsets(.horizontal, Spacing.margin)
    .accessibilityAddTraits(.isHeader)
  }

  private var empty: some View {
    ScrollView {
      VStack(spacing: Spacing.m) {
        Image(systemName: "calendar.badge.checkmark").font(.largeTitle).foregroundStyle(Palette.secondaryText.color).padding(.top, Spacing.xl)
        Text("Nothing to remember yet").font(.title2.weight(.semibold))
        Text("Add what you would rather not keep in your head. It appears here before it is due.")
          .foregroundStyle(Palette.secondaryText.color)
          .multilineTextAlignment(.center)
        if let vehicle = model.current?.vehicle {
          VStack(spacing: Spacing.xs) {
            suggestion("Insurance", "When does it end?", "shield.lefthalf.filled") { form = .newDocument(vehicle, .insurance) }
            Hairline()
            suggestion("Oil change", "Every so many \(vehicle.distanceUnit.symbol) or months", "wrench.and.screwdriver.fill") { form = .newPlan(vehicle) }
            Hairline()
            suggestion("Car cleaner", "Or anyone else you pay regularly", "bubbles.and.sparkles.fill") { form = .newPayment(vehicle) }
            Hairline()
            suggestion("Loan", "See what is left and when it ends", "banknote.fill") { form = .newLoan(vehicle) }
          }
          .padding(.top, Spacing.m)
        }
      }
      .padding(Spacing.margin)
      .frame(maxWidth: 640)
      .frame(maxWidth: .infinity)
    }
  }

  private func suggestion(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, _ symbol: String, open: @escaping () -> Void) -> some View {
    Button(action: open) {
      HStack(spacing: Spacing.s) {
        Image(systemName: symbol).font(.title3).foregroundStyle(Palette.textSecondary.color).frame(minWidth: 36)
        VStack(alignment: .leading, spacing: 2) {
          Text(title).font(.body.weight(.medium))
          Text(detail).font(.footnote).foregroundStyle(Palette.textSecondary.color)
        }
        .multilineTextAlignment(.leading)
        Spacer(minLength: 0)
        Image(systemName: "plus").font(.headline).foregroundStyle(Palette.textSecondary.color)
      }
      .frame(minHeight: minimumTouchTarget + Spacing.s)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
  }
}

struct AddUpkeepMenu: View {
  let vehicle: Vehicle
  @Binding var form: UpkeepForm?

  var body: some View {
    Menu("Add", systemImage: "plus") {
      Button("Document", systemImage: "doc.text") { form = .newDocument(vehicle, .insurance) }
      Button("Service plan", systemImage: "wrench.and.screwdriver") { form = .newPlan(vehicle) }
      Button("Recurring payment", systemImage: "arrow.triangle.2.circlepath") { form = .newPayment(vehicle) }
      Button("Loan", systemImage: "banknote") { form = .newLoan(vehicle) }
    }
  }
}

/// How long is left, what it is, and the one thing to do about it.
struct DueRow: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dynamicTypeSize) private var size
  @ScaledMetric(relativeTo: .title) private var countdownWidth = 68.0
  let item: DueItem
  var showsVehicle = true
  @Binding var form: UpkeepForm?
  let open: () -> Void

  var body: some View {
    let text = DueText(item, model)
    let isLarge = size.isAccessibilitySize
    let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs)) : AnyLayout(HStackLayout(spacing: Spacing.s))
    let vehicle = showsVehicle && model.vehicles.count > 1 ? model.vehicle(item.vehicleID)?.vehicle.name : nil
    let detail = [text.detail, vehicle ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    layout {
      Button(action: open) {
        layout {
          countdown(text.left).frame(width: isLarge ? nil : countdownWidth, alignment: .leading)
          VStack(alignment: .leading, spacing: 2) {
            Text(text.title).font(.body.weight(.medium)).lineLimit(2)
            if !detail.isEmpty {
              Text(detail).font(.footnote).foregroundStyle(Palette.textSecondary.color).lineLimit(isLarge ? nil : 3)
            }
          }
          if !isLarge { Spacer(minLength: 0) }
        }
        .frame(minHeight: minimumTouchTarget + Spacing.xs)
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityLabel([text.title, text.when, vehicle].compactMap(\.self).joined(separator: ", "))
      .accessibilityHint("Shows the details")
      action
    }
    .swipeActions(edge: .trailing) { swipes }
  }

  private func countdown(_ left: (value: String, unit: String)) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(left.value).font(.title.weight(.medium)).monospacedDigit().foregroundStyle(item.urgency.color)
      if !left.unit.isEmpty { Text(left.unit).font(.caption.weight(.medium)).foregroundStyle(item.urgency.unitColor) }
    }
    .lineLimit(1)
    .minimumScaleFactor(0.6)
  }

  @ViewBuilder private var action: some View {
    switch item.subject {
    case .service(let plan, _): Button("Done") { form = .done(plan) }.buttonStyle(.rowAction)
    case .document(let document): Button("Renewed") { form = .renew(document) }.buttonStyle(.rowAction)
    case .payment(let payment, let period): Button("Paid") { Task { await model.pay(payment, period) } }.buttonStyle(.rowAction)
    case .loan(let report, let line):
      if report.loan.isAutomatic {
        Text("Automatic").font(.footnote).foregroundStyle(Palette.textSecondary.color)
      } else {
        Button("Paid") { Task { await model.pay(report, line) } }.buttonStyle(.rowAction)
      }
    }
  }

  @ViewBuilder private var swipes: some View {
    switch item.subject {
    case .service(let plan, _):
      Button("Edit", systemImage: "pencil") { form = .editPlan(plan) }.tint(Palette.textSecondary.color)
    case .document(let document):
      Button("Edit", systemImage: "pencil") { form = .editDocument(document) }.tint(Palette.textSecondary.color)
    case .payment(let payment, let period):
      Button("Skip", systemImage: "forward.end") { Task { await model.skip(payment, period) } }.tint(Palette.textSecondary.color)
      Button("Amount", systemImage: "pencil") { form = .changeAmount(payment, period) }.tint(Palette.textSecondary.color)
    case .loan(let report, _):
      Button("Edit", systemImage: "pencil") { form = .editLoan(report) }.tint(Palette.textSecondary.color)
    }
  }
}

extension DueItem.Urgency {
  /// Late is critical and soon is a warning. The words next to it always say so too.
  var color: Color {
    switch self {
    case .overdue: Palette.critical.color
    case .week: Palette.warning.color
    case .month, .later: Palette.textPrimary.color
    }
  }

  /// The word after the number is quieter, unless the number is urgent.
  var unitColor: Color {
    switch self {
    case .overdue, .week: color
    case .month, .later: Palette.textSecondary.color
    }
  }
}
