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
  @Environment(\.layoutDirection) private var direction
  @State private var isVisible = false
  /// The model usually takes less than a blink, so the drawing waits a moment before it steps in.
  @State private var isSlow = false
  @State private var ownControl = StageControl()
  let look: VehicleLook
  /// 0 is off, 1 is full beam.
  var headlights = 0.0
  var active = true
  /// Garage draws the light behind the vehicle itself, because it moves with it.
  var hasBackdrop = true
  var touch = StageTouch.page
  /// The garage's view, with the front towards the leading side. Vehicle setup ends with it too.
  var facesLeading = false
  /// The vehicle rolls in when it first appears.
  var arrives = false
  /// Draws even where a scroll view cannot see it, as on a page that waits beside the screen.
  var staysDrawn = false
  /// For screens with buttons that turn the vehicle.
  var control: StageControl?
  var onTap: (() -> Void)?
  var onPlateTap: (() -> Void)?

  var body: some View {
    let control = control ?? ownControl
    let hasModel = ModelStage.canShow(look.type)
    // The model and the drawing both face right by themselves.
    let isTurned = facesLeading && direction == .leftToRight
    GeometryReader { proxy in
      let size = proxy.size
      ZStack {
        if hasBackdrop {
          StageBackdrop(StageColors(paint: look.paint), floor: size.height * 0.28)
            .animation(Motion.count.animation(reduceMotion: reduceMotion), value: look.paint)
        }
        ZStack {
          if hasModel {
            ModelStage(look, headlights: headlights, control: control)
              .running(active && (isVisible || staysDrawn) && scenePhase == .active)
              .arriving(arrives)
              .touch(touch)
              .home(isTurned ? Orbit.hero.mirrored : .hero)
              .onTap(onTap)
              .onPlateTap(onPlateTap)
          }
          if !hasModel || (isSlow && !control.isReady) {
            DrawnStage(look, headlights: headlights, control: control)
              .scaleEffect(x: isTurned ? -1 : 1)
              .contentShape(.rect)
              .onTapGesture { onTap?() }
              .transition(.opacity)
          }
        }
        .animation(.easeInOut(duration: Motion.tap.duration), value: control.isReady)
        .frame(width: size.width, height: size.height)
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
