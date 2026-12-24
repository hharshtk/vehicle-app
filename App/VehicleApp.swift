import Features
import SwiftUI

@main
struct VehicleApp: App {
  @State private var model = GarageModel.launch()

  var body: some Scene {
    WindowGroup { RootView(model: model) }
      .backgroundTask(.appRefresh(RootView.refreshTask)) { await model.refreshInBackground() }
  }
}
