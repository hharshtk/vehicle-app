import DesignSystem
import Foundation
import ImageIO
import Observation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import VehicleCore
import VehicleData

/// What to do with the photo of an entry when it is saved.
struct PhotoChange: Sendable {
  var removed: [Attachment] = []
  var added: (Attachment, AttachmentFile)?

  func apply(to store: any GarageStore) async throws {
    if !removed.isEmpty { try await store.delete(removed) }
    if let (attachment, file) = added { try await store.save(attachment, file: file) }
  }
}

/// The photo or PDF of an entry while it is edited. One file per entry keeps the form short.
@MainActor @Observable
final class PhotoInput {
  private(set) var existing: Attachment?
  private(set) var added: AttachmentFile?
  private(set) var addedType = UTType.jpeg
  private(set) var isLoading = false
  var couldNotRead = false

  private var removed: [Attachment] = []

  init(_ existing: Attachment? = nil) { self.existing = existing }

  var isEmpty: Bool { existing == nil && added == nil }

  func add(_ data: Data?) async {
    isLoading = true
    defer { isLoading = false }
    guard let data, let file = await PhotoFile.prepare(data) else {
      couldNotRead = true
      return
    }
    remove()
    (added, addedType) = (file, .jpeg)
  }

  /// PDFs are kept as they are.
  func add(pdf data: Data) {
    remove()
    (added, addedType) = (AttachmentFile(file: data), .pdf)
  }

  func remove() {
    if let existing { removed.append(existing) }
    (existing, added) = (nil, nil)
  }

  func change(for owner: UUID, _ type: AttachmentOwner) -> PhotoChange? {
    guard added != nil || !removed.isEmpty else { return nil }
    return PhotoChange(
      removed: removed,
      added: added.map { file in
        let name = addedType == .pdf ? "document.pdf" : "photo.jpg"
        return (
          Attachment(
            ownerType: type, ownerID: owner, fileName: name, contentType: addedType.identifier, byteCount: file.file.count),
          file
        )
      })
  }
}

enum PhotoFile {
  /// Makes a photo small enough to store and sync, and a thumbnail for lists. Location and other details are dropped.
  @concurrent
  static func prepare(_ data: Data) async -> AttachmentFile? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil), let full = jpeg(source, longestSide: 1_800) else { return nil }
    return AttachmentFile(file: full, thumbnail: jpeg(source, longestSide: 240))
  }

  private static func jpeg(_ source: CGImageSource, longestSide: Int) -> Data? {
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: longestSide,
    ]
    guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
    let output = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
    CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.72] as CFDictionary)
    return CGImageDestinationFinalize(destination) ? output as Data : nil
  }
}

/// A row that adds, shows or removes the photo.
struct PhotoRow: View {
  @Environment(GarageModel.self) private var model
  @Bindable var input: PhotoInput
  var allowsPDF = false
  @State private var picked: PhotosPickerItem?
  @State private var showsLibrary = false
  @State private var showsCamera = false
  @State private var showsFiles = false
  @State private var thumbnail: UIImage?

  var body: some View {
    HStack(spacing: Spacing.s) {
      if input.isLoading {
        ProgressView()
      } else if let thumbnail {
        Image(uiImage: thumbnail).resizable().scaledToFill()
          .frame(width: 52, height: 52).clipShape(.rect(cornerRadius: Radius.control))
          .accessibilityLabel("Photo")
      } else if !input.isEmpty {
        Image(systemName: "doc.richtext.fill").font(.title2).foregroundStyle(Palette.documents.color)
      }
      Menu {
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
          Button("Take photo", systemImage: "camera") { showsCamera = true }
        }
        Button("Choose photo", systemImage: "photo.on.rectangle") { showsLibrary = true }
        if allowsPDF { Button("Choose PDF", systemImage: "doc") { showsFiles = true } }
      } label: {
        Label(input.isEmpty ? "Add photo" : "Replace", systemImage: "camera.fill").frame(minHeight: minimumTouchTarget)
      }
      Spacer()
      if !input.isEmpty {
        Button("Remove", systemImage: "trash", role: .destructive) { input.remove() }
          .labelStyle(.iconOnly)
          .buttonStyle(.quiet(Palette.overdue))
      }
    }
    .photosPicker(isPresented: $showsLibrary, selection: $picked, matching: .images)
    .onChange(of: picked) { _, item in
      guard let item else { return }
      picked = nil
      Task { await input.add(try? await item.loadTransferable(type: Data.self)) }
    }
    .fullScreenCover(isPresented: $showsCamera) {
      Camera { data in Task { await input.add(data) } }.ignoresSafeArea()
    }
    .fileImporter(isPresented: $showsFiles, allowedContentTypes: [.pdf]) { result in
      guard case .success(let url) = result, url.startAccessingSecurityScopedResource() else { return }
      defer { url.stopAccessingSecurityScopedResource() }
      if let data = try? Data(contentsOf: url) { input.add(pdf: data) } else { input.couldNotRead = true }
    }
    .task(id: input.existing?.id) { await loadThumbnail() }
    .onChange(of: input.added) { Task { await loadThumbnail() } }
    .alert("That file could not be read", isPresented: $input.couldNotRead) { Button("OK") {} }
  }

  private func loadThumbnail() async {
    if let data = input.added?.thumbnail {
      thumbnail = UIImage(data: data)
    } else if let existing = input.existing {
      thumbnail = await model.file(of: existing)?.thumbnail.flatMap { UIImage(data: $0) }
    } else {
      thumbnail = nil
    }
  }
}

/// The system camera. iOS asks for permission when it opens.
private struct Camera: UIViewControllerRepresentable {
  @Environment(\.dismiss) private var dismiss
  let onPhoto: (Data?) -> Void

  func makeUIViewController(context: Context) -> UIImagePickerController {
    let controller = UIImagePickerController()
    controller.sourceType = .camera
    controller.delegate = context.coordinator
    return controller
  }

  func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

  func makeCoordinator() -> Coordinator { Coordinator(self) }

  final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    private let camera: Camera

    init(_ camera: Camera) { self.camera = camera }

    func imagePickerController(
      _ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
      camera.onPhoto((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.9))
      camera.dismiss()
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { camera.dismiss() }
  }
}
