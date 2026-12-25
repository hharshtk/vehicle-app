#if DEBUG
/// Numbers that look random and are the same for the same seed, on every device and in every version of Swift.
public struct FixtureRandom: Sendable {
  private var state: UInt64

  public init(seed: UInt64) { state = seed }

  /// 0 up to, but not including, 1.
  private mutating func next() -> Double {
    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return Double(state >> 33) / Double(1 << 31)
  }

  public mutating func next(in range: ClosedRange<Double>) -> Double {
    range.lowerBound + (range.upperBound - range.lowerBound) * next()
  }

  public mutating func next(in range: ClosedRange<Int>) -> Int { range.lowerBound + Int(next() * Double(range.count)) }
}
#endif
