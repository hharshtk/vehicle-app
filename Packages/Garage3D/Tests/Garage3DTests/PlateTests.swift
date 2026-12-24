import CoreGraphics
import Testing
@testable import Garage3D

@Suite struct PlateTests {
  private let area = CGSize(width: 1000, height: 160)

  @Test(arguments: [
    "KA 01 AB 1234", "7", "W", "MH-12-DE-1433", "مصر أ ب ج ١٢٣٤", "品川 500 さ 46-49", "กข 1234 กรุงเทพมหานคร", "महाराष्ट्र १२ एबी ३४५६",
    "京A·12345", "서울 12가 3456", "ÄÖÜ ẤẦẨ gjpqy", "AVERYLONGREGISTRATIONWITHOUTANYSPACES", "one two three four five six seven eight nine ten", "🚗 1",
    "עמד 12-345-67",
  ]) func everyTextFits(text: String) throws {
    let plate = try #require(PlateText(text, in: area))
    let bounds = CGRect(origin: .zero, size: area).insetBy(dx: -0.5, dy: -0.5)
    for frame in plate.frames {
      #expect(bounds.contains(frame), "\(text): \(frame)")
      #expect(frame.width > 0 && frame.height > 0)
    }
    if plate.frames.count == 2 { #expect(plate.frames[0].minY >= plate.frames[1].maxY, "Lines do not touch") }
  }

  @Test(arguments: ["", "   ", "\n\t"]) func nothingEnteredIsABlankPlate(text: String) {
    #expect(PlateText(text, in: area) == nil)
    #expect(PlateArt.image(text) != nil)
  }

  @Test func usualPlatesHaveOneLineAndLongOnesTwo() throws {
    #expect(try #require(PlateText("KA 01 AB 1234", in: area)).lines.count == 1)
    #expect(try #require(PlateText("one two three four five six seven eight nine ten", in: area)).lines.count == 2)
  }

  @Test func spacesAndLineBreaksAreTidied() {
    #expect(PlateText.clean("  KA 01\n AB   1234 ") == "KA 01 AB 1234")
  }
}
