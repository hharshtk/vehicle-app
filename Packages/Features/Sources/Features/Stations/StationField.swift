import DesignSystem
import SwiftUI

/// Where the fill-up was made. One row of the form that opens the map.
struct StationField: View {
  @State private var isChoosing = false
  let draft: FillDraft

  var body: some View {
    HStack(spacing: Spacing.xs) {
      Button { isChoosing = true } label: {
        VStack(alignment: .leading, spacing: 2) {
          AdaptiveRow(spacing: Spacing.xs, alignment: .firstTextBaseline) {
            Text(draft.stationKind.name).font(.body.weight(.medium)).foregroundStyle(Palette.textPrimary.color)
            HStack(spacing: Spacing.xxs) {
              if draft.place.placeID != nil { Image(systemName: "mappin.and.ellipse").imageScale(.small).accessibilityLabel("On the map") }
              Text(draft.station.isEmpty ? String(localized: "Optional") : draft.station).lineLimit(2).multilineTextAlignment(.trailing)
              if draft.station.isEmpty { Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).accessibilityHidden(true) }
            }
            .foregroundStyle(Palette.textSecondary.color)
            .frame(maxWidth: .infinity, alignment: .trailing)
          }
          if let price = draft.lastPaidHere {
            Text("Last time \(price)").font(.footnote).foregroundStyle(Palette.textSecondary.color).monospacedDigit()
          }
        }
        .frame(maxWidth: .infinity, minHeight: minimumTouchTarget, alignment: .leading)
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("station")
      .accessibilityHint(draft.stationKind.choose)
      if !draft.station.isEmpty {
        Button(draft.stationKind.remove, systemImage: "xmark.circle.fill") { draft.station = "" }
          .labelStyle(.iconOnly)
          .buttonStyle(.quiet(Palette.textSecondary))
          .padding(.trailing, -Spacing.s)
      }
    }
    .padding(.vertical, -Spacing.xxs)
    #if DEBUG
      .onAppear { if UserDefaults.standard.bool(forKey: "choosing") { isChoosing = true } }
    #endif
    .sheet(isPresented: $isChoosing) { StationPicker(draft: draft).tint(Palette.textPrimary.color) }
  }
}
