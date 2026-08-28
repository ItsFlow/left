import AppKit
import LeftCore
import SwiftUI

@MainActor
enum PreviewRenderer {
  static func render(fixture: URL, output: URL) throws {
    let report = try QuotaReportDecoder.decode(
      Data(contentsOf: fixture)
    )
    let presentation = UsagePresentation(
      report: report,
      now: report.generatedAt
    )
    // The fixture's own `generatedAt` stands in for both the wall clock and
    // the last successful check, so the rendered evidence is deterministic and
    // still tells the truth about the report it came from.
    let content = UsagePopoverContent(
      presentation: presentation,
      isRefreshing: false,
      globalError: nil,
      lastSuccessfulRefresh: report.generatedAt,
      refresh: {},
      quit: {},
      now: report.generatedAt
    )
    let view = NSHostingView(rootView: content)
    view.appearance = NSAppearance(named: .darkAqua)
    // The evidence is rendered at exactly the size the popover is given, so a
    // regression in the hug-the-content arithmetic shows up in the PNG.
    view.frame = NSRect(
      x: 0,
      y: 0,
      width: PopoverLayout.width,
      height: content.surfaceHeight
    )
    view.layoutSubtreeIfNeeded()
    // An explicit 1x bitmap: `bitmapImageRepForCachingDisplay` follows the
    // display scale, so a Retina Mac would commit 680×860 and fail the
    // portable 340-pt assertion in verify.sh.
    let width = Int(PopoverLayout.width.rounded())
    let height = Int(content.surfaceHeight.rounded())
    guard
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
      )
    else {
      throw PreviewError.renderFailed
    }
    bitmap.size = NSSize(width: CGFloat(width), height: CGFloat(height))
    view.cacheDisplay(in: view.bounds, to: bitmap)
    guard
      let png = bitmap.representation(
        using: .png,
        properties: [:]
      )
    else {
      throw PreviewError.renderFailed
    }
    try png.write(to: output, options: .atomic)
  }

  /// Renders the status item exactly as the menu bar draws it, at 2x, on a
  /// transparent field. The image is a template, so this is the ink macOS
  /// recolours — which is what makes clipping or an overwide readout visible
  /// in committed evidence rather than only on the Mac it is installed on.
  static func renderStatus(fixture: URL, output: URL) throws {
    let report = try QuotaReportDecoder.decode(
      Data(contentsOf: fixture)
    )
    let entries = MenuBarStatus.entries(
      for: UsagePresentation(report: report, now: report.generatedAt)
    )
    let image = MenuBarStatus.image(for: entries)
    let scale = 2
    let width = Int(image.size.width.rounded()) * scale
    let height = Int(image.size.height.rounded()) * scale
    guard
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
      )
    else {
      throw PreviewError.renderFailed
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(
      in: NSRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height))
    )
    NSGraphicsContext.restoreGraphicsState()
    guard let png = rep.representation(using: .png, properties: [:]) else {
      throw PreviewError.renderFailed
    }
    try png.write(to: output, options: .atomic)
  }

  enum PreviewError: Error {
    case renderFailed
  }
}
