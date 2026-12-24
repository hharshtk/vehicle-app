import DesignSystem
import Foundation
import Observation
import SwiftUI
import VehicleCore

/// An odometer reading while it is typed, checked against the readings around it.
@MainActor @Observable
final class OdometerInput {
  var text: String
  var moment: Moment
  let unit: DistanceUnit
  let isRequired: Bool

  /// The owner says the odometer itself was changed.
  var isReplaced = false {
    didSet { if isReplaced && !oldValue { prefillReplacement() } }
  }
  var oldFinal = ""
  var newStart = "0"

  private let timeline: OdometerTimeline
  private let recordID: UUID?
  private let format: Format

  init(
    _ vehicle: VehicleSnapshot, reading: Distance? = nil, moment: Moment, replacing recordID: UUID? = nil,
    isRequired: Bool = true, format: Format
  ) {
    text = reading.map { format.editable($0.value) } ?? ""
    unit = reading?.unit ?? vehicle.vehicle.distanceUnit
    self.moment = moment
    self.isRequired = isRequired
    timeline = vehicle.analysis.timeline
    self.recordID = recordID
    self.format = format
  }

  var distance: Distance? { format.decimal(from: text).map { Distance($0, unit) } }

  var previous: Distance? { timeline.reading(before: moment, ignoring: recordID)?.reading }

  /// Distance since the previous reading, in the unit of this field.
  var since: Decimal? {
    guard let distance, let previous, !isReplaced else { return nil }
    return distance.value - previous.value(in: unit)
  }

  var problem: OdometerTimeline.Problem? {
    distance.flatMap { timeline.check($0, at: moment, replacing: recordID) }
  }

  var isReady: Bool {
    guard let distance else { return !isRequired && text.trimmingCharacters(in: .whitespaces).isEmpty }
    guard let problem else { return true }
    guard isReplaced, let old = format.decimal(from: oldFinal), let new = format.decimal(from: newStart) else { return false }
    let (oldReading, newReading) = (Distance(old, unit), Distance(new, unit))
    return problem.isLowerThanEarlier
      ? oldReading.kilometers >= problem.neighbor.reading.kilometers && newReading.kilometers <= distance.kilometers
      : oldReading.kilometers >= distance.kilometers && newReading.kilometers <= problem.neighbor.reading.kilometers
  }

  /// The record that joins the old and the new odometer, one second before the first reading of the new one.
  func replacement(for vehicleID: UUID) -> OdometerReading? {
    guard isReplaced, let problem, let old = format.decimal(from: oldFinal), let new = format.decimal(from: newStart) else {
      return nil
    }
    let first = problem.isLowerThanEarlier ? moment : problem.neighbor.moment
    return OdometerReading(
      vehicleID: vehicleID, moment: Moment(date: first.date.addingTimeInterval(-1), timeZoneID: first.timeZoneID),
      kind: .replacement(oldFinal: Distance(old, unit), newStart: Distance(new, unit)))
  }

  private func prefillReplacement() {
    guard let problem else { return }
    oldFinal = problem.isLowerThanEarlier ? format.editable(problem.neighbor.reading.value(in: unit).rounded(1)) : text
    newStart = "0"
  }
}

/// The odometer field with the last reading, the distance since then and help when they do not fit.
struct OdometerInputView: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Bindable var input: OdometerInput
  @FocusState private var isFocused: Bool
  /// The number this form is about, rather than one line among others.
  var isHero = false
  var focusesFirst = false

  var body: some View {
    let title = input.isRequired ? String(localized: "Odometer") : String(localized: "Odometer (optional)")
    VStack(alignment: .leading, spacing: isHero ? 0 : Spacing.xxs) {
      Group {
        if isHero {
          HeroField(title: title, text: $input.text, unit: input.unit.symbol, prompt: prompt)
        } else {
          NumberRow(title: title, text: $input.text, unit: input.unit.symbol, prompt: prompt)
        }
      }
      .focused($isFocused)
      .onTapGesture { isFocused = true }
      if input.problem == nil {
        context
      } else {
        conflict
      }
    }
    .onAppear { if focusesFirst { isFocused = true } }
  }

  private var prompt: String {
    input.previous.map { model.format.editable($0.value(in: input.unit).rounded(0, .down)) } ?? "0"
  }

  @ViewBuilder private var context: some View {
    if let previous = input.previous {
      HStack(spacing: Spacing.xs) {
        Text("Last \(model.format.distance(previous))")
        if let since = input.since, since > 0 {
          Text("+\(model.format.number(since, 0...1)) \(input.unit.symbol)")
            .fontWeight(.semibold)
            .foregroundStyle(Palette.text.color)
            .contentTransition(.numericText())
          if since > 5_000 { Label("Is that right?", systemImage: "questionmark.circle") }
        }
      }
      .font(.subheadline)
      .foregroundStyle(Palette.secondaryText.color)
      .animation(Motion.count.animation(reduceMotion: reduceMotion), value: input.since)
    }
  }

  @ViewBuilder private var conflict: some View {
    if let problem = input.problem {
      let reading = model.format.distance(problem.neighbor.reading)
      let day = model.format.day(problem.neighbor.moment.localDate, today: model.context.today)
      VStack(alignment: .leading, spacing: Spacing.s) {
        Label {
          Text(
            problem.isLowerThanEarlier
              ? "This is lower than \(reading) on \(day)." : "This is higher than \(reading) on \(day).")
        } icon: {
          Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.overdue.color)
        }
        .font(.subheadline)
        if input.isReplaced {
          VStack(spacing: Spacing.xs) {
            NumberRow(title: String(localized: "Old odometer ended at"), text: $input.oldFinal, unit: input.unit.symbol)
            NumberRow(title: String(localized: "New one started at"), text: $input.newStart, unit: input.unit.symbol)
          }
          Button("It was not replaced") { input.isReplaced = false }.font(.subheadline).buttonStyle(.quiet)
        } else {
          HStack(spacing: Spacing.xs) {
            Button("Fix the reading") { isFocused = true }.buttonStyle(.rowAction)
            Button("Odometer was replaced") { input.isReplaced = true }.buttonStyle(.rowAction)
          }
        }
      }
      .padding(Spacing.s)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Palette.overdue.color.opacity(0.1), in: .rect(cornerRadius: Radius.control))
    }
  }
}
