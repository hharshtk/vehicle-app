#if canImport(UIKit)
import DesignSystem
import QuartzCore
import SwiftUI
import UIKit
import VehicleCore

/// The vehicle as a 3D model. Drag to turn it, pinch to come closer, double tap to go back to the start.
public struct ModelStage: VehicleStage {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
  private let look: VehicleLook
  private let headlights: Double
  private let control: StageControl
  private var isRunning = true
  private var arrives = false
  private var touch = StageTouch.page
  private var home = Orbit.hero
  private var onTap: (() -> Void)?
  private var onPlate: (() -> Void)?

  public static func canShow(_ type: BodyType) -> Bool { true }

  /// Builds the models of vehicles that may come on stage, so that they are there at once.
  public static func prepare(_ types: [BodyType]) async {
    for type in types where !Task.isCancelled { _ = await Studio.shared.prepare(type) }
  }

  public init(_ look: VehicleLook, headlights: Double, control: StageControl) {
    (self.look, self.headlights, self.control) = (look, headlights, control)
  }

  /// Stops all drawing. The last picture stays.
  public func running(_ isRunning: Bool) -> Self { with { $0.isRunning = isRunning } }

  /// Rolls in the first time it is shown.
  public func arriving(_ arrives: Bool) -> Self { with { $0.arrives = arrives } }

  public func touch(_ touch: StageTouch) -> Self { with { $0.touch = touch } }

  /// The view it starts with, and goes back to.
  public func home(_ home: Orbit) -> Self { with { $0.home = home } }

  public func onTap(_ action: (() -> Void)?) -> Self { with { $0.onTap = action } }

  public func onPlateTap(_ action: (() -> Void)?) -> Self { with { $0.onPlate = action } }

  private func with(_ change: (inout Self) -> Void) -> Self {
    var copy = self
    change(&copy)
    return copy
  }

  public var body: some View {
    Host(stage: self, isStill: reduceMotion || isLowPower, isLowPower: isLowPower)
      // Up close the vehicle is larger than the stage, and fades out instead of ending at a line.
      .mask {
        LinearGradient(
          stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.10), .init(color: .black, location: 0.88), .init(color: .clear, location: 0.97)],
          startPoint: .top, endPoint: .bottom)
      }
      .opacity(control.isReady ? 1 : 0)
      .animation(.easeIn(duration: Motion.tap.duration), value: control.isReady)
      .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)) { _ in
        isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
      }
  }

  private struct Host: UIViewRepresentable {
    let stage: ModelStage
    let isStill: Bool
    let isLowPower: Bool

    func makeUIView(context: Context) -> StageCanvas {
      StageCanvas(stage.look, control: stage.control, arrives: stage.arrives && !isStill, home: stage.home)
    }

    func updateUIView(_ canvas: StageCanvas, context: Context) {
      (canvas.onTap, canvas.onPlate, canvas.touch) = (stage.onTap, stage.onPlate, stage.touch)
      canvas.show(stage.look, headlights: stage.headlights, isRunning: stage.isRunning, isStill: isStill, isLowPower: isLowPower)
    }

    static func dismantleUIView(_ canvas: StageCanvas, coordinator: ()) { canvas.stop() }
  }
}

/// Draws the studio into its own layer, and only while something changes.
final class StageCanvas: UIView {
  override class var layerClass: AnyClass { CAMetalLayer.self }
  private var metal: CAMetalLayer { layer as! CAMetalLayer }

  var onTap: (() -> Void)?
  var onPlate: (() -> Void)?
  var touch = StageTouch.page {
    // Without a double tap to wait for, a tap answers at once.
    didSet { doubleTap?.isEnabled = touch == .page || touch == .free }
  }
  private weak var doubleTap: UITapGestureRecognizer?

  private let studio = Studio.shared
  private let control: StageControl
  private var look: VehicleLook
  private var motion: StageMotion
  private let home: Orbit
  private var arrives: Bool
  private var isRunning = false
  /// Nothing moves by itself. The view changes in single steps.
  private var isStill = false
  private var isLowPower = false
  private var link: CADisplayLink?
  private var lastTime: CFTimeInterval?
  /// New textures and shaders take a few pictures to arrive.
  private var picturesLeft = 0
  private var isPreparing = false
  private var zoomStart: Float = 1
  /// How many pictures were drawn, for tests.
  private(set) var pictures = 0

  init(_ look: VehicleLook, control: StageControl, arrives: Bool, home: Orbit = .hero) {
    (self.look, self.control, self.arrives, self.home) = (look, control, arrives, home)
    motion = StageMotion(paint: look.paint, orbit: home)
    super.init(frame: .zero)
    isOpaque = false
    metal.device = studio.device
    metal.pixelFormat = .bgra8Unorm_srgb
    metal.framebufferOnly = false
    metal.isOpaque = false
    addGestures()
    control.send = { [weak self] request in self?.answer(request) }
  }

  @available(*, unavailable) required init?(coder: NSCoder) { fatalError("Made in code") }

  func show(_ look: VehicleLook, headlights: Double, isRunning: Bool, isStill: Bool, isLowPower: Bool) {
    let isNew = look != self.look
    self.look = look
    (self.isStill, self.isLowPower) = (isStill, isLowPower)
    motion.repaint(look.paint)
    motion.light(headlights)
    let starts = isRunning && !self.isRunning
    self.isRunning = isRunning
    if !isRunning { return pause() }
    if starts || isNew || motion.isMoving { draw(3) }
  }

  func stop() {
    link?.invalidate()
    link = nil
    isRunning = false
  }

  // MARK: Drawing

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window == nil { pause() } else { draw(3) }
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    // A hot phone gets fewer pixels.
    let isHot = ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
    let scale = (window?.screen.scale ?? traitCollection.displayScale) * (isHot ? 0.6 : 1)
    let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
    guard size.width > 0, size.height > 0, size != metal.drawableSize else { return }
    metal.drawableSize = size
    draw(2)
  }

  /// Draws at least this many pictures, then goes on for as long as something moves.
  private func draw(_ pictures: Int) {
    guard isRunning, window != nil else { return }
    guard studio.isReady(for: look.type) else { return prepare() }
    picturesLeft = max(picturesLeft, pictures)
    if link == nil {
      let link = CADisplayLink(target: LinkTarget(self), selector: #selector(LinkTarget.tick))
      link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
      link.add(to: .main, forMode: .common)
      self.link = link
    }
    if link?.isPaused == true { lastTime = nil }
    link?.isPaused = false
  }

  private func pause() {
    link?.isPaused = true
    lastTime = nil
  }

  private func prepare() {
    guard !isPreparing else { return }
    isPreparing = true
    Task { [weak self, studio, type = look.type] in
      let isReady = await studio.prepare(type)
      guard let self else { return }
      isPreparing = false
      if isReady { draw(3) }
    }
  }

  fileprivate func tick(_ link: CADisplayLink) {
    guard studio.isReady(for: look.type) else {
      pause()
      return prepare()
    }
    if arrives, !isStill { motion.arrive() }
    arrives = false
    let seconds = lastTime.map { link.timestamp - $0 } ?? link.duration
    lastTime = link.timestamp
    if isStill { motion.finish() } else { motion.advance(seconds) }

    guard metal.drawableSize.width > 0, let drawable = metal.nextDrawable() else { return }
    nonisolated(unsafe) let finished = drawable
    do {
      try studio.draw(scene, into: drawable.texture, after: seconds) { finished.present() }
      pictures += 1
      if !control.isReady, pictures > 2 { control.isReady = true }
    } catch {
      // The drawing stays, without a message.
      pause()
      control.isReady = false
      return
    }
    if control.side != motion.orbit.side { control.side = motion.orbit.side }
    picturesLeft -= 1
    if picturesLeft <= 0, !motion.isMoving { pause() }
  }

  var isDrawing: Bool { link.map { !$0.isPaused } ?? false }

  private var scene: Studio.Scene {
    var look = look
    look.paint = motion.paint
    return Studio.Scene(look: look, orbit: motion.orbit, headlights: motion.headlights, distance: motion.distance)
  }

  // MARK: Touch

  override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
    guard touch == .glance || touch == .tapOnly else { return super.point(inside: point, with: event) }
    // The empty wall above the vehicle and the floor below it belong to the page.
    return CGRect(x: 0, y: bounds.height * 0.3, width: bounds.width, height: bounds.height * 0.55).contains(point)
  }

  private func answer(_ request: StageControl.Request) {
    switch request {
    case .turn(let eighths): motion.step(eighths)
    case .reset: motion.move(to: home)
    }
    draw(1)
  }

  private func addGestures() {
    let pan = UIPanGestureRecognizer(target: self, action: #selector(turn))
    pan.maximumNumberOfTouches = 1
    let pinch = UIPinchGestureRecognizer(target: self, action: #selector(zoom))
    let double = UITapGestureRecognizer(target: self, action: #selector(reset))
    double.numberOfTapsRequired = 2
    doubleTap = double
    let single = UITapGestureRecognizer(target: self, action: #selector(tap))
    single.require(toFail: double)
    for gesture in [pan, pinch, double, single] {
      gesture.delegate = self
      addGestureRecognizer(gesture)
    }
  }

  @objc private func turn(_ gesture: UIPanGestureRecognizer) {
    // A drag across the whole stage is a little more than half a turn.
    let turn = 1.15 * Float.pi / Float(max(bounds.width, 1))
    switch gesture.state {
    case .began, .changed:
      let moved = gesture.translation(in: self)
      gesture.setTranslation(.zero, in: self)
      motion.turn(yaw: -Float(moved.x) * turn, pitch: Float(moved.y) * turn * 0.6)
      draw(1)
    case .ended where !isStill:
      let speed = gesture.velocity(in: self)
      motion.release(yaw: -Float(speed.x) * turn, pitch: Float(speed.y) * turn * 0.4)
      draw(1)
    default: break
    }
  }

  @objc private func zoom(_ gesture: UIPinchGestureRecognizer) {
    if gesture.state == .began { zoomStart = motion.orbit.zoom }
    guard gesture.state == .began || gesture.state == .changed else { return }
    motion.zoom(to: zoomStart * Float(gesture.scale))
    draw(1)
  }

  @objc private func reset() { answer(.reset) }

  @objc private func tap(_ gesture: UITapGestureRecognizer) {
    let place = gesture.location(in: self)
    let size = Point2(Float(bounds.width), Float(bounds.height))
    let point = Point2(Float(place.x), Float(place.y)) / size
    let thumb = Float(minimumTouchTarget / 2)
    if let onPlate, studio.hasPlate(at: point, slack: thumb / size, in: scene, aspect: size.x / size.y) {
      onPlate()
    } else {
      onTap?()
    }
  }
}

extension StageCanvas: UIGestureRecognizerDelegate {
  override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
    // UIKit also asks about the gestures of the page around the vehicle, which are not for it to refuse.
    guard gesture.view === self else { return true }
    let isDrag = gesture is UIPanGestureRecognizer || gesture is UIPinchGestureRecognizer
    // Low Power Mode asks for no drawing. The buttons still turn the vehicle, one picture at a time.
    if isDrag, isLowPower || touch == .tapOnly { return false }
    if touch == .glance, gesture is UIPinchGestureRecognizer { return false }
    // The page scrolls when a finger moves up or down. Once a turn has begun, it follows the finger in every direction.
    guard let pan = gesture as? UIPanGestureRecognizer, touch != .free else { return true }
    let speed = pan.velocity(in: self)
    return abs(speed.x) > abs(speed.y)
  }

  func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
    gesture.view === self && other.view === self
  }
}

/// A display link keeps its target alive, so it gets this instead of the view.
@MainActor
private final class LinkTarget {
  private weak var canvas: StageCanvas?

  init(_ canvas: StageCanvas) { self.canvas = canvas }

  @objc func tick(_ link: CADisplayLink) {
    if let canvas { canvas.tick(link) } else { link.invalidate() }
  }
}
#endif
