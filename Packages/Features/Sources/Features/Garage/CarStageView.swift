import DesignSystem
import Garage3D
import SwiftUI
import VehicleCore

/// The vehicle in the studio. Shared by Garage, vehicle setup, details and editing.
///
/// It shows the 3D model when there is one, and the drawing until then. Only the screen in front may draw.
struct CarStageView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.scenePhase) private var scenePhase
  @State private var isVisible = false
  /// The model usually takes less than a blink, so the drawing waits a moment before it steps in.
  @State private var isSlow = false
  @State private var ownControl = StageControl()
  let look: VehicleLook
  /// 0 is off, 1 is full beam.
  var headlights = 0.0
  var active = true
  var collapsesOnScroll = false
  /// The vehicle rolls in when it first appears.
  var arrives = false
  /// For screens with buttons that turn the vehicle.
  var control: StageControl?
  var onTap: (() -> Void)?
  var onPlateTap: (() -> Void)?

  var body: some View {
    let control = control ?? ownControl
    let hasModel = ModelStage.canShow(look.type)
    GeometryReader { proxy in
      let size = proxy.size
      ZStack {
        StageBackdrop(StageColors(paint: look.paint), floor: size.height * 0.28)
          .animation(Motion.count.animation(reduceMotion: reduceMotion), value: look.paint)
        ZStack {
          if hasModel {
            ModelStage(look, headlights: headlights, control: control)
              .running(active && isVisible && scenePhase == .active)
              .arriving(arrives)
              .onTap(onTap)
              .onPlateTap(onPlateTap)
          }
          if !hasModel || (isSlow && !control.isReady) {
            DrawnStage(look, headlights: headlights, control: control)
              .contentShape(.rect)
              .onTapGesture { onTap?() }
              .transition(.opacity)
          }
        }
        .animation(.easeInOut(duration: Motion.tap.duration), value: control.isReady)
        .frame(width: size.width, height: size.height)
        .visualEffect { [reduceMotion, collapsesOnScroll] content, geometry in
          let offset = max(0, -geometry.frame(in: .scrollView).minY)
          let progress = reduceMotion || !collapsesOnScroll ? 0 : min(1, offset / max(geometry.size.height, 1))
          return content.scaleEffect(1 - 0.25 * progress)
            .offset(y: geometry.size.height * progress * 0.14)
        }
      }
      .frame(width: size.width, height: size.height)
      .clipped()
    }
    .onAppear { isVisible = true }
    .onDisappear { isVisible = false }
    .onScrollVisibilityChange(threshold: 0.01) { isVisible = $0 }
    .task {
      try? await Task.sleep(for: .seconds(Motion.count.duration))
      isSlow = true
    }
  }
}
