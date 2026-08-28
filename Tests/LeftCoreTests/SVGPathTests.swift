import CoreGraphics
import Foundation
import Testing

@testable import LeftCore

/// The parser exists so the vendored first-party SVGs are the geometry, rather
/// than a redrawing of them. These tests pin the commands the official
/// assets actually use — `M`, `L`, `H`, `V`, `C`, `Z` — plus the relative forms
/// and implicit repeats an asset refresh could introduce.

@Test("a straight-sided subpath parses to its own points")
func parsesLinesAndClose() throws {
  let path = try SVGPath.path(from: "M0 0L10 0L10 10Z")

  #expect(path.boundingBoxOfPath == CGRect(x: 0, y: 0, width: 10, height: 10))
  #expect(SVGPath.subpathCount(of: path) == 1)
}

@Test("horizontal and vertical shorthands carry the other coordinate forward")
func parsesShorthandAxes() throws {
  let path = try SVGPath.path(from: "M2 3H12V13Z")

  #expect(
    path.boundingBoxOfPath == CGRect(x: 2, y: 3, width: 10, height: 10)
  )
}

@Test("a cubic curve contributes its control hull to the geometry")
func parsesCubicCurves() throws {
  let path = try SVGPath.path(from: "M0 0C0 10 10 10 10 0")

  // The curve leaves and returns to y = 0, so only a real cubic — not a
  // straight line between the endpoints — has height here.
  #expect(path.boundingBoxOfPath.height > 4)
  #expect(path.boundingBoxOfPath.width == 10)
}

@Test("relative commands are resolved against the current point")
func parsesRelativeCommands() throws {
  let absolute = try SVGPath.path(from: "M10 10L20 10L20 20Z")
  let relative = try SVGPath.path(from: "m10 10l10 0l0 10z")

  #expect(absolute.boundingBoxOfPath == relative.boundingBoxOfPath)
}

/// `M10 10 20 10 20 20` is three points, not three moves: SVG treats the
/// coordinate pairs after an initial `M` as implicit `L`s. Getting this wrong
/// turns one closed silhouette into a scatter of empty subpaths.
@Test("repeated coordinates after a moveto are implicit linetos")
func implicitLinetosFollowAMoveto() throws {
  let implicit = try SVGPath.path(from: "M10 10 20 10 20 20Z")
  let explicit = try SVGPath.path(from: "M10 10L20 10L20 20Z")

  #expect(SVGPath.subpathCount(of: implicit) == 1)
  #expect(implicit.boundingBoxOfPath == explicit.boundingBoxOfPath)
}

@Test("every subpath in a multi-part mark survives the parse")
func parsesEverySubpath() throws {
  let path = try SVGPath.path(from: "M0 0H2V2Z M10 10H12V12Z M20 20H22V22Z")

  #expect(SVGPath.subpathCount(of: path) == 3)
  #expect(path.boundingBoxOfPath.maxX == 22)
}

/// Silently dropping a command we do not implement would quietly redraw the
/// logo, which is the exact failure this whole change exists to prevent.
@Test("an unimplemented command is refused rather than skipped")
func unsupportedCommandsThrow() {
  #expect(throws: SVGPath.ParseError.self) {
    try SVGPath.path(from: "M0 0A5 5 0 0 1 10 10")
  }
}

@Test("a malformed coordinate list is refused")
func truncatedCommandsThrow() {
  #expect(throws: SVGPath.ParseError.self) {
    try SVGPath.path(from: "M0 0L10")
  }
}
