import DesignSystem
import SwiftUI

extension RootView {
  /// The background task that keeps the reminders filled.
  public nonisolated static var refreshTask: String { ReminderCenter.refreshTask }
}

/// The whole app. The app target only creates the model and shows this.
public struct RootView: View {
  @State private var model: GarageModel

  public init(model: GarageModel) { _model = State(initialValue: model) }

  public var body: some View {
    #if DEBUG
      GarageSwitch(own: model) { GarageRoot(model: $0) }
    #else
      GarageRoot(model: model)
    #endif
  }
}

private struct GarageRoot: View {
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Bindable var model: GarageModel

  private var isFirstRun: Bool { model.vehicles.isEmpty && model.garage.archived.isEmpty }

  var body: some View {
    ZStack {
      Palette.background.color.ignoresSafeArea()
      switch model.phase {
      case .loading: SlowLoadingView()
      case .failed: OpenFailedView()
      case .ready:
        if isFirstRun {
          // Setup ends with the vehicle where the garage shows it, so only the words around it fade.
          // The animation belongs to the fade alone: around both, it would also slide the garage into place. The garage
          // needs a moment to draw itself before it shows through.
          VehicleSetupView(isFirst: true)
            .transition(.asymmetric(insertion: .identity, removal: .opacity.animation(Motion.move.animation(reduceMotion: reduceMotion).delay(0.1))))
            .zIndex(1)
        } else {
          MainTabs().transition(.identity)
        }
      }
    }
    .foregroundStyle(Palette.text.color)
    .tint(Palette.textPrimary.color)
    .environment(model)
    .environment(\.hapticsEnabled, model.preferences.haptics)
    #if DEBUG
    .modifier(DebugScroll())
    #endif
    .alert("That was not saved", isPresented: $model.saveFailed) {
      Button("OK") {}
    } message: {
      Text("Nothing was changed. Please try again.")
    }
    .task { await model.start() }
    .onChange(of: scenePhase) { _, phase in
      switch phase {
      case .active: Task { await model.refresh() }
      case .background: ReminderCenter.scheduleBackgroundRefresh(after: model.context.now())
      default: break
      }
    }
  }
}

/// Opening usually takes less than a blink, so the spinner waits before it shows.
private struct SlowLoadingView: View {
  @State private var isSlow = false

  var body: some View {
    ProgressView("Opening your garage")
      .opacity(isSlow ? 1 : 0)
      .task {
        try? await Task.sleep(for: .seconds(0.7))
        isSlow = true
      }
  }
}

private struct OpenFailedView: View {
  @Environment(GarageModel.self) private var model

  var body: some View {
    ContentUnavailableView {
      Label("Your garage did not open", systemImage: "exclamationmark.triangle.fill")
    } description: {
      Text("Your data is still on this iPhone. Check that there is free storage, then try again.").foregroundStyle(Palette.textSecondary.color)
    } actions: {
      Button("Try again") { Task { await model.start() } }.buttonStyle(.primary).fixedSize()
    }
  }
}
