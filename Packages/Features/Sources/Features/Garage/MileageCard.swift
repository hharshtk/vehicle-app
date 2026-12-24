import DesignSystem
import SwiftUI
import VehicleCore

struct MileageCard: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let snapshot: VehicleSnapshot

  var body: some View {
    let mileage = snapshot.analysis.mileage
    Group {
      if case .needsFullFills(let count) = mileage.availability {
        progress(remaining: count)
      } else {
        Button { router.tab = .stats } label: {
          VStack(spacing: Spacing.xxs) {
            if case .notSeparable = mileage.availability { twoFuels } else { figure(mileage) }
          }
          .accessibilityElement(children: .combine)
          .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens Stats")
      }
    }
    .multilineTextAlignment(.center)
  }

  @ViewBuilder private func figure(_ mileage: MileageReport) -> some View {
    if let latest = mileage.latest?.economy, let average = mileage.average {
      let unit = snapshot.vehicle.economyUnit
      let value = model.format.economyValue(latest, in: unit) ?? "–"
      Text(snapshot.vehicle.primaryEnergy == .electric ? "Last charge" : "Last tank")
        .font(.subheadline.weight(.medium))
        .foregroundStyle(Palette.textSecondary.color)
      HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
        Text(value)
          .heroFigure()
          .contentTransition(reduceMotion ? .opacity : .numericText())
          .animation(Motion.count.animation(reduceMotion: reduceMotion), value: value)
        Text(unit.symbol).font(.title3).foregroundStyle(Palette.textSecondary.color)
      }
      .lineLimit(1)
      .minimumScaleFactor(0.55)
      if mileage.segments.filter(\.isValid).count == 1 {
        Text(snapshot.vehicle.primaryEnergy == .electric ? "Your first measured charge" : "Your first measured tank")
          .font(.subheadline.weight(.medium))
      } else {
        let change = latest.improvement(over: average)
        ViewThatFits(in: .horizontal) {
          HStack(spacing: Spacing.xs) {
            changeLabel(change)
            Circle().frame(width: 3, height: 3).accessibilityHidden(true)
            averageLabel(mileage)
          }
          .fixedSize()
          VStack(spacing: Spacing.xxs) {
            changeLabel(change)
            averageLabel(mileage)
          }
        }
        .font(.footnote)
        .foregroundStyle(Palette.textSecondary.color)
      }
    }
  }

  @ViewBuilder private func changeLabel(_ change: Decimal) -> some View {
    let percent = model.format.percent(abs(change))
    Group {
      if abs(change) < 0.005 {
        Label("Same as usual", systemImage: "equal")
      } else if change > 0 {
        Label("\(percent) further than usual", systemImage: "arrow.up.right")
          .foregroundStyle(Palette.good.color)
      } else {
        Label("\(percent) less than usual", systemImage: "arrow.down.right")
      }
    }
    .fontWeight(.semibold)
    .labelIconToTitleSpacing(Spacing.xxs)
  }

  @ViewBuilder private func averageLabel(_ mileage: MileageReport) -> some View {
    if let average = mileage.average, let usual = model.format.economy(average, in: snapshot.vehicle.economyUnit) {
      Text("Average \(usual)")
    }
  }

  private func progress(remaining: Int) -> some View {
    let electric = snapshot.vehicle.primaryEnergy == .electric
    let completed = 2 - remaining
    return VStack(spacing: Spacing.m) {
      VStack(spacing: Spacing.xs) {
        Text(electric ? "\(completed) of 2 charges" : "\(completed) of 2 full tanks")
          .font(.title2.weight(.medium))
        HStack(spacing: Spacing.xxs) {
          ForEach(0..<2) { index in
            Capsule().fill(index < completed ? Palette.data.color : Palette.raised.color)
          }
        }
        .frame(width: 152, height: 5)
        .accessibilityHidden(true)
        Text(electric
          ? "Mileage appears after the second charge to your usual level."
          : "Mileage appears after the second full tank.")
          .font(.subheadline)
          .foregroundStyle(Palette.textSecondary.color)
      }
      .accessibilityElement(children: .combine)
      Button {
        router.sheet = .add(.fuel)
      } label: {
        if snapshot.log.isEmpty {
          Text(electric ? "Add first charge" : "Add first fill-up")
        } else {
          Text(electric ? "Add charge" : "Add fill-up")
        }
      }
      .buttonStyle(.primary)
      .frame(maxWidth: 360)
    }
  }

  @ViewBuilder private var twoFuels: some View {
    Text("Fuel cost").font(.subheadline).foregroundStyle(Palette.textSecondary.color)
    if let cost = snapshot.analysis.energyCost() {
      let unit = snapshot.vehicle.distanceUnit
      let formatted = model.format.costPerDistance(cost, in: unit)
      HStack(alignment: .firstTextBaseline, spacing: Spacing.xxs) {
        if let suffix = formatted.range(of: "/\(unit.symbol)", options: .anchored.union(.backwards)) {
          Text(formatted[..<suffix.lowerBound]).heroFigure()
          Text(formatted[suffix]).font(.title3).foregroundStyle(Palette.textSecondary.color)
        } else {
          Text(formatted).heroFigure()
        }
      }
      .lineLimit(1)
      .minimumScaleFactor(0.5)
      Text("Across both fuels").font(.footnote).foregroundStyle(Palette.textSecondary.color)
    } else {
      Text("One more fill-up to see what each kilometre costs").font(.headline)
    }
  }
}
