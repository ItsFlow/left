import AppKit
import CoreGraphics

/// The three provider glyphs — each one its vendor's own published mark.
///
/// These used to be a cloud and a hexagonal ring: shapes invented here to stand
/// in for logos we felt we could not draw. That was the wrong call. A status
/// item exists to be recognised at a glance, and an interpretation of a logo is
/// recognised as nothing. So the app now draws exactly what Anthropic,
/// OpenAI, and xAI publish, from their own sites, unaltered:
///
///   - `Assets/provider-marks/` holds the retrieved SVG bytes.
///   - `ProviderMarkGeometry` holds their `d` attributes, verbatim.
///   - `SVGPath` turns those into a `CGPath`. Nothing redraws anything.
///   - `ProviderMarkProvenanceTests` fails if any link in that chain moves.
///
/// `docs/provider-marks.md` records the sources, hashes, and the trademark
/// terms this relies on.
///
/// Only two things are adapted, both rendering rather than geometry: the
/// artwork is scaled to a requested height by its own ink bounds, and in the
/// menu bar it is drawn as a monochrome template because macOS requires status
/// items to hand their appearance to the system. The overlay draws each mark in
/// its vendor's own colour.
public enum ProviderMark: String, CaseIterable, Sendable {
  /// Anthropic's Claude mark: the radiating burst from claude.ai.
  case claude

  /// OpenAI's ChatGPT mark: the interlaced knot from chatgpt.com. It stands
  /// for the provider, not the product — the allowance behind it is the Codex
  /// CLI's, which is why the overlay row is labelled `ChatGPT / Codex` rather
  /// than by the mark alone.
  case gpt

  /// xAI's Grok mark: the two white blades from grok.com's favicon, without
  /// the rounded plate the favicon sits on.
  case grok

  /// Explicit three-way map. Unknown quota-axi ids must not silently become
  /// GPT — that was how a third provider would have been mislabelled.
  public static func forProvider(_ id: String) -> ProviderMark? {
    switch id {
    case "claude":
      return .claude
    case "codex":
      return .gpt
    case "grok":
      return .grok
    default:
      return nil
    }
  }

  // No spoken name lives here. VoiceOver hears a provider through
  // `ProviderPresentation.shortName` in the status item and `displayName` in
  // the overlay, and both mark images are explicitly hidden from
  // accessibility — a logo read aloud beside the name it already carries is
  // noise. Naming a mark twice is how the two drift apart.

  private var geometry: ProviderMarkGeometry.Mark {
    ProviderMarkGeometry.forMark(self)
  }

  // MARK: Metrics

  /// The parsed artwork and its own ink bounds, resolved once: four thousand
  /// characters of path data re-parsed on every menu-bar redraw would be silly.
  /// `CGPath` is immutable here and only ever read, hence `@unchecked`.
  private struct Artwork: @unchecked Sendable {
    let path: CGPath
    let inkBounds: CGRect
  }

  private static let artwork: [ProviderMark: Artwork] = {
    var table: [ProviderMark: Artwork] = [:]
    for mark in ProviderMark.allCases {
      let data = ProviderMarkGeometry.forMark(mark).pathData
      guard let path = try? SVGPath.path(from: data) else {
        continue
      }
      table[mark] = Artwork(path: path, inkBounds: path.boundingBoxOfPath)
    }
    return table
  }()

  /// How wide the glyph is for a given height — the vendor's proportion, never
  /// a shape squeezed to fit our grid. The published marks are square within a percent,
  /// so this stays close to 1 and the compact status stays compact.
  public var aspectRatio: CGFloat {
    let box = Self.artwork[self]?.inkBounds ?? .zero
    guard box.height > 0 else {
      return 1
    }
    return box.width / box.height
  }

  public func width(forHeight height: CGFloat) -> CGFloat {
    (height * aspectRatio).rounded()
  }

  // MARK: Images

  /// The menu-bar form. Shape lives entirely in the alpha channel, so macOS
  /// owns the light, dark, and click-highlighted appearances — which is not a
  /// stylistic choice but the only way a status item behaves correctly.
  public func template(height: CGFloat) -> NSImage {
    let image = NSImage(
      size: NSSize(width: width(forHeight: height), height: height),
      flipped: false
    ) { rect in
      draw(in: rect, colour: .black)
      return true
    }
    image.isTemplate = true
    return image
  }

  /// The overlay form, in the vendor's own colour for a dark background. The
  /// surface is always dark, so this is always the asset's dark-scheme fill.
  public func officialColourImage(height: CGFloat) -> NSImage {
    NSImage(
      size: NSSize(width: width(forHeight: height), height: height),
      flipped: false
    ) { rect in
      draw(in: rect, colour: officialColour)
      return true
    }
  }

  /// The fill the vendor's own asset declares for a dark background: Anthropic
  /// ships `#D97757` outright, chatgpt.com's favicon carries `#fff` under
  /// `prefers-color-scheme: dark`, and grok.com's favicon fills the mark
  /// `#FCFCFC` on its dark plate.
  public var officialColour: NSColor {
    Self.colour(fromHex: geometry.officialFillDark) ?? .white
  }

  // MARK: Drawing

  private func draw(in rect: NSRect, colour: NSColor) {
    guard
      let artwork = Self.artwork[self],
      let context = NSGraphicsContext.current?.cgContext
    else {
      return
    }
    let box = artwork.inkBounds
    guard box.width > 0, box.height > 0 else {
      return
    }

    context.saveGState()
    defer { context.restoreGState() }

    // Fit by the artwork's ink rather than its viewBox: each vendor pads its
    // favicon for a different plate, and matching those paddings would make one
    // mark optically smaller than the other beside the same digits.
    let scale = min(rect.width / box.width, rect.height / box.height)
    context.translateBy(x: rect.minX, y: rect.minY)
    // SVG counts y downwards; AppKit counts it up. Without this the burst is
    // upside down.
    context.translateBy(x: rect.width / 2, y: rect.height / 2)
    context.scaleBy(x: scale, y: -scale)
    context.translateBy(x: -box.midX, y: -box.midY)

    context.addPath(artwork.path)
    colour.setFill()
    // Non-zero, as the browsers render these: the knot's pieces are a union,
    // not a set of holes punched in each other.
    context.fillPath(using: .winding)
  }

  private static func colour(fromHex hex: String) -> NSColor? {
    var text = hex
    if text.hasPrefix("#") {
      text.removeFirst()
    }
    guard text.count == 6, let value = Int(text, radix: 16) else {
      return nil
    }
    return NSColor(
      srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
      green: CGFloat((value >> 8) & 0xFF) / 255,
      blue: CGFloat(value & 0xFF) / 255,
      alpha: 1
    )
  }
}
