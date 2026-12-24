import DesignSystem
import Testing
import UIKit
import VehicleCore
@testable import Features
@testable import Garage3D

/// The stage in a real window: it draws while something moves, and not a picture more.
@MainActor @Suite(.serialized)
struct StageTests {
  private let look = VehicleLook(type: .hatchback, paint: RGB(hex: "#C8102E")!)

  private func stage(_ control: StageControl, arrives: Bool = false) async throws -> (StageCanvas, UIWindow) {
    let isReady = await Studio.shared.prepare(.hatchback)
    try #require(isReady)
    // These tests run without an app, so there is no scene, and the initialisers without one are deprecated.
    let window = try #require((UIWindow.self as NSObject.Type).init() as? UIWindow)
    window.frame = CGRect(x: 0, y: 0, width: 390, height: 300)
    let canvas = StageCanvas(look, control: control, arrives: arrives)
    canvas.frame = window.bounds
    window.addSubview(canvas)
    window.isHidden = false
    return (canvas, window)
  }

  private func show(_ canvas: StageCanvas, running: Bool = true, still: Bool = false, lowPower: Bool = false, look: VehicleLook? = nil) {
    canvas.show(look ?? self.look, headlights: 0, isRunning: running, isStill: still, isLowPower: lowPower)
  }

  private func rest(_ canvas: StageCanvas) async throws {
    for _ in 0..<100 where canvas.isDrawing || canvas.pictures == 0 { try await Task.sleep(for: .milliseconds(50)) }
    #expect(!canvas.isDrawing, "Drawing stops")
  }

  @Test func drawingStopsWhenNothingMoves() async throws {
    let control = StageControl()
    let (canvas, window) = try await stage(control, arrives: true)
    show(canvas)
    try await rest(canvas)
    #expect(control.isReady)
    let pictures = canvas.pictures
    #expect(pictures > 10, "It rolled in")
    try await Task.sleep(for: .milliseconds(400))
    #expect(canvas.pictures == pictures)
    // The same look again is no reason to draw.
    show(canvas)
    #expect(!canvas.isDrawing)
    control.turn(by: 1)
    #expect(canvas.isDrawing)
    try await rest(canvas)
    #expect(control.side == .front)
    canvas.stop()
    window.isHidden = true
  }

  @Test func nothingIsDrawnUnderASheet() async throws {
    let control = StageControl()
    let (canvas, window) = try await stage(control)
    show(canvas)
    try await rest(canvas)
    control.turn(by: 3)
    show(canvas, running: false)
    let pictures = canvas.pictures
    control.turn(by: 1)
    var plate = look
    plate.plate = "KA 01"
    show(canvas, running: false, look: plate)
    try await Task.sleep(for: .milliseconds(300))
    #expect(canvas.pictures == pictures)
    // Back in front, it catches up.
    show(canvas, look: plate)
    try await rest(canvas)
    #expect(canvas.pictures > pictures)
    canvas.stop()
    window.isHidden = true
  }

  @Test(arguments: [false, true]) func reduceMotionAndLowPowerJump(lowPower: Bool) async throws {
    let control = StageControl()
    let (canvas, window) = try await stage(control, arrives: true)
    show(canvas, still: true, lowPower: lowPower)
    try await rest(canvas)
    let pictures = canvas.pictures
    #expect(pictures <= 6, "It does not roll in")
    control.turn(by: 1)
    try await rest(canvas)
    #expect(control.side == .front)
    #expect(canvas.pictures - pictures <= 2, "One step, one picture")
    let pan = try #require(canvas.gestureRecognizers?.compactMap { $0 as? UIPinchGestureRecognizer }.first)
    #expect(canvas.gestureRecognizerShouldBegin(pan) == !lowPower)
    canvas.stop()
    window.isHidden = true
  }

  /// The plate stays inside the app: no reminder may carry it, whatever it is about.
  @Test func remindersNeverMentionThePlate() async throws {
    var car = Example.car()
    car.registration = "KA 01 AB 1234"
    let insurance = VehicleDocument(vehicleID: car.id, type: .insurance, number: "X-1", expiresOn: CalendarDate("2027-01-20")!)
    let registration = VehicleDocument(vehicleID: car.id, type: .registration, number: "X-2", expiresOn: CalendarDate("2027-01-21")!)
    let queue = PlateQueue()
    let model = try await Example.model([car, insurance, registration], notifications: queue)
    await model.turnOnReminders()
    await model.reminders.finishUpdate()
    let requests = await queue.requests
    #expect(!requests.isEmpty)
    for request in requests { #expect(!"\(request)".contains("KA 01")) }
  }
}

private actor PlateQueue: ReminderQueue {
  private(set) var requests: [ReminderRequest] = []
  func permission() async -> ReminderPermission { .allowed }
  func askPermission() async -> Bool { true }
  func replace(with requests: [ReminderRequest], openTopics: Set<String>) async { self.requests = requests }
  func postpone(_ request: ReminderRequest, to day: CalendarDate) async {}
}
