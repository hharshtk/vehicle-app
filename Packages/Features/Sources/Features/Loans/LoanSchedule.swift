import DesignSystem
import SwiftUI
import VehicleCore

/// Every instalment by year, and how much of each is interest.
struct LoanSchedule: View {
  @Environment(GarageModel.self) private var model
  @State private var corrected: LoanReport.Line?
  let report: LoanReport

  private struct Year: Identifiable {
    let id: Int
    let lines: [LoanReport.Line]
  }

  var body: some View {
    let years = Dictionary(grouping: report.lines, by: \.dueOn.year).map(Year.init).sorted { $0.id < $1.id }
    LazyVStack(alignment: .leading, spacing: Spacing.l) {
      ForEach(years) { year in
        VStack(alignment: .leading, spacing: Spacing.xs) {
          Text(String(year.id)).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
          ForEach(year.lines) { line in
            if line.id != year.lines.first?.id { Hairline() }
            row(line)
          }
        }
      }
    }
    .monospacedDigit()
    .confirmationDialog(
      corrected.map { model.format.fullDay($0.dueOn) } ?? "", isPresented: Binding { corrected != nil } set: { if !$0 { corrected = nil } },
      titleVisibility: .visible, presenting: corrected
    ) { line in
      if let entry = recorded(line) {
        Button("It was not paid") {
          Task { await model.delete([entry], notice: String(localized: "Marked as not paid")) }
        }
      }
    }
  }

  /// Marked as paid by hand, so it can be taken back.
  private func recorded(_ line: LoanReport.Line) -> LoanEntry? { report.entries.first { $0.kind == .instalment && $0.period == line.period } }

  @ViewBuilder private func row(_ line: LoanReport.Line) -> some View {
    if recorded(line) != nil {
      Button { corrected = line } label: { label(line) }.buttonStyle(.plain).accessibilityHint("Lets you mark it as not paid")
    } else {
      label(line)
    }
  }

  private func label(_ line: LoanReport.Line) -> some View {
    let isNext = line.id == report.next?.id
    let isLate = !line.isPaid && line.dueOn < report.today
    let format = model.format
    return HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
      Image(systemName: line.isPaid ? "checkmark.circle.fill" : isLate ? "exclamationmark.circle.fill" : isNext ? "arrow.forward.circle.fill" : "circle")
        .foregroundStyle(isLate ? Palette.critical.color : isNext ? Palette.data.color : Palette.textSecondary.color)
        .accessibilityLabel(line.isPaid ? "Paid" : isLate ? "Not paid yet" : isNext ? "Next" : "Later")
      AdaptiveRow(spacing: Spacing.s, alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 2) {
          Text(format.day(line.dueOn, today: line.dueOn)).fontWeight(.medium)
          Text("\(format.wholeMoney(line.interest)) interest").font(.footnote).foregroundStyle(Palette.textSecondary.color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        VStack(alignment: .trailing, spacing: 2) {
          Text(format.money(line.payment)).fontWeight(.medium)
          Text("\(format.wholeMoney(line.balance)) left").font(.footnote).foregroundStyle(Palette.textSecondary.color)
        }
      }
    }
    .frame(minHeight: minimumTouchTarget)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }
}
