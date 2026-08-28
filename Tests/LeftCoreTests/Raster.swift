import AppKit
import Foundation

/// Minimal off-screen rasteriser so the marks can be asserted on rather than
/// eyeballed. Draws into a plain bitmap context; no window server involved.
struct Raster {
  let pixelWidth: Int
  let pixelHeight: Int
  private let rep: NSBitmapImageRep

  init(image: NSImage, pixelSize: Int) throws {
    try self.init(
      image: image,
      pixelWidth: pixelSize,
      pixelHeight: pixelSize
    )
  }

  /// Draws the image to fill the given pixel box exactly, so a non-square mark
  /// keeps its own aspect ratio in the probes rather than being letterboxed.
  init(image: NSImage, pixelWidth: Int, pixelHeight: Int) throws {
    self.pixelWidth = pixelWidth
    self.pixelHeight = pixelHeight
    guard
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelWidth,
        pixelsHigh: pixelHeight,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
      )
    else {
      throw RasterError.contextUnavailable
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(
      in: NSRect(
        x: 0,
        y: 0,
        width: CGFloat(pixelWidth),
        height: CGFloat(pixelHeight)
      )
    )
    NSGraphicsContext.restoreGraphicsState()
    self.rep = rep
  }

  func alpha(atX x: Int, y: Int) -> Double {
    Double(rep.colorAt(x: x, y: y)?.alphaComponent ?? 0)
  }

  /// Alpha-weighted luminance, so "brighter" means "more visible ink" and a
  /// transparent pixel cannot masquerade as a dark one.
  func meanLuminance(inRelativeRect rect: CGRect) -> Double {
    reduce(rect) { colour in
      let alpha = Double(colour.alphaComponent)
      let luminance =
        0.2126 * Double(colour.redComponent)
        + 0.7152 * Double(colour.greenComponent)
        + 0.0722 * Double(colour.blueComponent)
      return luminance * alpha
    }
  }

  func meanAlpha(inRelativeRect rect: CGRect) -> Double {
    reduce(rect) { Double($0.alphaComponent) }
  }

  var isFullyDesaturated: Bool {
    for y in 0..<pixelHeight {
      for x in 0..<pixelWidth {
        guard let colour = rep.colorAt(x: x, y: y),
          colour.alphaComponent > 0.02
        else {
          continue
        }
        let red = Double(colour.redComponent)
        let green = Double(colour.greenComponent)
        let blue = Double(colour.blueComponent)
        if abs(red - green) > 0.02 || abs(green - blue) > 0.02 {
          return false
        }
      }
    }
    return true
  }

  var inkCoverage: Double {
    var inked = 0
    for y in 0..<pixelHeight {
      for x in 0..<pixelWidth where alpha(atX: x, y: y) > 0.35 {
        inked += 1
      }
    }
    return Double(inked) / Double(pixelWidth * pixelHeight)
  }

  enum Edge {
    case top
    case bottom
  }

  /// Where the ink sits, left to right, in the first inked row scanning in from
  /// an edge — as a fraction of the width. Enough to pin which way up a mark is
  /// hung without hard-coding a picture of it.
  func inkCentroidX(ofFirstInkedRowFrom edge: Edge) -> Double? {
    let rows =
      edge == .top
      ? Array(0..<pixelHeight)
      : Array((0..<pixelHeight).reversed())
    for y in rows {
      let inked = (0..<pixelWidth).filter { alpha(atX: $0, y: y) > 0.35 }
      if !inked.isEmpty {
        let mean = inked.reduce(0, +) / inked.count
        return Double(mean) / Double(pixelWidth)
      }
    }
    return nil
  }

  /// How many separate runs of ink a ray from the centre to the right edge
  /// crosses. One band gives one run; interlaced strands give several.
  func inkRunsFromCentreToRightEdge() -> Int {
    let y = pixelHeight / 2
    var runs = 0
    var wasInked = false
    for x in (pixelWidth / 2)..<pixelWidth {
      let inked = alpha(atX: x, y: y) > 0.35
      if inked, !wasInked {
        runs += 1
      }
      wasInked = inked
    }
    return runs
  }

  /// The share of pixels where two rasters of the same size disagree about ink.
  /// Two marks that share a silhouette cannot be told apart in a menu bar.
  func silhouetteDifference(from other: Raster) -> Double {
    guard
      pixelWidth == other.pixelWidth,
      pixelHeight == other.pixelHeight
    else {
      return 1
    }
    var different = 0
    for y in 0..<pixelHeight {
      for x in 0..<pixelWidth {
        let mine = alpha(atX: x, y: y) > 0.35
        let theirs = other.alpha(atX: x, y: y) > 0.35
        if mine != theirs {
          different += 1
        }
      }
    }
    return Double(different) / Double(pixelWidth * pixelHeight)
  }

  private func reduce(
    _ rect: CGRect,
    _ value: (NSColor) -> Double
  ) -> Double {
    var total = 0.0
    var count = 0
    for point in points(in: rect) {
      guard let colour = rep.colorAt(x: point.x, y: point.y) else {
        continue
      }
      total += value(colour)
      count += 1
    }
    return count == 0 ? 0 : total / Double(count)
  }

  private func points(in rect: CGRect) -> [(x: Int, y: Int)] {
    // `colorAt` is top-left origin; the probe rectangles are expressed in the
    // same top-left space so the drawing code and the tests agree.
    let minX = Int((rect.minX * Double(pixelWidth)).rounded(.down))
    let maxX = Int((rect.maxX * Double(pixelWidth)).rounded(.up))
    let minY = Int((rect.minY * Double(pixelHeight)).rounded(.down))
    let maxY = Int((rect.maxY * Double(pixelHeight)).rounded(.up))
    var result: [(x: Int, y: Int)] = []
    for y in max(0, minY)..<min(pixelHeight, max(minY + 1, maxY)) {
      for x in max(0, minX)..<min(pixelWidth, max(minX + 1, maxX)) {
        result.append((x: x, y: y))
      }
    }
    return result
  }

  enum RasterError: Error {
    case contextUnavailable
  }
}
