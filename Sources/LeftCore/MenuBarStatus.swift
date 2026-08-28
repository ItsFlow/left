import AppKit
import CoreGraphics

/// The status item itself, as a single template image.
///
/// It used to be the app mark plus `Claude 84% · GPT 88%`, where the mark
/// carried no information and the provider names cost most of the width. It is
/// now the providers' own marks against their own numbers:
///
///     [Claude] 84%  ·  [ChatGPT] 88%
///
/// Why one composed image rather than an attributed title with image
/// attachments: attachment images in a button's attributed title are not
/// treated as templates, so they would keep their own colour on a light menu
/// bar and under click highlight. Drawing the glyphs *and* the digits into one
/// image's alpha channel hands every appearance back to macOS, which is what
/// makes the readout behave in both menu bars. `NSImage(size:flipped:
/// drawingHandler:)` re-renders per backing scale, so the digits stay crisp on
/// Retina.
public enum MenuBarStatus {
  public static let height: CGFloat = 16
  public static let glyphHeight: CGFloat = 11

  private static let glyphGap: CGFloat = 3
  private static let separator = "·"
  private static let separatorGap: CGFloat = 6
  private static let edgePadding: CGFloat = 2

  private static var font: NSFont {
    .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
  }

  private static var separatorFont: NSFont {
    .systemFont(ofSize: 11, weight: .semibold)
  }

  public struct Entry: Equatable, Sendable {
    public let mark: ProviderMark
    /// What is drawn: `50%`, `~40%` when it is the last known reading, or a
    /// marker when there is no number to print.
    public let text: String
    /// The same thing said out loud, with the provider named. A bare
    /// percentage with no provider attached is exactly the ambiguity the
    /// compact status exists to remove.
    public let spoken: String
  }

  /// `refreshFailed` restates a live reading as the last known one. After a
  /// failed refresh the numbers on screen are the previous report's, and a
  /// status item that keeps printing them unmarked is lying about how current
  /// they are.
  public static func entries(
    for presentation: UsagePresentation?,
    refreshFailed: Bool = false
  ) -> [Entry] {
    guard let presentation else {
      return []
    }
    return presentation.providers.map { provider in
      let health =
        refreshFailed && provider.health == .fresh ? .stale : provider.health
      return Entry(
        mark: provider.mark,
        text: PlainLanguage.compactValue(
          health: health,
          remainingPercent: provider.remainingPercent,
          isMissing: provider.isMissing
        ),
        spoken: """
          \(provider.shortName) \
          \(
            PlainLanguage.spokenValue(
              health: health,
              remainingPercent: provider.remainingPercent
            )
          )
          """
      )
    }
  }

  public static func accessibilityLabel(for entries: [Entry]) -> String {
    guard !entries.isEmpty else {
      return "\(AppIdentity.name) — no reading yet"
    }
    return entries.map(\.spoken).joined(separator: ", ")
  }

  /// Before the first successful read there is nothing truthful to print, so
  /// the status item falls back to identity rather than inventing a number.
  public static func image(for entries: [Entry]) -> NSImage {
    guard !entries.isEmpty else {
      return LeftMark.template()
    }
    let attributes: [NSAttributedString.Key: Any] = [
      .font: font,
      .foregroundColor: NSColor.black,
    ]
    let separatorAttributes: [NSAttributedString.Key: Any] = [
      .font: separatorFont,
      .foregroundColor: NSColor.black,
    ]
    let separatorSize = separator.size(withAttributes: separatorAttributes)

    var width = edgePadding * 2
    for (index, entry) in entries.enumerated() {
      if index > 0 {
        width += separatorGap * 2 + separatorSize.width
      }
      width += entry.mark.width(forHeight: glyphHeight) + glyphGap
      width += entry.text.size(withAttributes: attributes).width
    }

    let image = NSImage(
      size: NSSize(width: width.rounded(.up), height: height),
      flipped: false
    ) { rect in
      var x = rect.minX + edgePadding
      for (index, entry) in entries.enumerated() {
        if index > 0 {
          draw(
            separator,
            attributes: separatorAttributes,
            at: x + separatorGap,
            in: rect
          )
          x += separatorGap * 2 + separatorSize.width
        }
        let glyphWidth = entry.mark.width(forHeight: glyphHeight)
        entry.mark.template(height: glyphHeight)
          .draw(
            in: NSRect(
              x: x,
              y: rect.midY - glyphHeight / 2,
              width: glyphWidth,
              height: glyphHeight
            )
          )
        x += glyphWidth + glyphGap
        draw(entry.text, attributes: attributes, at: x, in: rect)
        x += entry.text.size(withAttributes: attributes).width
      }
      return true
    }
    image.isTemplate = true
    return image
  }

  private static func draw(
    _ text: String,
    attributes: [NSAttributedString.Key: Any],
    at x: CGFloat,
    in rect: NSRect
  ) {
    let size = text.size(withAttributes: attributes)
    text.draw(
      at: NSPoint(x: x, y: rect.midY - size.height / 2),
      withAttributes: attributes
    )
  }
}
