import DesignSystem
import SwiftUI

struct FoundationCheckView: View {
  private enum Phase {
    case running
    case finished(FoundationCheck)
    case failed(String)
  }

  @State private var phase = Phase.running
  @State private var runs = 0

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Spacing.m) {
        switch phase {
        case .running:
          ProgressView { Text(verbatim: "Saving, reopening and calculating…") }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.xl)
        case .failed(let message):
          Card { Text(verbatim: "The check could not finish. \(message)").foregroundStyle(Palette.overdue.color) }
        case .finished(let check):
          report(check)
        }
      }
      .padding(Spacing.m)
    }
    .background(Palette.background.color)
    .navigationTitle(Text(verbatim: "Checks"))
    .toolbar {
      Button { runs += 1 } label: {
        Label { Text(verbatim: "Run again") } icon: { Image(systemName: "arrow.clockwise") }
      }
    }
    .task(id: runs) {
      phase = .running
      do { phase = .finished(try await FoundationCheck.run()) } catch { phase = .failed(error.localizedDescription) }
    }
  }

  @ViewBuilder
  private func report(_ check: FoundationCheck) -> some View {
    let passed = check.results.count(where: \.passed)
    Card {
      VStack(alignment: .leading, spacing: Spacing.xxs) {
        Text(verbatim: "\(passed) of \(check.results.count)").font(.heroNumber)
        Text(verbatim: "results are right after saving to a database file and opening it again")
          .font(.subheadline)
          .foregroundStyle(Palette.secondaryText.color)
      }
    }
    Card {
      VStack(spacing: Spacing.s) {
        ForEach(check.results) { result in
          ResultRow(result: result)
          if result.id != check.results.last?.id { Divider() }
        }
      }
    }
    Card {
      VStack(alignment: .leading, spacing: Spacing.xxs) {
        Text(verbatim: check.loadTime.formatted(.units(allowed: [.milliseconds], width: .abbreviated)))
          .font(.cardNumber)
        Text(verbatim: "to load and calculate 10 vehicles with \(check.entryCount.formatted()) fill-ups")
          .font(.subheadline)
          .foregroundStyle(Palette.secondaryText.color)
      }
    }
  }
}

private struct ResultRow: View {
  let result: FoundationCheck.Result

  var body: some View {
    // Side by side when it fits, stacked at the largest text sizes.
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Spacing.s) {
        name
        Spacer(minLength: Spacing.s)
        value
      }
      VStack(alignment: .leading, spacing: Spacing.xxs) {
        name
        value
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .accessibilityElement(children: .combine)
  }

  private var name: some View {
    Label { Text(verbatim: result.name) } icon: {
      Image(systemName: result.passed ? "checkmark.circle.fill" : "xmark.octagon.fill")
        .foregroundStyle(result.passed ? Palette.cleaning.color : Palette.overdue.color)
        .accessibilityLabel(Text(verbatim: result.passed ? "Matches" : "Does not match, expected \(result.expected)"))
    }
  }

  private var value: some View {
    Text(verbatim: result.passed ? result.actual : "\(result.actual), expected \(result.expected)")
      .fontWeight(.semibold)
      .monospacedDigit()
  }
}

#Preview { NavigationStack { FoundationCheckView() } }
