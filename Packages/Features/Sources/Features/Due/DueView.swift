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
      .navigationDestination(for: Upkeep.self) { UpkeepDetailView(upkeep: $0) }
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
      ReminderOffer()
      ForEach(DueItem.Urgency.allCases, id: \.self) { urgency in
        let items = model.garage.due.filter { $0.urgency == urgency }
        if !items.isEmpty {
          Section {
            ForEach(items) { item in
              DueRow(item: item, form: $form) { path.append(item.upkeep) }.listRowBackground(Palette.card.color)
            }
          } header: {
            header(urgency)
          }
        }
      }
    }
    .listSectionSpacing(.compact)
    .garageForm()
    .animation(Motion.move.animation(reduceMotion: reduceMotion), value: model.garage.due.map(\.dueOn))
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
    .font(.headline)
    .foregroundStyle(Palette.text.color)
    .textCase(nil)
    .accessibilityAddTraits(.isHeader)
  }

  private var empty: some View {
    ScrollView {
      VStack(spacing: Spacing.m) {
        Image(systemName: "calendar.badge.checkmark").font(.largeTitle).foregroundStyle(Palette.secondaryText.color).padding(.top, Spacing.xl)
        Text("Nothing to remember yet").font(.title2.bold())
        Text("Add what you would rather not keep in your head. It appears here before it is due.")
          .foregroundStyle(Palette.secondaryText.color)
          .multilineTextAlignment(.center)
        if let vehicle = model.current?.vehicle {
          VStack(spacing: Spacing.xs) {
            suggestion("Insurance", "When does it end?", "shield.lefthalf.filled", Palette.documents) { form = .newDocument(vehicle, .insurance) }
            suggestion("Oil change", "Every so many \(vehicle.distanceUnit.symbol) or months", "wrench.and.screwdriver.fill", Palette.service) {
              form = .newPlan(vehicle)
            }
            suggestion("Car cleaner", "Or anyone else you pay regularly", "bubbles.and.sparkles.fill", Palette.cleaning) { form = .newPayment(vehicle) }
          }
          .padding(.top, Spacing.xs)
        }
      }
      .padding(Spacing.m)
      .frame(maxWidth: 640)
      .frame(maxWidth: .infinity)
    }
  }

  private func suggestion(
    _ title: LocalizedStringKey, _ detail: LocalizedStringKey, _ symbol: String, _ color: ThemeColor, open: @escaping () -> Void
  ) -> some View {
    Button(action: open) {
      Card {
        HStack(spacing: Spacing.s) {
          Image(systemName: symbol).font(.title3).foregroundStyle(color.color).frame(minWidth: 36)
          VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(Palette.secondaryText.color)
          }
          Spacer(minLength: 0)
          Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(.tint)
        }
      }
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
    }
  }
}

/// What, when, for which vehicle, and the one thing to do about it.
struct DueRow: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dynamicTypeSize) private var size
  let item: DueItem
  var showsVehicle = true
  @Binding var form: UpkeepForm?
  let open: () -> Void

  var body: some View {
    let text = DueText(item, model)
    let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs)) : AnyLayout(HStackLayout(spacing: Spacing.s))
    layout {
      Button(action: open) {
        HStack(spacing: Spacing.s) {
          mark(text)
          VStack(alignment: .leading, spacing: 2) {
            Text(text.title).font(.body.weight(.medium)).lineLimit(2)
            Text(text.when)
              .font(.footnote.weight(item.urgency == .overdue ? .semibold : .regular))
              .foregroundStyle(item.urgency == .overdue ? Palette.overdue.color : Palette.secondaryText.color)
            if showsVehicle, model.vehicles.count > 1, let name = model.vehicle(item.vehicleID)?.vehicle.name {
              Text(name).font(.footnote).foregroundStyle(Palette.secondaryText.color)
            }
          }
          Spacer(minLength: 0)
        }
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityHint("Shows the details")
      action
    }
    .swipeActions(edge: .trailing) { swipes }
  }

  @ViewBuilder private func mark(_ text: DueText) -> some View {
    if case .service(let plan, let forecast) = item.subject {
      ServiceRing(symbol: plan.item.symbol, left: 1 - forecast.progress, isOverdue: forecast.isOverdue)
    } else {
      CategoryBadge(text.style).frame(minWidth: 44)
    }
  }

  @ViewBuilder private var action: some View {
    switch item.subject {
    case .service(let plan, _): Button("Done") { form = .done(plan) }.buttonStyle(.rowAction)
    case .document(let document): Button("Renewed") { form = .renew(document) }.buttonStyle(.rowAction)
    case .payment(let payment, let period): Button("Paid") { Task { await model.pay(payment, period) } }.buttonStyle(.rowAction)
    }
  }

  @ViewBuilder private var swipes: some View {
    switch item.subject {
    case .service(let plan, _):
      Button("Edit", systemImage: "pencil") { form = .editPlan(plan) }.tint(Palette.service.color)
    case .document(let document):
      Button("Edit", systemImage: "pencil") { form = .editDocument(document) }.tint(Palette.service.color)
    case .payment(let payment, let period):
      Button("Skip", systemImage: "forward.end") { Task { await model.skip(payment, period) } }.tint(Palette.secondaryText.color)
      Button("Amount", systemImage: "pencil") { form = .changeAmount(payment, period) }.tint(Palette.service.color)
    }
  }
}
