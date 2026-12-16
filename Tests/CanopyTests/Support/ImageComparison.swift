#if canImport(UIKit)
  import CoreGraphics
  import Foundation
  import ImageIO
  import UniformTypeIdentifiers

  /// Two PNG images compared pixel by pixel, as 8-bit sRGB with alpha.
  struct ImageComparison {
    /// How far a channel may differ, out of 255, before its pixel counts as changed: room for
    /// the rendering differences between two Macs on the same simulator runtime.
    static let tolerance = 2

    /// How the two images differ, or `nil` where they match.
    enum Difference: Equatable, CustomStringConvertible {
      case size(actual: Pixels.Size, expected: Pixels.Size)
      case pixels(count: Int, largest: Int)

      var description: String {
        switch self {
        case .size(let actual, let expected):
          return "drawn \(actual), approved \(expected)"
        case .pixels(let count, let largest):
          return "\(count) pixels differ, the largest channel by \(largest) of 255"
        }
      }
    }

    let actual: Pixels
    let expected: Pixels

    init(actual: Data, expected: Data) throws {
      self.actual = try Pixels(png: actual)
      self.expected = try Pixels(png: expected)
    }

    /// How the images differ, or `nil` where every channel of every pixel is within `tolerance`.
    var difference: Difference? {
      guard actual.size == expected.size else {
        return .size(actual: actual.size, expected: expected.size)
      }

      guard actual.bytes != expected.bytes else {
        return nil
      }

      var count = 0
      var largest = 0

      for y in 0..<actual.size.height {
        for x in 0..<actual.size.width {
          let most = channelDifference(x: x, y: y)

          if most > Self.tolerance {
            count += 1
            largest = max(largest, most)
          }
        }
      }

      return count == 0 ? nil : .pixels(count: count, largest: largest)
    }

    /// The approved image dimmed, with every pixel that differs, or that only one of the two
    /// images covers, in solid red, at the larger of the two sizes, as PNG bytes.
    func diffPNG() throws -> Data {
      let width = max(actual.size.width, expected.size.width)
      let height = max(actual.size.height, expected.size.height)
      var bytes = [UInt8](repeating: 0, count: width * height * 4)

      for y in 0..<height {
        for x in 0..<width {
          let out = (y * width + x) * 4
          let inActual = x < actual.size.width && y < actual.size.height
          let inExpected = x < expected.size.width && y < expected.size.height
          let changed =
            !inActual || !inExpected
            || channelDifference(x: x, y: y) > Self.tolerance

          if changed {
            bytes[out..<out + 4] = [255, 0, 0, 255]
          } else {
            let source = (y * expected.size.width + x) * 4

            for channel in 0..<3 {
              bytes[out + channel] = Self.dimmed(expected.bytes[source + channel])
            }

            bytes[out + 3] = 255
          }
        }
      }

      return try Pixels(size: Pixels.Size(width: width, height: height), bytes: bytes).png()
    }

    /// The largest difference of one channel between the two images at the pixel `x`, `y`,
    /// which both cover.
    private func channelDifference(x: Int, y: Int) -> Int {
      let mine = (y * actual.size.width + x) * 4
      let theirs = (y * expected.size.width + x) * 4

      var most = 0

      for channel in 0..<4 {
        most = max(
          most, abs(Int(actual.bytes[mine + channel]) - Int(expected.bytes[theirs + channel])))
      }

      return most
    }

    /// `value` faded three quarters of the way to white.
    private static func dimmed(_ value: UInt8) -> UInt8 {
      UInt8((Int(value) + 3 * 255) / 4)
    }
  }

  /// An image as rows of 8-bit RGBA in sRGB, alpha premultiplied.
  struct Pixels {
    struct Size: Equatable, CustomStringConvertible {
      let width: Int
      let height: Int

      var description: String {
        "\(width)x\(height)"
      }
    }

    enum Failure: Error {
      case undecodable
      case unencodable
    }

    let size: Size
    let bytes: [UInt8]

    init(size: Size, bytes: [UInt8]) {
      self.size = size
      self.bytes = bytes
    }

    /// The pixels of a PNG image.
    init(png: Data) throws {
      guard let source = CGImageSourceCreateWithData(png as CFData, nil),
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
      else {
        throw Failure.undecodable
      }

      let size = Size(width: image.width, height: image.height)
      var bytes = [UInt8](repeating: 0, count: size.width * size.height * 4)
      let drawn = bytes.withUnsafeMutableBytes { buffer in
        guard let context = Pixels.context(size, buffer.baseAddress) else {
          return false
        }

        context.draw(image, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))

        return true
      }

      guard drawn else {
        throw Failure.undecodable
      }

      self.size = size
      self.bytes = bytes
    }

    /// These pixels as PNG bytes.
    func png() throws -> Data {
      var copy = bytes
      let image = copy.withUnsafeMutableBytes { buffer in
        Pixels.context(size, buffer.baseAddress)?.makeImage()
      }
      let data = NSMutableData()

      guard let image,
        let destination = CGImageDestinationCreateWithData(
          data, UTType.png.identifier as CFString, 1, nil)
      else {
        throw Failure.unencodable
      }

      CGImageDestinationAddImage(destination, image, nil)

      guard CGImageDestinationFinalize(destination) else {
        throw Failure.unencodable
      }

      return data as Data
    }

    private static func context(_ size: Size, _ memory: UnsafeMutableRawPointer?) -> CGContext? {
      guard let space = CGColorSpace(name: CGColorSpace.sRGB) else {
        return nil
      }

      return CGContext(
        data: memory, width: size.width, height: size.height, bitsPerComponent: 8,
        bytesPerRow: size.width * 4, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
  }
#endif
