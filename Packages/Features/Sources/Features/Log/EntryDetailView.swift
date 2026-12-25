import DesignSystem
import PDFKit
import SwiftUI
import VehicleCore

/// Everything about one entry, with its photo.
struct EntryDetailView: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  let item: LogItem
  /// Whoever opened this sheet replaces it with the form. A sheet cannot open a second one from behind.
  let edit: () -> Void

  var body: some View {
    let style = model.style(item)
    NavigationStack {
      ScrollView {
        VStack(spacing: Spacing.l) {
          VStack(spacing: Spacing.xxs) {
            CategoryBadge(style)
            Text(hero).heroFigure().lineLimit(1).minimumScaleFactor(0.4)
            Text(model.format.dayAndTime(item.moment)).font(.subheadline).foregroundStyle(Palette.secondaryText.color)
          }
          .frame(maxWidth: .infinity)
          .accessibilityElement(children: .combine)
          Card {
            VStack(spacing: Spacing.s) {
              ForEach(Array(facts.enumerated()), id: \.offset) { index, fact in
                if index > 0 { Hairline() }
                FactRow(fact: fact)
              }
            }
          }
          ForEach(model.attachments(of: item.id)) { AttachmentView(attachment: $0) }
        }
        .padding(.horizontal, Spacing.margin)
        .padding(.vertical, Spacing.xs)
      }
      .background(Palette.background.color)
      .navigationTitle(model.title(item))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        CloseButton()
        ToolbarItem(placement: .topBarTrailing) {
          Menu("Actions", systemImage: "ellipsis") {
            Button("Edit", systemImage: "pencil", action: edit)
            Button("Delete", systemImage: "trash", role: .destructive) {
              dismiss()
              Task { await model.delete(item) }
            }
          }
        }
      }
    }
    .presentationDetents([.medium, .large])
  }

  /// What was paid, or what the odometer said.
  private var hero: String {
    if let amount = item.amount { return model.format.money(amount) }
    guard case .reading(let reading) = item else { return "" }
    return switch reading.kind {
    case .manual(let distance): model.format.distance(distance)
    case .replacement(_, let start): model.format.distance(start)
    }
  }

  struct Fact {
    let name: String
    let value: String

    init?(_ name: String, _ value: String?) {
      guard let value, !value.isEmpty else { return nil }
      (self.name, self.value) = (name, value)
    }
  }

  private var facts: [Fact] {
    let format = model.format
    let vehicle = model.vehicle(item.vehicleID)
    var facts: [Fact?] = [Fact(String(localized: "Vehicle"), vehicle?.vehicle.name)]
    switch item {
    case .energy(let entry):
      let economy = vehicle.flatMap { vehicle in
        vehicle.economies[entry.id].flatMap { format.economy($0, in: vehicle.vehicle.economyUnit) }
      }
      facts += [
        Fact(String(localized: "Odometer"), format.distance(entry.odometer)),
        Fact(entry.source.name, format.quantity(entry.quantity)),
        Fact(entry.quantity.unit.priceLabel, format.unitPrice(entry.unitPrice, entry.total.currency, per: entry.quantity.unit.symbol)),
        Fact(
          entry.source == .electric ? String(localized: "Usual level") : String(localized: "Full tank"),
          entry.isFull ? String(localized: "Yes") : String(localized: "No")),
        Fact(String(localized: "Mileage of this tank"), economy),
        entry.missedPrevious ? Fact(String(localized: "Missed fill-up before"), String(localized: "Yes")) : nil,
        Fact(StationKind(entry.source).name, entry.station),
        Fact(String(localized: "Note"), entry.note),
      ]
    case .expense(let expense, let jobs):
      facts += [
        Fact(String(localized: "Category"), String(localized: model.style(item).name)),
        Fact(String(localized: "Work done"), jobs.map(\.name).formatted(.list(type: .and))),
        Fact(String(localized: "Paid to"), expense.vendor),
        Fact(String(localized: "Odometer"), expense.odometer.map(format.distance)),
        Fact(String(localized: "Warranty ends"), expense.warrantyEnds.map(format.fullDay)),
        Fact(String(localized: "Note"), expense.note),
      ]
    case .reading(let reading):
      switch reading.kind {
      case .manual: break  // It is the big number above.
      case .replacement(let old, let new):
        facts += [
          Fact(String(localized: "Old odometer ended at"), format.distance(old)),
          Fact(String(localized: "New one started at"), format.distance(new)),
        ]
      }
    }
    return facts.compactMap(\.self)
  }
}

/// A name and its value, below each other when the text is very large.
struct FactRow: View {
  let fact: EntryDetailView.Fact

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .firstTextBaseline) {
        name
        Spacer(minLength: Spacing.m)
        Text(fact.value).fontWeight(.medium).lineLimit(1)
      }
      VStack(alignment: .leading, spacing: Spacing.xxs) {
        name
        Text(fact.value).fontWeight(.medium)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .accessibilityElement(children: .combine)
  }

  private var name: some View { Text(fact.name).foregroundStyle(Palette.secondaryText.color) }
}

/// The stored photo or the first page of a PDF. Loaded only when it is on screen.
struct AttachmentView: View {
  private enum Content { case loading, image(UIImage), missing }

  @Environment(GarageModel.self) private var model
  @State private var content = Content.loading
  let attachment: Attachment

  var body: some View {
    Group {
      switch content {
      case .loading: ProgressView().frame(maxWidth: .infinity, minHeight: 160)
      case .image(let image): Image(uiImage: image).resizable().scaledToFit().accessibilityLabel("Photo")
      case .missing:
        Label("This photo is not on this iPhone yet", systemImage: "icloud.and.arrow.down")
          .font(.subheadline)
          .foregroundStyle(Palette.secondaryText.color)
          .frame(maxWidth: .infinity, minHeight: 100)
      }
    }
    .background(Palette.card.color)
    .clipShape(.rect(cornerRadius: Radius.card))
    .task(id: attachment.id) {
      guard let data = await model.file(of: attachment)?.file, let image = await Self.image(data, isPDF: attachment.contentType == "com.adobe.pdf")
      else {
        content = .missing
        return
      }
      content = .image(image)
    }
  }

  @concurrent
  private static func image(_ data: Data, isPDF: Bool) async -> UIImage? {
    guard isPDF else { return await UIImage(data: data)?.byPreparingForDisplay() }
    return PDFDocument(data: data)?.page(at: 0)?.thumbnail(of: CGSize(width: 1_000, height: 1_400), for: .mediaBox)
  }
}
