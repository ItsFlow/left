import CoreGraphics
import Foundation

/// Turns an SVG `d` attribute into a `CGPath`.
///
/// This exists so the provider marks *are* the vendored first-party artwork
/// rather than a redrawing of it. `Assets/provider-marks/*.svg` holds the bytes
/// retrieved from claude.ai, chatgpt.com, and grok.com; `ProviderMarkGeometry` holds the
/// same `d` strings; this turns them into something AppKit can fill. Nothing in
/// the pipeline is free to reinterpret a curve.
///
/// It implements exactly the commands those two assets use — `M L H V C Z`,
/// absolute and relative — and refuses anything else. Skipping an unrecognised
/// command would silently redraw a trademark, which is the failure the whole
/// change exists to prevent, so an unimplemented command is an error and a
/// future asset that needs arcs will say so loudly.
public enum SVGPath {
  public enum ParseError: Error, Equatable {
    /// A command letter we do not implement (`A`, `S`, `Q`, `T`).
    case unsupportedCommand(Character)
    /// A command whose coordinate list ran out mid-way.
    case truncatedCommand(Character)
    /// A number the scanner could not read.
    case malformedNumber(String)
    /// A drawing command before any `moveto`.
    case missingInitialMove
  }

  public static func path(from d: String) throws -> CGPath {
    var scanner = Scanner(d)
    let path = CGMutablePath()
    var current = CGPoint.zero
    var subpathStart = CGPoint.zero
    var hasSubpath = false
    var command: Character?

    while true {
      scanner.skipSeparators()
      if scanner.isAtEnd {
        break
      }
      if let letter = scanner.takeCommandLetter() {
        command = letter
      } else if command == nil {
        throw ParseError.missingInitialMove
      } else if command == "M" {
        // Coordinate pairs after a `moveto` are implicit `lineto`s. Treating
        // them as further moves would explode one closed silhouette into a
        // scatter of empty subpaths.
        command = "L"
      } else if command == "m" {
        command = "l"
      }
      guard let letter = command else {
        throw ParseError.missingInitialMove
      }

      let relative = letter.isLowercase
      switch Character(letter.uppercased()) {
      case "M":
        let point = try scanner.takePoint(letter, relativeTo: relative ? current : .zero)
        path.move(to: point)
        current = point
        subpathStart = point
        hasSubpath = true
      case "L":
        try requireSubpath(hasSubpath)
        let point = try scanner.takePoint(letter, relativeTo: relative ? current : .zero)
        path.addLine(to: point)
        current = point
      case "H":
        try requireSubpath(hasSubpath)
        let x = try scanner.takeNumber(letter)
        current = CGPoint(x: relative ? current.x + x : x, y: current.y)
        path.addLine(to: current)
      case "V":
        try requireSubpath(hasSubpath)
        let y = try scanner.takeNumber(letter)
        current = CGPoint(x: current.x, y: relative ? current.y + y : y)
        path.addLine(to: current)
      case "C":
        try requireSubpath(hasSubpath)
        let origin = relative ? current : .zero
        let control1 = try scanner.takePoint(letter, relativeTo: origin)
        let control2 = try scanner.takePoint(letter, relativeTo: origin)
        let end = try scanner.takePoint(letter, relativeTo: origin)
        path.addCurve(to: end, control1: control1, control2: control2)
        current = end
      case "Z":
        try requireSubpath(hasSubpath)
        path.closeSubpath()
        current = subpathStart
      default:
        throw ParseError.unsupportedCommand(letter)
      }
    }
    return path.copy() ?? path
  }

  private static func requireSubpath(_ hasSubpath: Bool) throws {
    guard hasSubpath else {
      throw ParseError.missingInitialMove
    }
  }

  /// How many `moveto`s the path contains. The provider marks are unions of
  /// separate closed pieces, so losing one is a visible hole rather than a
  /// rounding difference — worth asserting on directly.
  public static func subpathCount(of path: CGPath) -> Int {
    var count = 0
    path.applyWithBlock { element in
      if element.pointee.type == .moveToPoint {
        count += 1
      }
    }
    return count
  }

  // MARK: Scanning

  private struct Scanner {
    private let characters: [Character]
    private var index: Int = 0

    init(_ string: String) {
      characters = Array(string)
    }

    var isAtEnd: Bool { index >= characters.count }

    mutating func skipSeparators() {
      while index < characters.count,
        characters[index] == " " || characters[index] == ","
          || characters[index] == "\n" || characters[index] == "\r"
          || characters[index] == "\t"
      {
        index += 1
      }
    }

    mutating func takeCommandLetter() -> Character? {
      guard index < characters.count else {
        return nil
      }
      let character = characters[index]
      // `e` only ever appears inside a number's exponent, never as a command.
      guard character.isLetter, character != "e", character != "E" else {
        return nil
      }
      index += 1
      return character
    }

    mutating func takeNumber(_ command: Character) throws -> CGFloat {
      skipSeparators()
      let start = index
      if index < characters.count,
        characters[index] == "-" || characters[index] == "+"
      {
        index += 1
      }
      var sawDigit = false
      while index < characters.count,
        characters[index].isNumber || characters[index] == "."
      {
        sawDigit = sawDigit || characters[index].isNumber
        index += 1
      }
      if index < characters.count,
        characters[index] == "e" || characters[index] == "E"
      {
        index += 1
        if index < characters.count,
          characters[index] == "-" || characters[index] == "+"
        {
          index += 1
        }
        while index < characters.count, characters[index].isNumber {
          index += 1
        }
      }
      guard sawDigit else {
        index = start
        throw ParseError.truncatedCommand(command)
      }
      let text = String(characters[start..<index])
      guard let value = Double(text) else {
        throw ParseError.malformedNumber(text)
      }
      return CGFloat(value)
    }

    mutating func takePoint(
      _ command: Character,
      relativeTo origin: CGPoint
    ) throws -> CGPoint {
      let x = try takeNumber(command)
      let y = try takeNumber(command)
      return CGPoint(x: origin.x + x, y: origin.y + y)
    }
  }
}
