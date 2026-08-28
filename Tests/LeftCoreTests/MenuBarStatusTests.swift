import AppKit
import Foundation
import Testing

@testable import LeftCore

@Test("the status item reads out each provider with its own mark")
func statusItemCarriesEachProvider() throws {
  let now = try #require(
    ISO8601DateFormatter().date(from: "2026-07-26T14:10:00Z")
  )
  let presentation = UsagePresentation(
    report: try loadDemoReport(),
    now: now
  )

  let entries = MenuBarStatus.entries(for: presentation)

  #expect(entries.count == 3)
  #expect(entries[0].mark == .claude)
  #expect(entries[0].text == "~40%")
  #expect(entries[1].mark == .gpt)
  #expect(entries[1].text == "50%")
  #expect(entries[2].mark == .grok)
  #expect(entries[2].text == "80%")
}

/// VoiceOver cannot read a drawn template, so the button carries the reading
/// in words. A bare percentage with no provider named is exactly the ambiguity
/// the compact status is supposed to remove.
@Test("the status item states each percentage in words for VoiceOver")
func statusItemIsSpokenInWords() throws {
  let now = try #require(
    ISO8601DateFormatter().date(from: "2026-07-26T14:10:00Z")
  )
  let entries = MenuBarStatus.entries(
    for: UsagePresentation(report: try loadDemoReport(), now: now)
  )

  let label = MenuBarStatus.accessibilityLabel(for: entries)

  #expect(
    label == "Claude 40% left, last known reading, GPT 50% left, Grok 80% left"
  )
  #expect(!label.contains("~"))
}

/// After a failed refresh the numbers on screen belong to the previous
/// report. A status item that keeps printing them unmarked is lying about how
/// current they are.
@Test("a failed refresh restates live readings as last known ones")
func failedRefreshDegradesTheReadout() throws {
  let now = try #require(
    ISO8601DateFormatter().date(from: "2026-07-26T14:10:00Z")
  )
  let presentation = UsagePresentation(
    report: try loadDemoReport(),
    now: now
  )

  let entries = MenuBarStatus.entries(
    for: presentation,
    refreshFailed: true
  )

  #expect(entries[1].text == "~50%")
  #expect(entries[1].spoken == "GPT 50% left, last known reading")
}

@Test("the status image is a template that stays conservative in width")
func statusImageIsATemplate() throws {
  let now = try #require(
    ISO8601DateFormatter().date(from: "2026-07-26T14:10:00Z")
  )
  let entries = MenuBarStatus.entries(
    for: UsagePresentation(report: try loadDemoReport(), now: now)
  )

  let image = MenuBarStatus.image(for: entries)

  #expect(image.isTemplate)
  #expect(image.size.height == MenuBarStatus.height)
  // Three marks plus readings: dense, but it must not push the rest of the
  // menu bar off a laptop display.
  #expect(image.size.width > 90)
  #expect(image.size.width < 200)

  let raster = try Raster(
    image: image,
    pixelWidth: Int(image.size.width.rounded()) * 2,
    pixelHeight: Int(image.size.height.rounded()) * 2
  )
  // Shape in alpha only, or macOS cannot invert it for a light menu bar.
  #expect(raster.isFullyDesaturated)
  #expect(raster.inkCoverage > 0.04)
}

/// Before the first successful read there is nothing truthful to show, so the
/// status item falls back to identity rather than inventing a number.
@Test("with no reading yet the status item shows the mark alone")
func statusFallsBackToTheMark() {
  let entries = MenuBarStatus.entries(for: nil)
  let image = MenuBarStatus.image(for: entries)

  #expect(entries.isEmpty)
  #expect(image.isTemplate)
  #expect(image.size.width == LeftMark.templateWidth)
  #expect(
    MenuBarStatus.accessibilityLabel(for: entries)
      == "Left — no reading yet"
  )
}

@Test("an unreadable provider gets a marker, never a made-up percentage")
func unreadableProviderIsMarked() throws {
  let json = """
    {
      "generatedAt": "2026-07-26T14:10:00Z",
      "schemaVersion": 2,
      "providers": [{
        "provider": "claude",
        "label": "Claude",
        "source": "unavailable",
        "windows": [],
        "state": {
          "status": "auth_required",
          "stale": false,
          "sourcesTried": ["oauth"],
          "reason": "oauth_expired"
        }
      }]
    }
    """
  let entries = MenuBarStatus.entries(
    for: UsagePresentation(
      report: try QuotaReportDecoder.decode(Data(json.utf8))
    )
  )

  #expect(entries[0].text == "!")
  #expect(
    MenuBarStatus.accessibilityLabel(for: entries)
      == "Claude sign-in needed, GPT no data, Grok no data"
  )
}
