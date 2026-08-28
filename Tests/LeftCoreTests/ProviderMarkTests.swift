import AppKit
import Foundation
import Testing

@testable import LeftCore

@Test("each supported provider maps to its own mark")
func providerMarksAreAssigned() {
  #expect(ProviderMark.forProvider("claude") == .claude)
  #expect(ProviderMark.forProvider("codex") == .gpt)
  #expect(ProviderMark.forProvider("grok") == .grok)
  // Unknown ids must not silently become GPT.
  #expect(ProviderMark.forProvider("cursor") == nil)
  #expect(ProviderMark.forProvider("kimi") == nil)
  #expect(ProviderMark.forProvider("unknown") == nil)
}

/// The mark identifies the provider; the row's words say which allowance it
/// is. `codex` reporting under OpenAI's mark must never read as a provider of
/// its own, so the overlay names it in full.
@Test("the ChatGPT mark is labelled so Codex allowance is not mistaken for it")
func codexIsLabelledUnderTheChatGPTMark() throws {
  let presentation = UsagePresentation(
    report: try loadDemoReport(),
    now: Date()
  )
  let codex = try #require(presentation.providers.first { $0.id == "codex" })

  #expect(codex.mark == .gpt)
  #expect(codex.displayName == "ChatGPT / Codex")
  #expect(codex.shortName == "GPT")
}

@Test(
  "every provider mark is a true single-channel template",
  arguments: ProviderMark.allCases
)
func providerMarksAreTemplates(mark: ProviderMark) throws {
  let image = mark.template(height: 11)

  #expect(image.isTemplate)
  #expect(image.size.height == 11)

  let raster = try Raster(image: image, pixelWidth: 22, pixelHeight: 22)

  #expect(raster.isFullyDesaturated)
  // Enough ink to read at menu-bar scale, not so much it becomes a blob.
  #expect(raster.inkCoverage > 0.15)
  #expect(raster.inkCoverage < 0.70)
}

/// Colour does no work in a menu bar, so the two marks have to be told apart by
/// silhouette alone. They still can be — a radiating burst against an
/// interlaced knot — but that is now a property of the vendors' artwork rather
/// than something we chose, so it is worth measuring rather than assuming.
@Test("the three provider marks have distinct monochrome silhouettes")
func providerMarksAreDistinguishable() throws {
  let claude = try Raster(
    image: ProviderMark.claude.template(height: 11),
    pixelWidth: 22,
    pixelHeight: 22
  )
  let gpt = try Raster(
    image: ProviderMark.gpt.template(height: 11),
    pixelWidth: 22,
    pixelHeight: 22
  )
  let grok = try Raster(
    image: ProviderMark.grok.template(height: 11),
    pixelWidth: 22,
    pixelHeight: 22
  )

  #expect(claude.silhouetteDifference(from: gpt) > 0.20)
  #expect(claude.silhouetteDifference(from: grok) > 0.20)
  #expect(gpt.silhouetteDifference(from: grok) > 0.20)
}

/// Neither vendor's artwork is redesigned to fit our grid: each keeps the
/// aspect ratio of its own published geometry. Both happen to be square within
/// a hair, which is what lets the compact status stay compact.
@Test(
  "each mark keeps the proportions of the vendor's own artwork",
  arguments: ProviderMark.allCases
)
func marksKeepVendorProportions(mark: ProviderMark) throws {
  let geometry = ProviderMarkGeometry.forMark(mark)
  let box = try SVGPath.path(from: geometry.pathData).boundingBoxOfPath

  #expect(abs(mark.aspectRatio - box.width / box.height) < 0.01)

  let image = mark.template(height: 12)
  #expect(image.size.width == mark.width(forHeight: 12))
}

/// SVG counts y downwards and AppKit counts it up. Getting that wrong hangs
/// both marks upside down, and neither is symmetric enough for that to pass
/// unnoticed on the captain's menu bar.
///
/// The check is read off the vendor's own coordinates rather than off a
/// screenshot: in Claude's artwork the topmost ink is the ray reaching y=6.2 at
/// x≈72 of a 248 canvas — left of centre — while the bottommost is the ray at
/// y=241.8, x≈121 — near centre. So the top of a correctly hung render leans
/// left of its bottom. Flip it and the two swap.
@Test(
  "each mark is hung the way up its vendor draws it",
  arguments: ProviderMark.allCases
)
func marksAreNotVerticallyFlipped(mark: ProviderMark) throws {
  let raster = try Raster(image: mark.template(height: 128), pixelSize: 128)

  let top = try #require(raster.inkCentroidX(ofFirstInkedRowFrom: .top))
  let bottom = try #require(raster.inkCentroidX(ofFirstInkedRowFrom: .bottom))

  switch mark {
  case .claude, .gpt:
    #expect(top < bottom - 0.05)
  case .grok:
    // The published mark's topmost ink sits on the right blade. A flipped
    // render would put that point at the bottom.
    #expect(top > bottom + 0.05)
  }
}

/// The menu bar is where these have to survive. At the real 11 pt glyph height
/// each mark must still put ink in every quadrant — a mark that collapses to a
/// smudge at menu-bar scale is not recognisable, whoever drew it.
@Test(
  "each mark still reads at the menu bar's own glyph height",
  arguments: ProviderMark.allCases
)
func marksSurviveMenuBarScale(mark: ProviderMark) throws {
  let side = Int(MenuBarStatus.glyphHeight.rounded()) * 2
  let raster = try Raster(
    image: mark.template(height: MenuBarStatus.glyphHeight),
    pixelWidth: Int(mark.width(forHeight: MenuBarStatus.glyphHeight)) * 2,
    pixelHeight: side
  )

  for x in [0.0, 0.5] {
    for y in [0.0, 0.5] {
      let quadrant = CGRect(x: x, y: y, width: 0.5, height: 0.5)
      #expect(raster.meanAlpha(inRelativeRect: quadrant) > 0.10)
    }
  }
}

/// In the overlay the marks are drawn in their vendors' own colours, which is
/// the more faithful rendering and the one the assets themselves declare.
/// `PaletteTests` holds them to WCAG's 3:1 for non-text content.
@Test(
  "each mark can be drawn in the vendor's own colour for the dark overlay",
  arguments: ProviderMark.allCases
)
func marksCarryTheirOfficialColour(mark: ProviderMark) throws {
  let image = mark.officialColourImage(height: 12)

  #expect(!image.isTemplate)

  let raster = try Raster(
    image: image,
    pixelWidth: Int(mark.width(forHeight: 12)) * 2,
    pixelHeight: 24
  )
  #expect(raster.inkCoverage > 0.15)

  switch mark {
  case .claude:
    // Anthropic's clay, from the asset's own fill attribute.
    #expect(ProviderMarkGeometry.claude.officialFillDark == "#D97757")
    #expect(!raster.isFullyDesaturated)
  case .gpt:
    // chatgpt.com's favicon declares #fff under prefers-color-scheme: dark,
    // and the overlay is always dark.
    #expect(ProviderMarkGeometry.gpt.officialFillDark == "#FFFFFF")
  case .grok:
    // grok.com's favicon fills the two blades #FCFCFC on a dark plate.
    #expect(ProviderMarkGeometry.grok.officialFillDark == "#FCFCFC")
  }
}
