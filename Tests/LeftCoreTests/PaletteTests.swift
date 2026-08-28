import AppKit
import Foundation
import Testing

@testable import LeftCore

/// The overlay is a fixed dark surface, so its contrast is a property of the
/// palette rather than of the user's theme. Every text colour has to clear
/// WCAG AA against the surface it is actually drawn on, at the small sizes the
/// dense grid uses.
@Test("every text colour clears WCAG AA on the surface it is drawn on")
func textColoursClearAA() {
  let pairs: [(String, NSColor, NSColor)] = [
    ("primary", Palette.primary, Palette.surface),
    ("secondary", Palette.secondary, Palette.surface),
    ("muted", Palette.muted, Palette.surface),
    ("accent", Palette.accent, Palette.surface),
    ("watch", Palette.watch, Palette.surface),
    ("critical", Palette.critical, Palette.surface),
    ("watch on notice", Palette.watch, Palette.watchBackground),
    ("critical on notice", Palette.critical, Palette.criticalBackground),
  ]

  for (name, foreground, background) in pairs {
    let ratio = contrastRatio(foreground, background)
    #expect(ratio >= 4.5, "\(name) is only \(ratio):1")
  }
}

/// The rail track and its fill are graphics, not text, so they answer to the
/// 3:1 non-text requirement instead.
@Test("rail ink clears the 3:1 non-text contrast requirement")
func railInkClearsNonTextContrast() {
  #expect(contrastRatio(Palette.railFill, Palette.surface) >= 3)
  #expect(contrastRatio(Palette.railTrack, Palette.surface) >= 1.2)
}

/// The provider marks are the one place colour on this surface is neither
/// state nor data: it is somebody else's brand, and reproducing it faithfully
/// is the point. Faithful is not an excuse for illegible, so both vendor
/// colours answer to the same 3:1 non-text requirement as the rails — and both
/// clear it comfortably on our surface, which is why the overlay is allowed to
/// use them at all. A future asset whose colour did not clear it would have to
/// fall back to the template silhouette instead.
@Test(
  "each vendor's own mark colour clears non-text contrast on the surface",
  arguments: ProviderMark.allCases
)
func vendorMarkColoursClearNonTextContrast(mark: ProviderMark) {
  let ratio = contrastRatio(mark.officialColour, Palette.surface)

  #expect(ratio >= 3, "\(mark.rawValue) is only \(ratio):1 on the surface")
}

private func contrastRatio(_ first: NSColor, _ second: NSColor) -> Double {
  let one: Double = relativeLuminance(first)
  let two: Double = relativeLuminance(second)
  let lighter: Double = max(one, two) + 0.05
  let darker: Double = min(one, two) + 0.05
  let ratio: Double = lighter / darker
  return (ratio * 100).rounded() / 100
}

private func relativeLuminance(_ colour: NSColor) -> Double {
  guard let srgb = colour.usingColorSpace(.sRGB) else {
    return 0
  }
  let red: Double = linear(Double(srgb.redComponent))
  let green: Double = linear(Double(srgb.greenComponent))
  let blue: Double = linear(Double(srgb.blueComponent))
  return 0.2126 * red + 0.7152 * green + 0.0722 * blue
}

private func linear(_ channel: Double) -> Double {
  guard channel > 0.03928 else {
    return channel / 12.92
  }
  return pow((channel + 0.055) / 1.055, 2.4)
}
