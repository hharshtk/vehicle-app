// Draws the draft app icon: a mileage dial whose needle is a road to the horizon.
// Usage: swift scripts/make-icon.swift App/Assets.xcassets/AppIcon.appiconset
import AppKit

struct Look {
  let name: String
  let background: CGColor
  let track: CGColor
  let arc: CGColor
  let road: CGColor
  let line: CGColor
}

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
  CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

let looks = [
  Look(name: "light", background: color(0xF7AC1E), track: color(0x14181F, 0.16), arc: color(0x14181F), road: color(0x14181F), line: color(0xFFFFFF)),
  Look(name: "dark", background: color(0x14181F), track: color(0xFFFFFF, 0.14), arc: color(0xF7AC1E), road: color(0xF2F4F7), line: color(0x14181F)),
  Look(name: "tinted", background: color(0x000000), track: color(0xFFFFFF, 0.18), arc: color(0xFFFFFF), road: color(0xFFFFFF, 0.85), line: color(0x000000)),
]

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for look in looks {
  let size = 1024
  // No alpha channel: the App Store rejects icons that have one.
  let context = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
  context.setFillColor(look.background)
  context.fill(CGRect(x: 0, y: 0, width: size, height: size))

  let center = CGPoint(x: 512, y: 452)
  let radius: CGFloat = 322
  func arc(_ from: Double, _ to: Double, _ stroke: CGColor) {
    // Shares of a 220° sweep that starts low on the left.
    func angle(_ share: Double) -> CGFloat { CGFloat((200 - 220 * share) * .pi / 180) }
    context.addArc(center: center, radius: radius, startAngle: angle(from), endAngle: angle(to), clockwise: true)
    context.setStrokeColor(stroke)
    context.setLineWidth(92)
    context.setLineCap(.round)
    context.strokePath()
  }
  arc(0, 1, look.track)
  arc(0, 0.70, look.arc)

  // The needle: a road that narrows towards where the dial points.
  context.saveGState()
  context.translateBy(x: center.x, y: center.y)
  context.rotate(by: CGFloat(-(220 * 0.70 - 110)) * .pi / 180)
  let road = CGMutablePath()
  road.move(to: CGPoint(x: -84, y: -96))
  road.addLine(to: CGPoint(x: -17, y: 232))
  road.addQuadCurve(to: CGPoint(x: 17, y: 232), control: CGPoint(x: 0, y: 252))
  road.addLine(to: CGPoint(x: 84, y: -96))
  road.addQuadCurve(to: CGPoint(x: -84, y: -96), control: CGPoint(x: 0, y: -150))
  context.addPath(road)
  context.setFillColor(look.road)
  context.fillPath()
  context.setFillColor(look.line)
  for (bottom, height, width) in [(-78.0, 74.0, 24.0), (32.0, 58.0, 17.0), (124.0, 42.0, 11.0)] {
    context.addPath(CGPath(roundedRect: CGRect(x: -width / 2, y: bottom, width: width, height: height), cornerWidth: width / 3, cornerHeight: width / 3, transform: nil))
    context.fillPath()
  }
  context.restoreGState()

  let file = folder.appendingPathComponent("icon-\(look.name).png")
  let destination = CGImageDestinationCreateWithURL(file as CFURL, "public.png" as CFString, 1, nil)!
  CGImageDestinationAddImage(destination, context.makeImage()!, nil)
  CGImageDestinationFinalize(destination)
}
