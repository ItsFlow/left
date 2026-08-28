import AppKit
import CoreGraphics

/// Left's mark: an open ring, drawn from scratch here.
///
/// The mark it replaces was a tapered vessel with a level in it, and it read as
/// a half-full drinking glass — the wrong register for an allowance, and a
/// metaphor the captain rejected. A ring says the same thing with one shape and
/// no container: this much of the circle is still yours. It is also the shape
/// macOS already uses for the idea (Activity, Storage, Battery), it has no thin
/// features to lose at 16 px, and it carries its whole silhouette in alpha so
/// the template recolours in any menu bar.
public enum LeftMark {
  /// How much of the circle the arc covers. It is a constant on purpose: the
  /// mark is identity, the numbers beside it are data. An arc that tracked the
  /// real allowance would have to invent a sweep whenever the providers are
  /// unreadable, and an icon that lies is worse than an icon that is static.
  ///
  /// The status item does not carry this mark once a reading exists — it
  /// carries the providers' own marks and their real percentages — so the ring
  /// is never sitting next to live numbers it disagrees with.
  public static let remainingSweep: CGFloat = 0.72

  public static let templateHeight: CGFloat = 14
  public static let templateWidth: CGFloat = 14

  /// Where the arc starts, in AppKit's degrees: twelve o'clock, sweeping
  /// clockwise, which is the direction every progress ring on the platform
  /// reads in.
  private static let startAngle: CGFloat = 90

  // MARK: Iconset

  public struct IconsetEntry: Sendable {
    public let points: Int
    public let scale: Int

    public var pixels: Int { points * scale }
    public var fileName: String {
      let suffix = scale == 1 ? "" : "@\(scale)x"
      return "icon_\(points)x\(points)\(suffix).png"
    }
  }

  /// The ten entries `iconutil` expects for a Mac app icon.
  public static let iconsetEntries: [IconsetEntry] = [16, 32, 128, 256, 512]
    .flatMap { points in
      [1, 2].map { IconsetEntry(points: points, scale: $0) }
    }

  // MARK: Probes
  //
  // Expressed in top-left relative coordinates so the drawing code and the
  // legibility tests describe the same three places: on the arc, in the hole
  // it encloses, and in the gap that keeps it from being a closed circle.

  public static let arcProbeRect = CGRect(
    x: 0.46,
    y: 0.70,
    width: 0.08,
    height: 0.09
  )
  public static let holeProbeRect = CGRect(
    x: 0.44,
    y: 0.44,
    width: 0.12,
    height: 0.12
  )
  /// The gap's midpoint sits at 140° — up and to the left — which is where the
  /// clockwise sweep leaves off.
  public static let gapProbeRect = CGRect(
    x: 0.28,
    y: 0.31,
    width: 0.08,
    height: 0.08
  )

  // MARK: Images

  public static func appIcon(pixelSize: CGFloat) -> NSImage {
    NSImage(
      size: NSSize(width: pixelSize, height: pixelSize),
      flipped: false
    ) { _ in
      drawAppIcon(side: pixelSize)
      return true
    }
  }

  public static func appIconPNG(pixelSize: Int) -> Data? {
    let side = CGFloat(pixelSize)
    guard
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
      )
    else {
      return nil
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    drawAppIcon(side: side)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
  }

  /// The template image. Shape lives entirely in the alpha channel, so macOS
  /// can recolour it for light, dark, and highlighted menu bars.
  public static func template(height: CGFloat = templateHeight) -> NSImage {
    let side = height
    let image = NSImage(
      size: NSSize(width: side, height: side),
      flipped: false
    ) { rect in
      // Proportionally chunkier than the app icon: there is no plate around it
      // and no room for a hairline to survive.
      let stroke = max(1, (side * 0.18).rounded())
      let radius = max(stroke, (side * 0.28).rounded())
      drawRing(
        in: rect,
        radius: radius,
        strokeWidth: stroke,
        colour: .black
      )
      return true
    }
    image.isTemplate = true
    return image
  }

  // MARK: Drawing

  private static func drawAppIcon(side: CGFloat) {
    let canvas = NSRect(x: 0, y: 0, width: side, height: side)
    let margin = (side * 0.055).rounded()
    let plate = canvas.insetBy(dx: margin, dy: margin)
    let plateRadius = plate.width * 0.2237

    let gradient = NSGradient(
      starting: Palette.iconTop,
      ending: Palette.iconBottom
    )
    let plaquePath = NSBezierPath(
      roundedRect: plate,
      xRadius: plateRadius,
      yRadius: plateRadius
    )
    gradient?.draw(in: plaquePath, angle: -90)

    if side >= 32 {
      Palette.border.setStroke()
      let hairline = NSBezierPath(
        roundedRect: plate.insetBy(dx: 0.5, dy: 0.5),
        xRadius: plateRadius,
        yRadius: plateRadius
      )
      hairline.lineWidth = 1
      hairline.stroke()
    }

    // Rounded to whole pixels so the 16 px icon lands on the grid instead of
    // turning into grey mush.
    let stroke = max(1, (side * 0.105).rounded())
    let radius = max(stroke, (side * 0.24).rounded())
    drawRing(
      in: canvas,
      radius: radius,
      strokeWidth: stroke,
      colour: Palette.primary
    )
  }

  /// One arc, one stroke, round caps. Everything the mark is.
  private static func drawRing(
    in rect: NSRect,
    radius: CGFloat,
    strokeWidth: CGFloat,
    colour: NSColor
  ) {
    let path = NSBezierPath()
    path.appendArc(
      withCenter: NSPoint(x: rect.midX, y: rect.midY),
      radius: radius,
      startAngle: startAngle,
      endAngle: startAngle - 360 * remainingSweep,
      clockwise: true
    )
    path.lineWidth = strokeWidth
    path.lineCapStyle = .round
    colour.setStroke()
    path.stroke()
  }
}
