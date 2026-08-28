import AppKit
import Foundation
import Testing

@testable import LeftCore

@Test("the iconset covers every size macOS asks a Mac app for")
func iconsetCoversRequiredSizes() {
  let entries = LeftMark.iconsetEntries
  let pixelSizes = Set(entries.map { $0.points * $0.scale })

  #expect(pixelSizes == [16, 32, 64, 128, 256, 512, 1024])
  #expect(entries.count == 10)
  #expect(
    entries.contains {
      $0.fileName == "icon_16x16.png" && $0.points == 16 && $0.scale == 1
    }
  )
  #expect(
    entries.contains {
      $0.fileName == "icon_512x512@2x.png" && $0.points == 512
        && $0.scale == 2
    }
  )
}

/// The captain rejected the vessel because it read as a half-full glass. The
/// replacement is an open ring: ink on the arc, nothing in the middle, and a
/// gap wide enough that it can never be mistaken for a closed circle.
@Test(
  "the mark reads as an open ring at every legibility size",
  arguments: [16, 32, 128]
)
func markReadsAsAnOpenRing(size: Int) throws {
  let raster = try Raster(
    image: LeftMark.appIcon(pixelSize: CGFloat(size)),
    pixelSize: size
  )

  // The icon is a filled squircle, so its middle is opaque and its extreme
  // corner is not. Without this the mark could be an invisible no-op.
  #expect(raster.alpha(atX: size / 2, y: size / 2) > 0.9)
  #expect(raster.alpha(atX: 0, y: 0) < 0.5)

  let arc = raster.meanLuminance(inRelativeRect: LeftMark.arcProbeRect)
  let hole = raster.meanLuminance(inRelativeRect: LeftMark.holeProbeRect)
  let gap = raster.meanLuminance(inRelativeRect: LeftMark.gapProbeRect)

  // The stroke has to survive the downsample at 16 px as well as at 128.
  #expect(arc - hole > 0.15)
  // And the ring has to stay open, or it is a circle and says nothing about
  // what is left.
  #expect(arc - gap > 0.15)
}

@Test("the menu-bar template is a true single-channel template")
func leftTemplateIsMonochrome() throws {
  let image = LeftMark.template()

  #expect(image.isTemplate)
  #expect(image.size.height == LeftMark.templateHeight)

  let raster = try Raster(
    image: image,
    pixelWidth: Int(image.size.width.rounded()),
    pixelHeight: Int(image.size.height.rounded())
  )

  // A template image must carry shape in alpha only. Any colour at all and
  // macOS cannot recolour it for dark mode, menu-bar highlight, or tinting.
  #expect(raster.isFullyDesaturated)
  #expect(raster.inkCoverage > 0.15)
  #expect(raster.inkCoverage < 0.75)
  // The hole survives at template size too.
  #expect(raster.meanAlpha(inRelativeRect: LeftMark.holeProbeRect) < 0.2)
}

@Test("the mark is identity, so its sweep is a constant and not the data")
func markSweepIsAConstant() {
  // A sweep that tracked the real allowance would have to invent a value
  // whenever the providers are unreadable, and an icon that lies is worse
  // than an icon that is static.
  #expect(LeftMark.remainingSweep > 0.55)
  #expect(LeftMark.remainingSweep < 0.85)
  // Probes are top-left relative: the arc probe sits below the hole, and the
  // gap probe sits off the vertical axis where the ring is open.
  #expect(LeftMark.arcProbeRect.midY > LeftMark.holeProbeRect.midY)
  #expect(LeftMark.gapProbeRect.midX < LeftMark.holeProbeRect.midX)
}
