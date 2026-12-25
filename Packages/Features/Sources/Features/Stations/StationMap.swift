import DesignSystem
import MapKit
import SwiftUI

/// The map with the app's own pins. The list says the same in words, so VoiceOver treats the map as one picture.
struct StationMap: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var camera = MapCameraPosition.automatic
  /// Hidden until it knows where to be, and for a moment when it goes far away.
  @State private var isShown = false
  let stations: StationsModel

  var body: some View {
    Map(position: $camera, interactionModes: [.pan, .zoom], selection: Binding { stations.selectedID } set: { stations.select($0, onMap: true) }) {
      UserAnnotation()
      ForEach(stations.pins) { item in
        Annotation(coordinate: item.place.coordinate, anchor: .bottom) {
          StationPin(kind: stations.kind, isSelected: item.id == stations.selectedID)
        } label: {
          Text(item.place.name)
        }
        .annotationTitles(.hidden)
        .tag(item.id)
      }
    }
    .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
    .mapControlVisibility(.hidden)
    .onMapCameraChange(frequency: .onEnd) { context in
      stations.mapSettled(at: context.region, byOwner: camera.positionedByUser)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Map")
    .accessibilityValue(stations.items.isEmpty ? "" : stations.kind.count(stations.items.count))
    .accessibilityIdentifier("map")
    .opacity(isShown ? 1 : 0)
    .background(Palette.raised.color)
    .onChange(of: stations.move, initial: true) { _, move in if let move { go(move) } }
    .onChange(of: stations.phase, initial: true) { _, phase in if phase != .locating, stations.move == nil { show() } }
    .overlay(alignment: .bottom) { controls }
  }

  private func show() { withAnimation(Motion.move.animation(reduceMotion: reduceMotion)) { isShown = true } }

  private func go(_ move: StationsModel.Move) {
    let animation = Motion.move.animation(reduceMotion: reduceMotion)
    if !isShown {
      camera = .region(move.region)
      show()
    } else if reduceMotion || move.isJump {
      // A fade in place of the flight across the map.
      withAnimation(animation) { isShown = false } completion: {
        camera = .region(stations.move?.region ?? move.region)
        show()
      }
    } else {
      withAnimation(animation) { camera = .region(move.region) }
    }
  }

  /// Glass, because these float on the map. They leave the corner with Apple's mark and legal link free.
  private var controls: some View {
    ZStack(alignment: .bottomTrailing) {
      ZStack {
        switch stations.searchHere {
        case .hidden: EmptyView()
        case .offered:
          Button("Search this area", systemImage: "magnifyingglass") { stations.searchVisibleArea() }
            .buttonStyle(.floating)
            .transition(.opacity)
        case .searching: note(Text(stations.kind.looking))
        case .tooFar: note(Text("Zoom in to search here"))
        }
      }
      .frame(maxWidth: .infinity)
      if stations.knowsOwner {
        Button("Show my location", systemImage: "location.fill") { stations.showOwner() }
          .labelStyle(.iconOnly)
          .buttonStyle(.floating)
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    .padding(.horizontal, Spacing.s)
    .padding(.bottom, Spacing.l)
    .animation(Motion.tap.animation(reduceMotion: reduceMotion), value: stations.searchHere)
  }

  private func note(_ text: Text) -> some View {
    text
      .font(.subheadline)
      .foregroundStyle(Palette.textSecondary.color)
      .padding(.horizontal, Spacing.m)
      .frame(minHeight: minimumTouchTarget)
      .glassEffect(.regular, in: .capsule)
      .transition(.opacity)
  }
}

private struct FloatingButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.subheadline.weight(.medium))
      .foregroundStyle(Palette.textPrimary.color)
      .padding(.horizontal, Spacing.s)
      .frame(minWidth: minimumTouchTarget, minHeight: minimumTouchTarget)
      .glassEffect(.regular.interactive(), in: .capsule)
      .contentShape(.capsule)
  }
}

extension ButtonStyle where Self == FloatingButtonStyle {
  fileprivate static var floating: FloatingButtonStyle { FloatingButtonStyle() }
}

/// Neutral until it is chosen. Then it takes the one colour and grows, so colour is not the only sign.
private struct StationPin: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let kind: StationKind
  let isSelected: Bool

  private static let size: CGFloat = 30

  var body: some View {
    Image(systemName: kind.symbol)
      .font(.footnote.weight(.semibold))
      .dynamicTypeSize(.large)
      .foregroundStyle(isSelected ? Palette.canvas.color : Palette.textPrimary.color)
      .frame(width: Self.size, height: Self.size)
      .padding(.bottom, PinShape.tail)
      .background {
        PinShape().fill(isSelected ? Palette.data.color : Palette.surface.color).shadow(color: .black.opacity(0.25), radius: 3, y: 1)
      }
      .overlay { PinShape().stroke(Palette.hairline, lineWidth: 1) }
      .scaleEffect(isSelected ? 1.5 : 1, anchor: .bottom)
      // Small to look at and still easy to hit.
      .frame(minWidth: minimumTouchTarget, minHeight: minimumTouchTarget, alignment: .bottom)
      .contentShape(.rect)
      .animation(Motion.tap.animation(reduceMotion: reduceMotion), value: isSelected)
  }
}

/// A circle that ends in a point at the bottom.
private struct PinShape: Shape {
  static let tail: CGFloat = 6

  func path(in rect: CGRect) -> Path {
    let radius = rect.width / 2
    let center = CGPoint(x: rect.midX, y: rect.minY + radius)
    var path = Path()
    path.addArc(center: center, radius: radius, startAngle: .degrees(65), endAngle: .degrees(115), clockwise: true)
    path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
    path.closeSubpath()
    return path
  }
}
