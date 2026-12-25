import DesignSystem
import SwiftUI
import VehicleCore

struct SettingsView: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.openURL) private var openURL
  @State private var detailVehicle: Vehicle?
  @State private var unitsVehicle: Vehicle?

  var body: some View {
    @Bindable var preferences = model.preferences
    NavigationStack {
      GarageForm {
        if let current = model.current {
          Section {
            SheetRow(title: Text("Vehicle details"), value: current.vehicle.name) { detailVehicle = current.vehicle }
          }
        }
        reminders(preferences)
        Section("Units and currency") {
          ForEach(model.vehicles) { snapshot in
            SheetRow(title: Text(snapshot.vehicle.name), value: unitLine(snapshot.vehicle)) { unitsVehicle = snapshot.vehicle }
          }
        }
        Section {
          Toggle("Haptics", isOn: $preferences.haptics)
        }
        Section {
          Toggle("Lock documents", isOn: Binding { preferences.lockDocuments } set: { lock($0) })
        } header: {
          Text("Privacy")
        } footer: {
          Text("Face ID or your passcode opens document numbers and photos. Everything you add stays on this iPhone: no account, no ads, no tracking. The map of pumps asks Apple Maps about the area you look at.").foregroundStyle(Palette.textSecondary.color)
        }
        if !model.garage.archived.isEmpty {
          Section("Archived") {
            ForEach(model.garage.archived) { snapshot in
              NavigationLink(snapshot.vehicle.name) { ArchivedVehicleView(vehicleID: snapshot.id) }
            }
          }
        }
        BackupSection()
        DataSection()
        #if DEBUG && targetEnvironment(simulator)
          DebugSection()
        #endif
      }
      .contentMargins(.top, Spacing.xs, for: .scrollContent)
      .navigationTitle("Settings")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar { CloseButton() }
      .sheet(item: $detailVehicle) { VehicleDetailView(vehicleID: $0.id) }
      .sheet(item: $unitsVehicle) { VehicleUnitsSheet(vehicle: $0) }
    }
  }

  private func unitLine(_ vehicle: Vehicle) -> String {
    [vehicle.distanceUnit.symbol, vehicle.economyUnit.symbol, vehicle.currency.rawValue].joined(separator: " · ")
  }

  private func reminders(_ preferences: Preferences) -> some View {
    @Bindable var preferences = preferences
    return Section {
      Toggle(
        "Reminders",
        isOn: Binding { preferences.remindersOn } set: { isOn in
          if isOn { Task { await model.turnOnReminders() } } else { model.turnOffReminders() }
        })
      if preferences.remindersOn {
        Toggle("Documents", isOn: $preferences.reminders.documents)
        Toggle("Services", isOn: $preferences.reminders.services)
        Toggle("Payments", isOn: $preferences.reminders.payments)
      }
      if model.reminders.permission == .denied {
        Button("Allow notifications in Settings") {
          if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
        }
      }
    } header: {
      Text("Reminders")
    } footer: {
      Text("At 9:00 on the day: documents 30, 7 and 1 days before they end, services 14 and 3 days before, payments when they are due.").foregroundStyle(Palette.textSecondary.color)
    }
    .onChange(of: preferences.reminders) { model.updateReminders() }
  }

  /// Turning the lock off needs the same proof as opening a document.
  private func lock(_ isOn: Bool) {
    Task { if await DocumentLock.open() { model.preferences.lockDocuments = isOn } }
  }
}

/// A row that opens a sheet, with the same arrow as a row that opens a page.
private struct SheetRow: View {
  let title: Text
  let value: String
  let open: () -> Void

  var body: some View {
    Button(action: open) {
      HStack(spacing: Spacing.xs) {
        LabeledContent { Text(value).foregroundStyle(Palette.textSecondary.color) } label: { title }.frame(maxWidth: .infinity, alignment: .leading)
        Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Palette.textSecondary.color).accessibilityHidden(true)
      }
      .contentShape(.rect)
    }
    .foregroundStyle(Palette.textPrimary.color)
  }
}

/// Units of a vehicle that already has entries. Nothing that was typed changes.
private struct VehicleUnitsSheet: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var draft: VehicleDraft?
  let vehicle: Vehicle

  var body: some View {
    NavigationStack {
      if let draft {
        GarageForm {
          Section { UnitRows(draft: draft) } footer: { Text("Entries keep the units they were typed in.").foregroundStyle(Palette.textSecondary.color) }
        }
        .navigationTitle(vehicle.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          CloseButton()
          ToolbarItem(placement: .confirmationAction) {
            Button("Save") {
              Task {
                if let changed = draft.vehicle(at: vehicle.startedAt) { await model.save([changed]) }
                dismiss()
              }
            }
          }
        }
      }
    }
    .presentationDetents([.medium, .large])
    .onAppear { if draft == nil { draft = VehicleDraft(vehicle, region: model.context.region, format: model.format) } }
  }
}

private struct ArchivedVehicleView: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  let vehicleID: UUID

  var body: some View {
    if let snapshot = model.vehicle(vehicleID) {
      ScrollView {
        VStack(spacing: Spacing.l) {
          VehicleOnStage(snapshot: snapshot).frame(maxWidth: 320)
          Text("Its \(snapshot.log.count) entries are safe.").foregroundStyle(Palette.secondaryText.color)
          Button("Bring back to the garage") { Task { await model.setArchived(snapshot.vehicle, false, closing: dismiss) } }.buttonStyle(.primary)
        }
        .padding(Spacing.margin)
      }
      .background(Palette.background.color)
      .navigationTitle(snapshot.vehicle.name)
    }
  }
}

/// Everything the owner can take out, bring in or remove.
private struct DataSection: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var isDeleting = false

  var body: some View {
    Section {
      Button("Delete all data", role: .destructive) { isDeleting = true }.foregroundStyle(Palette.overdue.color)
    } header: {
      Text("Your data")
    }
    .confirmationDialog("Delete all data?", isPresented: $isDeleting, titleVisibility: .visible) {
      Button("Delete everything", role: .destructive) {
        Task { if await model.deleteEverything() { dismiss() } }
      }
    } message: {
      Text("Every vehicle, entry, document and photo is removed from this iPhone. This cannot be undone.")
    }
  }
}

#if DEBUG && targetEnvironment(simulator)
  /// Not on a phone: the sample vehicles would end up between the owner's own.
  private struct DebugSection: View {
    @Environment(GarageModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
      Section {
        Button("Load sample garage") {
          Task {
            await model.save(SampleGarage.usual(now: model.context.moment, region: model.context.region))
            dismiss()
          }
        }
        NavigationLink("Colours, type and motion") { TokenGalleryView() }
      } header: {
        Text(verbatim: "Debug builds only")
      }
    }
  }
#endif
