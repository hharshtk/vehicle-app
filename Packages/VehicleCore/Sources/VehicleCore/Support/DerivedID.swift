import Foundation

extension UUID {
  /// A standard version 5 UUID: the same namespace and name always give the same ID.
  ///
  /// Two phones that create the same thing while offline then agree on one record.
  public init(namespace: UUID, name: String) {
    let hash = SHA1.hash(withUnsafeBytes(of: namespace.uuid, Array.init) + Array(name.utf8))
    self.init(
      uuid: (
        hash[0], hash[1], hash[2], hash[3], hash[4], hash[5], (hash[6] & 0x0F) | 0x50, hash[7],
        (hash[8] & 0x3F) | 0x80, hash[9], hash[10], hash[11], hash[12], hash[13], hash[14], hash[15]
      ))
  }
}

/// Only for derived IDs, where the UUID standard asks for SHA-1. Not for security.
private enum SHA1 {
  static func hash(_ message: [UInt8]) -> [UInt8] {
    var data = message + [0x80]
    data += [UInt8](repeating: 0, count: (120 - data.count % 64) % 64)
    data += withUnsafeBytes(of: UInt64(message.count * 8).bigEndian, Array.init)

    var state: [UInt32] = [0x6745_2301, 0xEFCD_AB89, 0x98BA_DCFE, 0x1032_5476, 0xC3D2_E1F0]
    for start in stride(from: 0, to: data.count, by: 64) {
      var words = (0..<16).map { index in
        data[(start + index * 4)..<(start + index * 4 + 4)].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
      }
      for i in 16..<80 { words.append(rotate(words[i - 3] ^ words[i - 8] ^ words[i - 14] ^ words[i - 16], 1)) }

      var (a, b, c, d, e) = (state[0], state[1], state[2], state[3], state[4])
      for i in 0..<80 {
        let (mix, constant): (UInt32, UInt32) =
          switch i {
          case 0..<20: ((b & c) | (~b & d), 0x5A82_7999)
          case 20..<40: (b ^ c ^ d, 0x6ED9_EBA1)
          case 40..<60: ((b & c) | (b & d) | (c & d), 0x8F1B_BCDC)
          default: (b ^ c ^ d, 0xCA62_C1D6)
          }
        let next = rotate(a, 5) &+ mix &+ e &+ constant &+ words[i]
        (e, d, c, b, a) = (d, c, rotate(b, 30), a, next)
      }
      for (index, value) in [a, b, c, d, e].enumerated() { state[index] &+= value }
    }
    return state.flatMap { withUnsafeBytes(of: $0.bigEndian, Array.init) }
  }

  private static func rotate(_ value: UInt32, _ bits: UInt32) -> UInt32 { value << bits | value >> (32 - bits) }
}
