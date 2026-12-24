import CoreGraphics

public enum Spacing {
  public static let margin: CGFloat = 20
  public static let xxs: CGFloat = 4
  public static let xs: CGFloat = 8
  public static let s: CGFloat = 12
  public static let m: CGFloat = 16
  public static let l: CGFloat = 24
  public static let xl: CGFloat = 32

  public static let all: [CGFloat] = [xxs, xs, s, m, l, xl]
}

public enum Radius {
  public static let card: CGFloat = 20
  public static let control: CGFloat = 12
}

/// The smallest comfortable touch target.
public let minimumTouchTarget: CGFloat = 44
