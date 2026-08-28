import AppKit
import Foundation
import LeftCore

/// Writes the `.iconset` directory the installer hands to `iconutil`. The mark
/// is drawn from `LeftMark`, so the app icon, the popover header glyph, and
/// the tests all come from one piece of geometry instead of a checked-in
/// binary asset nobody can regenerate.
@MainActor
enum IconRenderer {
  static func renderIconset(to directory: URL) throws {
    try FileManager.default.createDirectory(
      at: directory,
      withIntermediateDirectories: true
    )
    for entry in LeftMark.iconsetEntries {
      guard let png = LeftMark.appIconPNG(pixelSize: entry.pixels) else {
        throw IconError.renderFailed(entry.fileName)
      }
      try png.write(
        to: directory.appendingPathComponent(entry.fileName),
        options: .atomic
      )
    }
  }

  enum IconError: Error {
    case renderFailed(String)
  }
}
