import CoreTransferable
import DesignSystem
import SwiftUI
import UniformTypeIdentifiers
import VehicleCore
import VehicleData

/// Saves a complete copy of the garage in Files, and brings one back.
struct BackupSection: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var isMaking = false
  @State private var isSaving = false
  @State private var file: BackupFile?
  @State private var hasFailed = false
  @State private var isChoosing = false

  var body: some View {
    Section {
      Button { Task { await make() } } label: {
        HStack {
          VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(isMaking ? "Making the backup" : "Save a backup")
            // Right here, because it is also the answer to a backup that was just saved.
            if let last = model.preferences.lastBackup {
              Text("Last saved \(model.format.dayAndTime(model.context.moment(at: last)))")
                .font(.footnote)
                .foregroundStyle(Palette.textSecondary.color)
            }
          }
          Spacer()
          if isMaking { ProgressView() }
        }
      }
      .disabled(isMaking)
      .fileExporter(isPresented: $isSaving, item: file, contentTypes: [.json], defaultFilename: file?.name) { result in
        finish(isSaved: (try? result.get()) != nil)
      } onCancellation: {
        clear()
      }
      .alert("The backup was not saved", isPresented: $hasFailed) {
        Button("OK") {}
      } message: {
        Text("Check that there is free storage, then try again.")
      }

      Button("Restore a backup") { isChoosing = true }
        .restoresBackup(isChoosing: $isChoosing, closing: dismiss)
    } header: {
      Text("Backup")
    } footer: {
      Text("One file with every vehicle, entry, document and photo. It is not locked and includes document numbers, so keep it somewhere private, and not only on this iPhone.")
        .foregroundStyle(Palette.textSecondary.color)
    }
    .foregroundStyle(Palette.textPrimary.color)
  }

  /// Locked documents are in the file too, so it asks for the same proof as opening one.
  private func make() async {
    if model.preferences.lockDocuments {
      guard await DocumentLock.open() else { return }
    }
    isMaking = true
    file = await model.makeBackup().map { BackupFile(url: $0) }
    isMaking = false
    if file == nil { hasFailed = true } else { isSaving = true }
  }

  private func finish(isSaved: Bool) {
    if isSaved {
      model.preferences.lastBackup = model.context.now()
      AccessibilityNotification.Announcement(String(localized: "Backup saved")).post()
    } else {
      hasFailed = true
    }
    clear()
  }

  private func clear() {
    file = nil
    model.removeBackupFile()
  }
}

/// A finished backup on its way to the place the owner picks.
private struct BackupFile: Transferable {
  let url: URL

  var name: String { url.deletingPathExtension().lastPathComponent }

  static var transferRepresentation: some TransferRepresentation {
    // The exporter reads the name from here and stops the app when there is none, whatever `defaultFilename` says.
    FileRepresentation(exportedContentType: .json) { SentTransferredFile($0.url) }.suggestedFileName { $0.url.lastPathComponent }
  }
}

// MARK: Restoring

extension View {
  /// Lets the owner pick a backup, shows what is in it and puts it back.
  ///
  /// - Parameter screen: A sheet this starts from, closed together with the one it opens.
  func restoresBackup(isChoosing: Binding<Bool>, closing screen: DismissAction? = nil) -> some View {
    modifier(RestoresBackup(isChoosing: isChoosing, screen: screen))
  }
}

private struct RestoresBackup: ViewModifier {
  struct Picked: Identifiable {
    let id = UUID()
    let url: URL
  }

  @Binding var isChoosing: Bool
  let screen: DismissAction?
  @State private var picked: Picked?

  func body(content: Content) -> some View {
    content
      .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.json]) { result in
        if case .success(let url) = result { picked = Picked(url: url) }
      }
      .sheet(item: $picked) { file in
        RestoreSheet(url: file.url) {
          picked = nil
          screen?()
        }
      }
  }
}

/// What is in the picked file, before anything changes.
private struct RestoreSheet: View {
  private enum Phase {
    case reading, ready(GarageBackup), refused(GarageBackup.ReadError?)
  }

  @Environment(GarageModel.self) private var model
  @Environment(\.dynamicTypeSize) private var size
  @State private var phase = Phase.reading
  @State private var isRestoring = false
  @State private var hasFailed = false
  let url: URL
  let close: () -> Void

  private var changesAGarage: Bool { !model.vehicles.isEmpty || !model.garage.archived.isEmpty }

  var body: some View {
    NavigationStack {
      Group {
        switch phase {
        case .reading: ProgressView("Reading the backup").frame(maxWidth: .infinity, maxHeight: .infinity)
        case .ready(let backup): summary(backup)
        case .refused(let error): refusal(error)
        }
      }
      .background(Palette.background.color.ignoresSafeArea())
      .navigationTitle("Restore a backup")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar { if !isRestoring { CloseButton() } }
    }
    .presentationDetents(changesAGarage || size.isAccessibilitySize ? [.large] : [.medium, .large])
    .interactiveDismissDisabled(isRestoring)
    .task {
      do { phase = .ready(try await GarageBackup.read(url)) } catch { phase = .refused(error as? GarageBackup.ReadError) }
    }
  }

  private func summary(_ backup: GarageBackup) -> some View {
    GarageForm {
      // First, so nobody presses the button without having seen it.
      if changesAGarage {
        Section {
          Text("What you added since this backup stays. What you changed or deleted since goes back to how it was.")
        }
      }
      Section {
        LabeledContent("Saved", value: model.format.dayAndTime(model.context.moment(at: backup.exportedAt)))
        LabeledContent("Vehicles", value: model.format.number(Decimal(backup.vehicles.count)))
        LabeledContent("Entries", value: model.format.number(Decimal(backup.entryCount)))
        LabeledContent("Documents", value: model.format.number(Decimal(backup.documentCount)))
        LabeledContent("Photos and PDFs", value: model.format.number(Decimal(backup.files.count)))
      }
    }
    .bottomBar {
      Button { Task { await restore(backup) } } label: {
        if isRestoring { ProgressView().accessibilityLabel("Restoring") } else { Text("Restore") }
      }
      .buttonStyle(.primary)
      .disabled(isRestoring)
    }
    .alert("The backup was not restored", isPresented: $hasFailed) {
      Button("OK") {}
    } message: {
      Text("Nothing was changed. Check that there is free storage, then try again.")
    }
  }

  private func refusal(_ error: GarageBackup.ReadError?) -> some View {
    ContentUnavailableView {
      switch error {
      case .newerVersion: Label("This backup is from a newer version", systemImage: "arrow.down.app")
      case .notABackup: Label("This file is not a backup", systemImage: "doc.questionmark")
      case nil: Label("This file could not be read", systemImage: "exclamationmark.triangle")
      }
    } description: {
      Group {
        switch error {
        case .newerVersion: Text("Update the app, then restore it again.")
        case .notABackup: Text("Pick the file you saved with Save a backup in Settings. Nothing was changed.")
        case nil: Text("If it is in iCloud Drive, check your connection and try again. Nothing was changed.")
        }
      }
      .foregroundStyle(Palette.textSecondary.color)
    }
  }

  private func restore(_ backup: GarageBackup) async {
    isRestoring = true
    let isDone = await model.restore(backup, closing: close)
    isRestoring = false
    hasFailed = !isDone
  }
}
