import SwiftUI

/// An SVG path's `d` attribute as a SwiftUI path, for the provider marks the web form draws from
/// the same data. Reads every command: moves, lines, cubic and quadratic curves, arcs and closes,
/// absolute and relative, with repeated arguments.
struct SVGPath: Shape {
  let data: String
  /// The square the path's coordinates are drawn in (the SVG's `viewBox` side).
  let viewBox: CGFloat

  func path(in rect: CGRect) -> Path {
    let scale = min(rect.width, rect.height) / viewBox
    let transform = CGAffineTransform(translationX: rect.minX, y: rect.minY)
      .scaledBy(x: scale, y: scale)

    return SVGPath.parse(data).applying(transform)
  }

  /// The path `data` describes, in its own coordinates.
  static func parse(_ data: String) -> Path {
    var reader = Reader(data)
    var path = Path()
    var current = CGPoint.zero
    var start = CGPoint.zero
    var lastControl: CGPoint?
    var lastQuadratic: CGPoint?
    var command: Character = "M"

    while let next = reader.command() ?? (reader.hasNumber ? command : nil) {
      let relative = next.isLowercase
      let origin = relative ? current : .zero
      var control: CGPoint?
      var quadratic: CGPoint?

      func point() -> CGPoint? {
        guard let x = reader.number(), let y = reader.number() else {
          return nil
        }

        return CGPoint(x: origin.x + x, y: origin.y + y)
      }

      switch next.uppercased().first {
      case "M":
        guard let to = point() else {
          return path
        }

        path.move(to: to)
        current = to
        start = to
        // Further pairs after a move are lines.
        command = relative ? "l" : "L"
        lastControl = nil
        lastQuadratic = nil

        continue
      case "L":
        guard let to = point() else {
          return path
        }

        path.addLine(to: to)
        current = to
      case "H":
        guard let x = reader.number() else {
          return path
        }

        current = CGPoint(x: (relative ? current.x : 0) + x, y: current.y)
        path.addLine(to: current)
      case "V":
        guard let y = reader.number() else {
          return path
        }

        current = CGPoint(x: current.x, y: (relative ? current.y : 0) + y)
        path.addLine(to: current)
      case "C":
        guard let first = point(), let second = point(), let to = point() else {
          return path
        }

        path.addCurve(to: to, control1: first, control2: second)
        control = second
        current = to
      case "S":
        let first = reflect(lastControl, around: current)

        guard let second = point(), let to = point() else {
          return path
        }

        path.addCurve(to: to, control1: first, control2: second)
        control = second
        current = to
      case "Q":
        guard let middle = point(), let to = point() else {
          return path
        }

        path.addQuadCurve(to: to, control: middle)
        quadratic = middle
        current = to
      case "T":
        let middle = reflect(lastQuadratic, around: current)

        guard let to = point() else {
          return path
        }

        path.addQuadCurve(to: to, control: middle)
        quadratic = middle
        current = to
      case "A":
        guard let rx = reader.number(), let ry = reader.number(),
          let rotation = reader.number(), let large = reader.flag(), let sweep = reader.flag(),
          let to = point()
        else {
          return path
        }

        addArc(
          to: &path, from: current, to: to, radii: CGSize(width: rx, height: ry),
          rotation: rotation, large: large, sweep: sweep)
        current = to
      case "Z":
        path.closeSubpath()
        current = start
      default:
        return path
      }

      command = next
      lastControl = control
      lastQuadratic = quadratic
    }

    return path
  }

  private static func reflect(_ point: CGPoint?, around center: CGPoint) -> CGPoint {
    guard let point else {
      return center
    }

    return CGPoint(x: 2 * center.x - point.x, y: 2 * center.y - point.y)
  }

  /// An elliptical arc as cubic curves, from SVG's endpoint form (the SVG specification,
  /// appendix B.2.4).
  private static func addArc(
    to path: inout Path, from: CGPoint, to: CGPoint, radii: CGSize, rotation: CGFloat,
    large: Bool, sweep: Bool
  ) {
    var rx = abs(radii.width)
    var ry = abs(radii.height)

    guard rx > 0, ry > 0, from != to else {
      path.addLine(to: to)

      return
    }

    let phi = rotation * .pi / 180
    let cosPhi = cos(phi)
    let sinPhi = sin(phi)
    let dx = (from.x - to.x) / 2
    let dy = (from.y - to.y) / 2
    let x1 = cosPhi * dx + sinPhi * dy
    let y1 = -sinPhi * dx + cosPhi * dy
    let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)

    if lambda > 1 {
      rx *= lambda.squareRoot()
      ry *= lambda.squareRoot()
    }

    let numerator = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
    let denominator = rx * rx * y1 * y1 + ry * ry * x1 * x1
    let sign: CGFloat = large == sweep ? -1 : 1
    let factor = sign * (max(0, numerator / denominator)).squareRoot()
    let cx1 = factor * rx * y1 / ry
    let cy1 = -factor * ry * x1 / rx
    let center = CGPoint(
      x: cosPhi * cx1 - sinPhi * cy1 + (from.x + to.x) / 2,
      y: sinPhi * cx1 + cosPhi * cy1 + (from.y + to.y) / 2)

    func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
      let dot = ux * vx + uy * vy
      let length = (ux * ux + uy * uy).squareRoot() * (vx * vx + vy * vy).squareRoot()
      let value = acos(max(-1, min(1, dot / length)))

      return ux * vy - uy * vx < 0 ? -value : value
    }

    let theta = angle(1, 0, (x1 - cx1) / rx, (y1 - cy1) / ry)
    var delta = angle((x1 - cx1) / rx, (y1 - cy1) / ry, (-x1 - cx1) / rx, (-y1 - cy1) / ry)

    if !sweep && delta > 0 {
      delta -= 2 * .pi
    } else if sweep && delta < 0 {
      delta += 2 * .pi
    }

    let segments = max(1, Int((abs(delta) / (.pi / 2)).rounded(.up)))
    let step = delta / CGFloat(segments)
    let handle = 4 / 3 * tan(step / 4)

    func onEllipse(_ t: CGFloat) -> (point: CGPoint, tangent: CGPoint) {
      let x = rx * cos(t)
      let y = ry * sin(t)
      let tx = -rx * sin(t)
      let ty = ry * cos(t)

      return (
        CGPoint(
          x: center.x + cosPhi * x - sinPhi * y, y: center.y + sinPhi * x + cosPhi * y),
        CGPoint(x: cosPhi * tx - sinPhi * ty, y: sinPhi * tx + cosPhi * ty)
      )
    }

    var t = theta

    for _ in 0..<segments {
      let a = onEllipse(t)
      let b = onEllipse(t + step)

      path.addCurve(
        to: b.point,
        control1: CGPoint(x: a.point.x + handle * a.tangent.x, y: a.point.y + handle * a.tangent.y),
        control2: CGPoint(x: b.point.x - handle * b.tangent.x, y: b.point.y - handle * b.tangent.y))
      t += step
    }
  }

  /// Reads commands, numbers and flags from a path's data.
  private struct Reader {
    private let characters: [Character]
    private var index = 0

    init(_ data: String) {
      characters = Array(data)
    }

    private mutating func skipSeparators() {
      while index < characters.count,
        characters[index] == " " || characters[index] == "," || characters[index].isNewline
      {
        index += 1
      }
    }

    var hasNumber: Bool {
      var copy = self

      copy.skipSeparators()

      guard copy.index < copy.characters.count else {
        return false
      }

      let character = copy.characters[copy.index]

      return character.isNumber || character == "-" || character == "+" || character == "."
    }

    mutating func command() -> Character? {
      skipSeparators()

      guard index < characters.count, characters[index].isLetter,
        characters[index] != "e", characters[index] != "E"
      else {
        return nil
      }

      defer { index += 1 }

      return characters[index]
    }

    mutating func flag() -> Bool? {
      skipSeparators()

      guard index < characters.count, characters[index] == "0" || characters[index] == "1" else {
        return nil
      }

      defer { index += 1 }

      return characters[index] == "1"
    }

    mutating func number() -> CGFloat? {
      skipSeparators()

      let begin = index
      var seenDot = false
      var seenExponent = false

      if index < characters.count, characters[index] == "-" || characters[index] == "+" {
        index += 1
      }

      while index < characters.count {
        let character = characters[index]

        if character.isNumber {
          index += 1
        } else if character == ".", !seenDot, !seenExponent {
          seenDot = true
          index += 1
        } else if character == "e" || character == "E", !seenExponent {
          seenExponent = true
          index += 1

          if index < characters.count, characters[index] == "-" || characters[index] == "+" {
            index += 1
          }
        } else {
          break
        }
      }

      guard index > begin, let value = Double(String(characters[begin..<index])) else {
        index = begin

        return nil
      }

      return CGFloat(value)
    }
  }
}
