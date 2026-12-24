import DesignSystem
import SwiftUI

extension RootView {
  /// The background task that keeps the reminders filled.
  public nonisolated static var refreshTask: String { ReminderCenter.refreshTask }
}

/// The whole app. The app target only creates the model and shows this.
public struct RootView: View {
  @Environment(\.scenePhase) private var scenePhase
  @State private var model: GarageModel

  public init(model: GarageModel) { _model = State(initialValue: model) }

  public var body: some View {
    @Bindable var model = model
    ZStack {
      Palette.background.color.ignoresSafeArea()
      switch model.phase {
      case .loading: SlowLoadingView()
      case .failed: OpenFailedView()
      case .ready:
        if model.vehicles.isEmpty && model.garage.archived.isEmpty {
          VehicleSetupView(isFirst: true)
        } else {
          MainTabs()
        }
      }
    }
    .foregroundStyle(Palette.text.color)
    .accent(model.current?.accent ?? Palette.text)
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
      Text("Your data is still on this iPhone. Check that there is free storage, then try again.")
    } actions: {
      Button("Try again") { Task { await model.start() } }.buttonStyle(.primary).fixedSize()
    }
  }
}
