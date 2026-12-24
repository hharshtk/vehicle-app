import DesignSystem
import Garage3D
import SwiftUI
import VehicleCore

/// Adds or changes the registration, with the plate itself as the preview.
struct PlateSheet: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @FocusState private var isTyping: Bool
  @State private var text: String?
  let vehicleID: UUID

  var body: some View {
    NavigationStack {
      if let vehicle = model.vehicle(vehicleID)?.vehicle {
        let typed = Binding { text ?? vehicle.registration } set: { text = $0 }
        ScrollView {
          VStack(spacing: Spacing.l) {
            PlatePicture(registration: typed.wrappedValue).frame(maxWidth: 320)
            TextField("Registration", text: typed, prompt: Text("Number plate"))
              .accessibilityLabel("Registration")
              .font(.title3)
              .textInputAutocapitalization(.characters)
              .autocorrectionDisabled()
              .submitLabel(.done)
              .focused($isTyping)
              .onSubmit { Task { await save(vehicle, typed.wrappedValue) } }
              .padding(.horizontal, Spacing.m)
              .frame(minHeight: minimumTouchTarget + Spacing.xs)
              .background(Palette.raised.color, in: .rect(cornerRadius: Radius.control))
            Text("Only shown here in the app. It is never part of a reminder.")
              .font(.footnote)
              .foregroundStyle(Palette.textSecondary.color)
              .multilineTextAlignment(.center)
          }
          .padding(Spacing.margin)
          .frame(maxWidth: 640)
          .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Palette.canvas.color.ignoresSafeArea())
        .navigationTitle("Number plate")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          CloseButton()
          ToolbarItem(placement: .confirmationAction) { Button("Save") { Task { await save(vehicle, typed.wrappedValue) } } }
        }
        .onAppear { isTyping = true }
      }
    }
    .presentationDetents([.medium, .large])
  }

  private func save(_ vehicle: Vehicle, _ registration: String) async {
    var changed = vehicle
    changed.registration = registration.trimmingCharacters(in: .whitespacesAndNewlines)
    guard changed != vehicle else { return dismiss() }
    await model.save([changed], notice: String(localized: "Number plate saved"), haptic: .success, closing: dismiss)
  }
}
