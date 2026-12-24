import DesignSystem
import SwiftUI
import VehicleCore

/// Payments that are waiting, each with one button, then a form for a new one.
struct PaymentEntry<Header: View>: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  let vehicle: VehicleSnapshot
  let header: Header

  var body: some View {
    PaymentForm(
      draft: PaymentDraft(vehicle.vehicle, context: model.context, format: model.format),
      header: VStack(alignment: .leading, spacing: Spacing.m) {
        header
        if !open.isEmpty { waiting.padding(.horizontal, Spacing.m) }
      })
  }

  private var open: [DueItem] {
    model.garage.due.filter { item in
      if case .payment = item.subject { item.vehicleID == vehicle.id || item.vehicleID == nil } else { false }
    }
  }

  private var waiting: some View {
    VStack(alignment: .leading, spacing: Spacing.xs) {
      Text("Waiting").font(.headline).accessibilityAddTraits(.isHeader)
      Card {
        VStack(spacing: Spacing.xs) {
          ForEach(open) { item in
            if item.id != open.first?.id { Divider() }
            row(item)
          }
        }
      }
      Text("New recurring payment").font(.headline).padding(.top, Spacing.xs).accessibilityAddTraits(.isHeader)
    }
  }

  @ViewBuilder private func row(_ item: DueItem) -> some View {
    if case .payment(let payment, let period) = item.subject {
      let text = DueText(item, model)
      HStack(spacing: Spacing.s) {
        HStack(spacing: Spacing.s) {
          CategoryBadge(text.style)
          VStack(alignment: .leading, spacing: 2) {
            Text(text.title).font(.body.weight(.medium))
            Text(text.when).font(.footnote).foregroundStyle(Palette.secondaryText.color)
          }
        }
        .accessibilityElement(children: .combine)
        Spacer(minLength: 0)
        Button("Paid") { Task { await model.pay(payment, period, closing: dismiss) } }.buttonStyle(.rowAction)
      }
    }
  }
}
