import DesignSystem
import Garage3D
import SwiftUI
import VehicleCore

/// How much of a loan is paid back, as a road. The owner's own vehicle drives along it to the flag.
struct LoanRoad: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.layoutDirection) private var direction
  @State private var picture: CGImage?
  /// This device has no 3D, so the drawing takes its place.
  @State private var needsDrawing = false
  @State private var hasSetOff = false
  /// Where the vehicle is now. It starts at the beginning and drives to its place.
  @State private var place = 0.0
  let report: LoanReport
  let look: VehicleLook

  private static let track: CGFloat = 6
  private static let height: CGFloat = 62

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.s) {
      GeometryReader { proxy in
        let size = vehicleSize
        let flag: CGFloat = 26
        // The bumper reaches the flag when the last part is paid.
        let front = size.width + max(proxy.size.width - flag - size.width, 0) * place
        ZStack(alignment: .bottomLeading) {
          Capsule().fill(Palette.raised.color).frame(height: Self.track)
          Capsule().fill(Palette.data.color).frame(width: place >= 1 ? proxy.size.width : max(front - size.width / 2, Self.track), height: Self.track)
          Image(systemName: "flag.checkered")
            .font(.title3)
            .foregroundStyle(report.isFinished ? Palette.good.color : Palette.textSecondary.color)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.bottom, Self.track + 2)
          vehicle
            .frame(width: size.width, height: size.height)
            // The offset turns around by itself in a right-to-left layout, a picture does not.
            .scaleEffect(x: direction == .rightToLeft ? -1 : 1)
            .offset(x: front - size.width, y: -Self.track + 1)
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
      }
      .frame(height: Self.height)
      // The symbol and the picture are part of a drawing, which has one size.
      .dynamicTypeSize(.large)
      AdaptiveRow(spacing: Spacing.xxs, alignment: .firstTextBaseline) {
        Text("\(model.format.percent(Decimal(report.progress))) paid back").foregroundStyle(Palette.textPrimary.color).fontWeight(.medium)
          .frame(maxWidth: .infinity, alignment: .leading)
        Text("of \(model.format.money(report.loan.principal))").foregroundStyle(Palette.textSecondary.color)
      }
      .font(.subheadline)
      .monospacedDigit()
    }
    .accessibilityElement(children: .combine)
    .task(id: look) {
      picture = await VehiclePicture.side(look.type, paint: look.paint)
      needsDrawing = picture == nil && !Task.isCancelled
      setOff()
    }
    .task {
      // The figures do not wait for a picture that takes long. The vehicle then appears where it belongs.
      try? await Task.sleep(for: .seconds(1))
      setOff()
    }
    .onAppear { if reduceMotion { place = report.progress } }
    .onChange(of: report.progress) { _, progress in
      withAnimation(Motion.count.animation(reduceMotion: reduceMotion)) { place = progress }
    }
  }

  /// After the page has opened, so that the drive is seen.
  private func setOff() {
    guard !hasSetOff, !Task.isCancelled else { return }
    hasSetOff = true
    guard !reduceMotion else { return }
    withAnimation(Motion.count.animation(reduceMotion: false).delay(Motion.move.duration)) { place = report.progress }
  }

  @ViewBuilder private var vehicle: some View {
    if let picture {
      Image(decorative: picture, scale: 1).resizable().interpolation(.high).transition(.opacity)
    } else if needsDrawing {
      VehicleArt(look.type, paint: look.paint)
    } else {
      Color.clear
    }
  }

  /// All vehicles at the same scale, so a motorcycle is smaller than a van.
  private var vehicleSize: CGSize {
    guard let picture else { return CGSize(width: 84, height: 84 / VehicleArt.aspectRatio) }
    return CGSize(width: CGFloat(picture.width) * 0.172, height: CGFloat(picture.height) * 0.172)
  }
}
