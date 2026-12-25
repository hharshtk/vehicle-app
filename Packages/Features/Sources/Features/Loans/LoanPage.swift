import DesignSystem
import Garage3D
import SwiftUI
import VehicleCore

/// One loan on its own, opened from Garage.
struct LoanSheet: View {
  let loanID: UUID

  var body: some View {
    NavigationStack {
      UpkeepDetailView(upkeep: .loan(loanID))
        .toolbar { CloseButton() }
        .navigationDestination(for: Upkeep.self) { UpkeepDetailView(upkeep: $0) }
    }
  }
}

/// What is left, what was paid and when it ends.
struct LoanPage: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// An extra payment that is only tried out.
  @State private var extra: Money?
  let report: LoanReport
  @Binding var form: UpkeepForm?

  private var words: LoanWords { model.format.loanWords }

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.xl) {
      VStack(alignment: .leading, spacing: Spacing.l) {
        hero
        if let vehicle = model.vehicle(report.loan.vehicleID) { LoanRoad(report: report, look: vehicle.look) }
      }
      if report.isFinished {
        ClosingList(loan: report.loan)
      } else if let next = report.next {
        NextInstalment(report: report, line: next)
      }
      if report.paid.minorUnits > 0, report.interestPaid.minorUnits >= 0 { MoneySplit(report: report) }
      if !report.isFinished {
        let plan = extra.flatMap { report.planning(extra: $0) }
        ChartSection(title: "How it gets smaller", finding: finding) { LoanChart(report: report, plan: plan) }
        if !report.suggestedExtras.isEmpty { WhatIf(report: report, plan: plan, extra: $extra, form: $form) }
      }
      LoanFacts(report: report)
      more
      VStack(alignment: .leading, spacing: Spacing.xs) {
        if !report.isFinished { Text("Your bank may count a little differently, so what is left is an estimate until you match it.") }
        Text(words.keptApart)
      }
      .font(.footnote)
      .foregroundStyle(Palette.textSecondary.color)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .monospacedDigit()
    // What was tried out no longer fits once something was paid.
    .onChange(of: report.balance) { extra = nil }
  }

  // MARK: Parts

  private var hero: some View {
    let left = model.format.wholeMoney(report.isFinished ? report.paid : report.balance)
    return VStack(alignment: .leading, spacing: 0) {
      Text(report.isFinished ? "Paid off, in total" : "Left to pay").font(.subheadline).foregroundStyle(Palette.textSecondary.color)
      Text(left)
        .heroFigure()
        .lineLimit(1)
        .minimumScaleFactor(0.4)
        .contentTransition(reduceMotion ? .opacity : .numericText())
        .animation(Motion.count.animation(reduceMotion: reduceMotion), value: left)
      Text(ending).font(.subheadline).foregroundStyle(Palette.textSecondary.color)
    }
    .accessibilityElement(children: .combine)
  }

  private var ending: String {
    if let day = report.finishedOn { return String(localized: "The last payment was on \(model.format.fullDay(day))") }
    guard let end = report.endsOn else { return String(localized: "The monthly payment does not cover the interest") }
    return String(localized: "Loan-free in \(model.format.month(end)) · \(words.left(report.openCount))")
  }

  private var finding: String {
    if let half = report.halfwayOn { return String(localized: "Half of it is paid back in \(model.format.month(half)).") }
    return String(localized: "More than half is paid back.")
  }

  private var more: some View {
    VStack(alignment: .leading, spacing: Spacing.xs) {
      NavigationLink(value: Upkeep.loanSchedule(report.id)) {
        LinkLabel(
          title: words.all, detail: String(localized: "\(report.paidCount) of \(report.lines.count) paid, with the interest in each"),
          symbol: "list.bullet", color: Palette.textSecondary)
      }
      .buttonStyle(.plain)
      if !report.isFinished {
        Hairline()
        LinkRow(
          title: String(localized: "Match with the bank"), detail: matched ?? String(localized: "Type what your statement says is left"),
          symbol: "building.columns.fill", color: Palette.textSecondary
        ) { form = .matchBalance(report) }
        Hairline()
        LinkRow(
          title: String(localized: "Pay it off"), detail: String(localized: "When you pay everything that is left at once"), symbol: "flag.checkered",
          color: Palette.textSecondary
        ) { form = .payExtra(report, isPayoff: true) }
      }
      ForEach(report.entries.filter { $0.kind != .instalment }.sorted { ($0.on, $0.stamp.createdAt) > ($1.on, $1.stamp.createdAt) }) { entry in
        Hairline()
        LinkRow(title: title(entry), detail: detail(entry), symbol: symbol(entry), color: Palette.textSecondary) {
          form = entry.kind == .balance ? .matchBalance(report, entry) : .editExtra(report, entry)
        }
      }
    }
  }

  private var matched: String? {
    report.entries.filter { $0.kind == .balance }.map(\.on).max().map { String(localized: "Last matched on \(model.format.fullDay($0))") }
  }

  private func title(_ entry: LoanEntry) -> String {
    let amount = model.format.money(entry.amount)
    return switch entry.kind {
    case .payoff: String(localized: "\(amount) to pay it off")
    case .balance: String(localized: "\(amount) left, says the bank")
    default: String(localized: "\(amount) paid extra")
    }
  }

  private func detail(_ entry: LoanEntry) -> String {
    [model.format.fullDay(entry.on), entry.fee.map { String(localized: "\(model.format.money($0)) fee") }].compactMap(\.self).joined(separator: " · ")
  }

  private func symbol(_ entry: LoanEntry) -> String {
    switch entry.kind {
    case .payoff: "checkmark.seal.fill"
    case .balance: "equal.circle.fill"
    default: "plus.circle.fill"
    }
  }
}

// MARK: The next instalment

private struct NextInstalment: View {
  @Environment(GarageModel.self) private var model
  let report: LoanReport
  let line: LoanReport.Line

  var body: some View {
    let words = model.format.loanWords
    let days = line.dueOn.days(since: report.today)
    let isLate = days < 0
    VStack(alignment: .leading, spacing: Spacing.m) {
      VStack(alignment: .leading, spacing: Spacing.xs) {
        AdaptiveRow(spacing: Spacing.s, alignment: .firstTextBaseline) {
          Text(report.overdue.count > 1 ? words.waiting(report.overdue.count) : words.next).font(.title3.weight(.semibold))
            .frame(maxWidth: .infinity, alignment: .leading)
          Text(model.format.money(line.payment)).font(.cardNumber)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        AdaptiveRow(spacing: Spacing.s, alignment: .firstTextBaseline) {
          Text("\(model.format.day(line.dueOn, today: report.today)), \(DueText.days(days))")
            .fontWeight(isLate ? .semibold : .regular)
            .foregroundStyle(isLate ? Palette.critical.color : Palette.textSecondary.color)
            .frame(maxWidth: .infinity, alignment: .leading)
          if report.loan.isAutomatic {
            Label("Taken by the bank", systemImage: "arrow.triangle.2.circlepath").foregroundStyle(Palette.textSecondary.color)
          }
        }
        .font(.subheadline)
        Text("\(model.format.wholeMoney(line.principal)) of it pays back the loan, \(model.format.wholeMoney(line.interest)) is interest.")
          .font(.footnote)
          .foregroundStyle(Palette.textSecondary.color)
      }
      if !report.loan.isAutomatic {
        // The main action only when it is time. Before that it would invite a mistake.
        let pay = Button("Mark as paid") { Task { await model.pay(report, line) } }
        if days <= 7 { pay.buttonStyle(.primary) } else { pay.buttonStyle(.rowAction) }
      }
    }
  }
}

// MARK: Where the money went

private struct MoneySplit: View {
  @Environment(GarageModel.self) private var model
  let report: LoanReport

  var body: some View {
    let share = Double(report.repaid.minorUnits) / Double(max(report.paid.minorUnits, 1))
    ChartSection(title: report.isFinished ? "Where it went" : "Paid so far", finding: ahead) {
      VStack(alignment: .leading, spacing: Spacing.s) {
        // Once it is paid off, this is the number at the top of the page.
        if !report.isFinished { Text(model.format.wholeMoney(report.paid)).font(.heroNumber).minimumScaleFactor(0.5) }
        GeometryReader { geometry in
          HStack(spacing: 2) {
            Capsule().fill(Palette.data.color).frame(width: max((geometry.size.width - 2) * share, 0))
            Capsule().fill(Palette.quietData.color)
          }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
        AdaptiveRow(spacing: Spacing.s) {
          part("Paid back", Palette.data.color, report.repaid)
          part("Interest", Palette.quietData.color, report.interestPaid)
        }
        if report.fees.minorUnits > 0 {
          Text("And \(model.format.money(report.fees)) in fees").font(.footnote).foregroundStyle(Palette.textSecondary.color)
        }
      }
    }
  }

  private var ahead: String? {
    guard !report.isFinished, report.interestAhead.minorUnits > 0 else { return nil }
    return String(localized: "\(model.format.wholeMoney(report.interestAhead)) more interest is still to come.")
  }

  private func part(_ name: LocalizedStringKey, _ color: Color, _ value: Money) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
      Circle().fill(color).frame(width: 10, height: 10)
      VStack(alignment: .leading, spacing: 2) {
        Text(name).font(.footnote).foregroundStyle(Palette.textSecondary.color)
        Text(model.format.wholeMoney(value)).font(.headline)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

// MARK: What if

/// Tries out an extra payment. Nothing is saved until the owner says so.
private struct WhatIf: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let report: LoanReport
  let plan: LoanReport.Plan?
  @Binding var extra: Money?
  @Binding var form: UpkeepForm?

  var body: some View {
    ChartSection(title: "If you pay extra", finding: plan == nil ? String(localized: "Pick an amount to see what it saves.") : nil) {
      VStack(alignment: .leading, spacing: Spacing.m) {
        ScrollView(.horizontal) {
          HStack(spacing: Spacing.xs) {
            ForEach(report.suggestedExtras, id: \.self) { amount in
              Button(model.format.money(amount)) { extra = extra == amount ? nil : amount }.buttonStyle(.chip(isSelected: extra == amount))
            }
            Button("Other amount") { form = .payExtra(report) }.buttonStyle(.chip(isSelected: false))
          }
        }
        .scrollIndicators(.hidden)
        .contentMargins(.horizontal, Spacing.margin, for: .scrollContent)
        .padding(.horizontal, -Spacing.margin)
        if let plan {
          PlanResult(plan: plan)
          Button("I paid this") { form = .payExtra(report, amount: plan.entry.amount) }.buttonStyle(.rowAction)
        }
      }
      .animation(Motion.move.animation(reduceMotion: reduceMotion), value: extra)
    }
    .haptic(.selection, trigger: extra)
  }
}

/// What an extra payment changes, in the colour of its line in the chart.
struct PlanResult: View {
  @Environment(GarageModel.self) private var model
  let plan: LoanReport.Plan

  var body: some View {
    let isLower = plan.entry.effect == .lower
    let saves = plan.saved.minorUnits > 0
    HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
      Image(systemName: saves ? "arrow.down.circle.fill" : "exclamationmark.circle.fill")
        .foregroundStyle(saves ? Palette.good.color : Palette.warning.color)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(saves ? "Saves \(model.format.wholeMoney(plan.saved)) of interest" : "The fee costs more than it saves").font(.headline)
        Group {
          if isLower {
            Text(model.format.loanWords.each(model.format.wholeMoney(plan.report.instalment)))
          } else if plan.instalmentsSaved > 0, let end = plan.report.endsOn {
            Text("Loan-free \(sooner), in \(model.format.month(end))")
          } else if let end = plan.report.endsOn {
            Text("Loan-free in \(model.format.month(end)), with a smaller last payment")
          }
        }
        .font(.subheadline)
        .foregroundStyle(Palette.textSecondary.color)
      }
    }
    .accessibilityElement(children: .combine)
  }

  private var sooner: String {
    plan.instalmentsSaved == 1 ? String(localized: "1 month sooner") : String(localized: "\(plan.instalmentsSaved) months sooner")
  }
}

// MARK: Facts and the end

private struct LoanFacts: View {
  @Environment(GarageModel.self) private var model
  let report: LoanReport

  var body: some View {
    let loan = report.loan
    let format = model.format
    let rate = loan.calculatedField == .rate ? String(localized: "about \(format.rate(loan.rate)) a year") : String(localized: "\(format.rate(loan.rate)) a year")
    VStack(alignment: .leading, spacing: Spacing.xs) {
      Text("The loan").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
      FactsCard(
        facts: [
          EntryDetailView.Fact(String(localized: "Vehicle"), model.vehicle(loan.vehicleID)?.vehicle.name),
          EntryDetailView.Fact(String(localized: "Borrowed"), format.money(loan.principal)),
          EntryDetailView.Fact(String(localized: "Interest"), rate),
          EntryDetailView.Fact(format.loanWords.one, format.money(report.instalment)),
          EntryDetailView.Fact(format.loanWords.first, format.fullDay(loan.firstDue)),
          EntryDetailView.Fact(String(localized: "Note"), loan.note),
        ].compactMap(\.self))
    }
  }
}

/// What people forget once the last payment is made: until then the lender still has a say over the vehicle.
private struct ClosingList: View {
  @Environment(GarageModel.self) private var model
  let loan: Loan

  var body: some View {
    let words = model.format.loanWords
    VStack(alignment: .leading, spacing: Spacing.xs) {
      Text(words.afterTheLast).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
      ForEach(LoanClosingStep.allCases, id: \.self) { step in
        let isDone = loan.closingSteps.contains(step)
        if step != LoanClosingStep.allCases.first { Hairline() }
        Button { Task { await model.toggle(step, of: loan) } } label: {
          HStack(alignment: .top, spacing: Spacing.s) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
              .font(.title3)
              .foregroundStyle(isDone ? Palette.good.color : Palette.textSecondary.color)
              .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 2) {
              Text(words.title(step)).font(.body.weight(.medium))
              Text(words.detail(step)).font(.footnote).foregroundStyle(Palette.textSecondary.color)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
          }
          .frame(minHeight: minimumTouchTarget)
          .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isDone ? .isSelected : [])
      }
    }
  }
}

// MARK: In other places

/// A thin line that fills up as the loan is paid back. The words next to it say the same.
struct LoanBar: View {
  let progress: Double

  var body: some View {
    Capsule()
      .fill(Palette.raised.color)
      .overlay(alignment: .leading) {
        GeometryReader { geometry in Capsule().fill(Palette.data.color).frame(width: geometry.size.width * progress) }
      }
      .frame(height: 5)
      .accessibilityHidden(true)
  }
}

/// A loan among the other things of a vehicle.
struct LoanRow: View {
  @Environment(GarageModel.self) private var model
  let report: LoanReport
  let open: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.xxs) {
      LinkRow(title: report.loan.name, detail: detail, isUrgent: !report.overdue.isEmpty, symbol: CategoryStyle.loan.symbol, color: CategoryStyle.loan.color, open: open)
      if !report.isFinished { LoanBar(progress: report.progress) }
    }
  }

  private var detail: String {
    if report.isFinished { return String(localized: "Paid off") }
    let format = model.format
    return String(localized: "\(format.wholeMoney(report.balance)) left") + " · " + format.loanWords.left(report.openCount)
  }
}
