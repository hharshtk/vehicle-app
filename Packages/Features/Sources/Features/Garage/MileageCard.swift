import DesignSystem
import SwiftUI
import VehicleCore

/// How far the last tank went, on a dial between the worst and the best one.
struct MileageCard: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let snapshot: VehicleSnapshot

  var body: some View {
    let mileage = snapshot.analysis.mileage
    Button { router.tab = .stats } label: {
      Card {
        switch mileage.availability {
        case .ready: figure(mileage)
        case .needsFullFills(let count): waiting(count)
        case .notSeparable: twoFuels
        }
      }
      .contentShape(.rect(cornerRadius: Radius.card))
    }
    .buttonStyle(.plain)
  }

  @ViewBuilder private func figure(_ mileage: MileageReport) -> some View {
    if let latest = mileage.latest?.economy, let average = mileage.average {
      let dial = Dial(mileage)
      let unit = snapshot.vehicle.economyUnit
      AdaptiveRow {
        MileageGauge(value: dial.latest, average: dial.average)
          .frame(width: 138)
          .animation(Motion.count.animation(reduceMotion: reduceMotion), value: dial.latest)
        VStack(alignment: .leading, spacing: Spacing.xxs) {
          Text("Last tank").font(.footnote).foregroundStyle(Palette.secondaryText.color)
          HStack(alignment: .firstTextBaseline, spacing: Spacing.xxs) {
            Text(model.format.economyValue(latest, in: unit) ?? "–")
              .font(.heroNumber)
              .contentTransition(.numericText())
            Text(unit.symbol).font(.subheadline).foregroundStyle(Palette.secondaryText.color)
          }
          .lineLimit(1)
          .minimumScaleFactor(0.6)
          if mileage.segments.filter(\.isValid).count == 1 {
            Text("Your first measured tank").font(.subheadline.weight(.semibold))
          } else {
            MileageChange(change: latest.improvement(over: average))
            if let usual = model.format.economy(average, in: unit) {
              Text("Average \(usual)").font(.footnote).foregroundStyle(Palette.secondaryText.color)
            }
          }
        }
      }
      .accessibilityElement(children: .combine)
    }
  }

  private func waiting(_ count: Int) -> some View {
    AdaptiveRow {
      MileageGauge(value: nil).frame(width: 120)
      VStack(alignment: .leading, spacing: Spacing.xxs) {
        Text("Mileage").font(.footnote).foregroundStyle(Palette.secondaryText.color)
        Text(waitingText(count)).font(.headline)
      }
    }
    .accessibilityElement(children: .combine)
  }

  private func waitingText(_ count: Int) -> LocalizedStringKey {
    switch (snapshot.vehicle.primaryEnergy == .electric, count) {
    case (false, 1): "One more full tank to see your mileage"
    case (false, _): "Two full tanks to see your mileage"
    case (true, 1): "One more charge to your usual level to see your mileage"
    case (true, _): "Two charges to your usual level to see your mileage"
    }
  }

  /// One odometer cannot split the distance between two fuels, so this shows the cost instead.
  private var twoFuels: some View {
    VStack(alignment: .leading, spacing: Spacing.xxs) {
      Label("Fuel cost", systemImage: "fuelpump.fill").font(.footnote).foregroundStyle(Palette.secondaryText.color)
      if let cost = snapshot.analysis.energyCost() {
        Text(model.format.costPerDistance(cost, in: snapshot.vehicle.distanceUnit)).font(.heroNumber)
        Text("Across both fuels").font(.footnote).foregroundStyle(Palette.secondaryText.color)
      } else {
        Text("One more fill-up to see what each kilometre costs").font(.headline)
      }
    }
    .accessibilityElement(children: .combine)
  }
}

/// "6% further than usual", with an arrow that means the same thing in every unit.
struct MileageChange: View {
  @Environment(GarageModel.self) private var model
  let change: Decimal

  var body: some View {
    let percent = model.format.percent(abs(change))
    Group {
      if abs(change) < Decimal(string: "0.005") ?? 0 {
        Label("Same as usual", systemImage: "equal")
      } else if change > 0 {
        Label("\(percent) further than usual", systemImage: "arrow.up.right")
      } else {
        Label("\(percent) less than usual", systemImage: "arrow.down.right")
      }
    }
    .font(.subheadline.weight(.semibold))
    .labelIconToTitleSpacing(Spacing.xxs)
  }
}

/// Places tanks on the gauge. Better tanks are always further right.
struct Dial {
  let latest: Double
  let average: Double

  init(_ mileage: MileageReport) {
    func change(_ segment: MileageSegment?) -> Double {
      guard let economy = segment?.economy, let average = mileage.average else { return 0 }
      return NSDecimalNumber(decimal: economy.improvement(over: average)).doubleValue
    }
    // Some room at both ends, and at least 5%, so a tiny difference does not swing the needle.
    let low = min(change(mileage.worst) * 1.2, -0.05)
    let high = max(change(mileage.best) * 1.2, 0.05)
    latest = (change(mileage.latest) - low) / (high - low)
    average = -low / (high - low)
  }
}
