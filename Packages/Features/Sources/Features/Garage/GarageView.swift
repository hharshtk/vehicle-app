import DesignSystem
import SwiftUI
import VehicleCore

struct GarageView: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router

  var body: some View {
    NavigationStack {
      Group {
        if let snapshot = model.current { GarageContent(snapshot: snapshot) } else { NoVehicleInUse() }
      }
      .navigationTitle(model.current?.vehicle.name ?? String(localized: "Garage"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbarTitleMenu { VehicleMenu() }
      .toolbar {
        if let current = model.current {
          ToolbarItem(placement: .topBarLeading) {
            Button("Vehicle details", systemImage: "info") { router.sheet = .vehicle(current.id) }
          }
        }
        ToolbarItem(placement: .topBarTrailing) {
          Button("Settings", systemImage: "gearshape") { router.sheet = .settings }
        }
      }
    }
  }
}

private struct VehicleMenu: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router

  var body: some View {
    Picker("Vehicle", selection: Binding { model.current?.id } set: { model.preferences.vehicleOnStage = $0 }) {
      ForEach(model.vehicles) { Text($0.vehicle.name).tag(Optional($0.id)) }
    }
    .pickerStyle(.inline)
    Button("Add vehicle", systemImage: "plus") { router.sheet = .newVehicle }
  }
}

private struct GarageContent: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let snapshot: VehicleSnapshot

  var body: some View {
    ScrollView {
      VStack(spacing: 0) {
        StageView(vehicles: model.vehicles)
          .containerRelativeFrame(.vertical) { height, _ in min(max(height * 0.44, 260), 420) }
        VStack(spacing: Spacing.m) {
          OdometerRow(snapshot: snapshot)
          if snapshot.log.isEmpty { FirstEntryCard(snapshot: snapshot) } else { figures }
        }
        .padding(Spacing.m)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .background(Palette.background.color)
        .animation(Motion.move.animation(reduceMotion: reduceMotion), value: snapshot.id)
      }
    }
    .background {
      // Shows behind the bar, and when the page is pulled past an end.
      VStack(spacing: 0) {
        snapshot.stage.wall.color
        Palette.background.color
      }
      .ignoresSafeArea()
    }
  }

  @ViewBuilder private var figures: some View {
    MileageCard(snapshot: snapshot)
    AdaptiveRow {
      SpendCard(snapshot: snapshot)
      NextDueCard(item: snapshot.nextDue)
    }
    .fixedSize(horizontal: false, vertical: true)
    RecentCard(snapshot: snapshot)
  }
}

private struct NoVehicleInUse: View {
  @Environment(Router.self) private var router

  var body: some View {
    ContentUnavailableView {
      Label("Every vehicle is archived", systemImage: "archivebox")
    } description: {
      Text("Add a vehicle, or bring one back from Settings.")
    } actions: {
      Button("Add vehicle") { router.sheet = .newVehicle }.buttonStyle(.primary).fixedSize()
    }
    .background(Palette.background.color)
  }
}

// MARK: Below the vehicle

private struct OdometerRow: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  let snapshot: VehicleSnapshot

  var body: some View {
    let unit = snapshot.vehicle.distanceUnit
    let reading = snapshot.analysis.odometer ?? snapshot.vehicle.startingOdometer
    let value = reading.value(in: unit).rounded(0, .down)
    HStack(alignment: .bottom) {
      VStack(alignment: .leading, spacing: Spacing.xs) {
        Text("Odometer").font(.footnote).foregroundStyle(Palette.secondaryText.color)
        OdometerReadout(NSDecimalNumber(decimal: value).intValue, unit: unit.symbol)
      }
      .accessibilityElement()
      .accessibilityLabel("Odometer")
      .accessibilityValue(model.format.distance(reading.kilometers, in: unit))
      Spacer(minLength: Spacing.xs)
      Button("Update odometer", systemImage: "pencil") { router.sheet = .add(.odometer) }
        .labelStyle(.iconOnly)
        .font(.headline)
        .buttonStyle(.quiet)
        .background(Palette.card.color, in: .circle)
    }
    .padding(.horizontal, Spacing.xxs)
  }
}

private struct FirstEntryCard: View {
  @Environment(Router.self) private var router
  let snapshot: VehicleSnapshot

  var body: some View {
    let isElectric = snapshot.vehicle.primaryEnergy == .electric
    Card {
      VStack(spacing: Spacing.m) {
        AdaptiveRow {
          MileageGauge(value: nil).frame(width: 116)
          VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(isElectric ? "Your first charge starts the count" : "Your first full tank starts the count").font(.headline)
            Text(
              isElectric
                ? "Mileage appears after the second charge to your usual level."
                : "Mileage appears after the second full tank. It is measured, never guessed."
            )
            .font(.subheadline)
            .foregroundStyle(Palette.secondaryText.color)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        Button(isElectric ? "Add first charge" : "Add first fill-up") { router.sheet = .add(.fuel) }.buttonStyle(.primary)
      }
    }
  }
}

private struct SpendCard: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  let snapshot: VehicleSnapshot

  var body: some View {
    Button { router.tab = .log } label: {
      SmallCard(title: "This month", symbol: "creditcard.fill") {
        Text(model.format.money(snapshot.monthSpend, main: snapshot.vehicle.currency))
          .font(.cardNumber)
          .lineLimit(2)
          .minimumScaleFactor(0.6)
          .contentTransition(.numericText())
        Text("spent").font(.footnote).foregroundStyle(Palette.secondaryText.color)
      }
    }
    .buttonStyle(.plain)
  }
}

private struct NextDueCard: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  let item: DueItem?

  var body: some View {
    let text = item.map { DueText($0, model) }
    Button { router.tab = .due } label: {
      SmallCard(title: "Next", symbol: text?.style.symbol ?? "calendar") {
        if let item, let text {
          Text(text.title).font(.headline).lineLimit(2)
          Text(text.when)
            .font(.footnote.weight(item.urgency == .overdue ? .semibold : .regular))
            .foregroundStyle(item.urgency == .overdue ? Palette.overdue.color : Palette.secondaryText.color)
        } else {
          Text("Nothing due").font(.headline)
          Text("Add insurance, services or a cleaner").font(.footnote).foregroundStyle(Palette.secondaryText.color)
        }
      }
    }
    .buttonStyle(.plain)
  }
}

/// Half-width card. Cards next to each other share the height of the taller one.
struct SmallCard<Content: View>: View {
  let title: LocalizedStringKey
  let symbol: String
  @ViewBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.xxs) {
      Label(title, systemImage: symbol)
        .font(.footnote)
        .foregroundStyle(Palette.secondaryText.color)
        .padding(.bottom, Spacing.xxs)
      content
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .padding(Spacing.m)
    .background(Palette.card.color, in: .rect(cornerRadius: Radius.card))
    .contentShape(.rect(cornerRadius: Radius.card))
    .accessibilityElement(children: .combine)
  }
}

private struct RecentCard: View {
  @Environment(Router.self) private var router
  let snapshot: VehicleSnapshot

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.xs) {
      HStack {
        Text("Recent").font(.title3.bold()).accessibilityAddTraits(.isHeader)
        Spacer()
        Button("See all") { router.tab = .log }.font(.subheadline).buttonStyle(.quiet)
      }
      .padding(.horizontal, Spacing.xxs)
      Card {
        VStack(spacing: Spacing.s) {
          ForEach(snapshot.log.prefix(3)) { item in
            if item.id != snapshot.log.first?.id { Divider() }
            Button { router.sheet = .detail(item) } label: { LogRow(item: item) }.buttonStyle(.plain)
          }
        }
      }
    }
  }
}
