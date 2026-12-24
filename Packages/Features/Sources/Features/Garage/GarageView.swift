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
  @Environment(Router.self) private var router
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let snapshot: VehicleSnapshot

  var body: some View {
    ScrollView {
      VStack(spacing: 0) {
        StageView(snapshot: snapshot)
          .containerRelativeFrame(.vertical) { height, _ in StageView.height(in: height) }
        VStack(spacing: Spacing.l) {
          VStack(spacing: Spacing.xxs) {
            MileageCard(snapshot: snapshot)
            OdometerRow(snapshot: snapshot)
          }
          if !snapshot.log.isEmpty || snapshot.nextDue != nil { GarageSummary(snapshot: snapshot) }
          if !snapshot.log.isEmpty { recent }
        }
        .monospacedDigit()
        .padding(.horizontal, Spacing.margin)
        .padding(.bottom, Spacing.xl)
        .frame(maxWidth: 640)
        .animation(Motion.move.animation(reduceMotion: reduceMotion), value: snapshot.id)
      }
    }
    .scrollIndicators(.hidden)
    .background(Palette.canvas.color.ignoresSafeArea())
  }

  private var recent: some View {
    VStack(spacing: Spacing.xs) {
      HStack {
        Text("Recent").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
        Spacer()
        Button { router.tab = .log } label: {
          HStack(spacing: Spacing.xxs) {
            Text("See all")
            Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
          }
        }
        .font(.subheadline)
        .buttonStyle(.quiet(Palette.textSecondary))
      }
      ForEach(snapshot.log.prefix(3)) { item in
        if item.id != snapshot.log.first?.id { Palette.hairline.frame(height: 1) }
        Button { router.sheet = .detail(item) } label: {
          LogRow(item: item).padding(.vertical, Spacing.xxs)
        }
        .buttonStyle(.plain)
        .zoomSource(ZoomID(tab: .garage, item: item.id.uuidString))
      }
    }
  }
}

private struct NoVehicleInUse: View {
  @Environment(Router.self) private var router

  var body: some View {
    ContentUnavailableView {
      Label("Every vehicle is archived", systemImage: "archivebox")
    } description: {
      Text("Add a vehicle, or bring one back from Settings.").foregroundStyle(Palette.textSecondary.color)
    } actions: {
      Button("Add vehicle") { router.sheet = .newVehicle }.buttonStyle(.primary).fixedSize()
    }
    .background(Palette.canvas.color)
  }
}

private struct OdometerRow: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.dynamicTypeSize) private var typeSize
  let snapshot: VehicleSnapshot

  var body: some View {
    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Spacing.xxs)) : AnyLayout(HStackLayout(spacing: Spacing.xs))
    let unit = snapshot.vehicle.distanceUnit
    let reading = snapshot.analysis.odometer ?? snapshot.vehicle.startingOdometer
    let value = model.format.number(reading.value(in: unit).rounded(0, .down)) + "\u{00A0}" + unit.symbol
    Button { router.sheet = .add(.odometer) } label: {
      layout {
        Text("Odometer")
        Text(value)
          .foregroundStyle(Palette.textPrimary.color)
          .fontWeight(.medium)
          .contentTransition(reduceMotion ? .opacity : .numericText())
          .animation(Motion.count.animation(reduceMotion: reduceMotion), value: value)
        Image(systemName: "pencil").font(.body)
      }
      .font(.subheadline)
    }
    .buttonStyle(.quiet(Palette.textSecondary))
    .accessibilityLabel("Update odometer")
    .accessibilityValue(value)
  }
}

private struct GarageSummary: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let snapshot: VehicleSnapshot

  var body: some View {
    let stacked = typeSize.isAccessibilitySize
    let layout = stacked ? AnyLayout(VStackLayout(spacing: Spacing.m)) : AnyLayout(HStackLayout(spacing: Spacing.margin))
    layout {
      Button { router.tab = .log } label: {
        VStack(alignment: .leading, spacing: Spacing.xs) {
          Label("Spent this month", systemImage: "creditcard")
          let spent = model.format.money(snapshot.monthSpend, main: snapshot.vehicle.currency)
          Text(spent)
            .font(.cardNumber)
            .foregroundStyle(Palette.textPrimary.color)
            .minimumScaleFactor(0.75)
            .contentTransition(reduceMotion ? .opacity : .numericText())
            .animation(Motion.count.animation(reduceMotion: reduceMotion), value: spent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(.rect)
      }
      Palette.hairline.frame(width: stacked ? nil : 1, height: stacked ? 1 : nil)
      Button { router.tab = .due } label: {
        VStack(alignment: .leading, spacing: Spacing.xs) {
          Label("Next due", systemImage: "calendar")
          if let item = snapshot.nextDue {
            let text = DueText(item, model)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
              Text(text.title).font(.headline).foregroundStyle(Palette.textPrimary.color)
              Text(text.when)
                .foregroundStyle(item.urgency == .overdue ? Palette.critical.color :
                  item.urgency == .week ? Palette.warning.color : Palette.textSecondary.color)
            }
          } else {
            Text("Nothing due").font(.headline).foregroundStyle(Palette.textPrimary.color)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(.rect)
      }
    }
    .font(.footnote)
    .labelIconToTitleSpacing(Spacing.xs)
    .foregroundStyle(Palette.textSecondary.color)
    .buttonStyle(.plain)
    .fixedSize(horizontal: false, vertical: true)
    .padding(.vertical, Spacing.margin)
    .overlay(alignment: .top) { Palette.hairline.frame(height: 1) }
    .overlay(alignment: .bottom) { Palette.hairline.frame(height: 1) }
  }
}
