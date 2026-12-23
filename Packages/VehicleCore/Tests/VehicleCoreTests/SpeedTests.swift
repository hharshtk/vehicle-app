import Foundation
import Testing
import VehicleCore

@Suite("Speed")
struct SpeedTests {
  @Test func tenVehiclesAndFiveThousandEntries() {
    let garages = (0..<10).map { _ in
      var garage = Garage(start: "2016-01-01", odometer: 0)
      let first = day("2016-01-02")
      for index in 0..<500 {
        garage.fill(first.adding(days: index * 7).description, Decimal(index * 420), 30, full: index % 4 != 3)
      }
      return garage
    }
    let time = ContinuousClock().measure {
      for garage in garages {
        let analysis = garage.analysis
        #expect(analysis.mileage.average != nil)
        #expect(analysis.runningCost() != nil)
      }
    }
    // Unoptimised test builds are several times slower than the app.
    #expect(time < .seconds(1), "Took \(time)")
  }
}
