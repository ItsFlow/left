import Foundation
import Testing

@testable import LeftCore

/// The shape of the demo fixture and of a normal day: Claude and Codex with
/// three allowance windows each, Grok with its two credits windows, and one
/// provider explaining why it is not fresh.
private let demoDay = [
  PopoverLayout.Section(windowCount: 3, showsNotice: true),
  PopoverLayout.Section(windowCount: 3, showsNotice: false),
  PopoverLayout.Section(windowCount: 2, showsNotice: false),
]

/// Every provider can also be unhealthy at once, and the whole refresh can
/// fail on top of that. This is the tallest surface the app can ever produce.
private let worstCase = [
  PopoverLayout.Section(windowCount: 3, showsNotice: true),
  PopoverLayout.Section(windowCount: 3, showsNotice: true),
  PopoverLayout.Section(windowCount: 2, showsNotice: true),
]

@Test("the overlay is a 340 pt column")
func overlayIsACompactColumn() {
  #expect(PopoverLayout.width == 340)
}

/// The captain's complaint: a fixed 478 pt surface left a void under the last
/// Codex row. The height is now the sum of what is actually drawn.
@Test("the surface hugs its content instead of a fixed height")
func surfaceHugsItsContent() {
  let height = PopoverLayout.surfaceHeight(sections: demoDay)

  #expect(height == 430)
  #expect(
    height
      == PopoverLayout.headerHeight + PopoverLayout.dividerHeight
      + PopoverLayout.contentHeight(sections: demoDay)
      + PopoverLayout.dividerHeight + PopoverLayout.footerHeight
  )
  // Losing a window has to shorten the surface, or the void is back.
  #expect(
    PopoverLayout.surfaceHeight(
      sections: [
        PopoverLayout.Section(windowCount: 2, showsNotice: false),
        PopoverLayout.Section(windowCount: 2, showsNotice: false),
      ]
    ) < height
  )
}

/// Nothing scrolls, so the tallest possible surface still has to be a sane
/// popover rather than a full-height panel.
@Test("even the worst case stays a popover and never needs scrolling")
func worstCaseStaysAPopover() {
  let tallest = PopoverLayout.surfaceHeight(
    sections: worstCase,
    showsGlobalBanner: true
  )

  #expect(tallest == 542)
  #expect(tallest <= PopoverLayout.maximumHeight)
  #expect(PopoverLayout.maximumHeight == 560)
}

/// Before the first reading the surface draws exactly one block: the
/// placeholder, or the banner that explains why there is no reading. Reserving
/// both put 96 pt of undrawn placeholder under the banner — the same void the
/// fixed 478 pt surface used to have, in the one state the demo fixture cannot
/// reach, so no rendered evidence could catch it.
@Test("a banner replaces the placeholder instead of stacking above it")
func bannerReplacesThePlaceholder() {
  let chrome =
    PopoverLayout.headerHeight + PopoverLayout.dividerHeight
    + PopoverLayout.dividerHeight + PopoverLayout.footerHeight

  let waiting = PopoverLayout.surfaceHeight(
    for: nil,
    showsGlobalBanner: false
  )
  let failed = PopoverLayout.surfaceHeight(
    for: nil,
    showsGlobalBanner: true
  )

  #expect(waiting == chrome + PopoverLayout.placeholderHeight)
  #expect(
    failed
      == chrome + PopoverLayout.globalBannerHeight
      + PopoverLayout.globalBannerGap
  )
  // The banner block is shorter than the placeholder it replaces, so a failed
  // refresh must never produce a *taller* surface than one still waiting.
  #expect(failed < waiting)
  // The exact regression: the two blocks were once summed.
  #expect(
    failed
      != chrome + PopoverLayout.placeholderHeight
      + PopoverLayout.globalBannerHeight + PopoverLayout.globalBannerGap
  )
}

/// Guards the fixed grid: label, value, and reset columns are reserved, and
/// whatever is left over is the rail. If the reserved columns ever grow past
/// the surface the rail collapses and rows start wrapping.
@Test("the fixed grid leaves a usable rail and never overflows the width")
func fixedGridLeavesRoomForTheRail() {
  let reserved =
    PopoverLayout.horizontalPadding * 2
    + PopoverLayout.labelColumnWidth
    + PopoverLayout.valueColumnWidth
    + PopoverLayout.resetColumnWidth
    + PopoverLayout.columnGap * 3

  #expect(reserved < PopoverLayout.width)
  #expect(PopoverLayout.railTrackWidth >= 60)
  // The label column has to hold the longest window label the providers
  // actually emit without eating the rail.
  #expect(PopoverLayout.labelColumnWidth >= 130)
}

/// The rails are continuous, not quantised into ten segments: neighbouring
/// percentages have to render at visibly different widths.
@Test("rails are continuous so 41% and 44% stay distinguishable")
func railsAreContinuous() {
  let fortyOne = PopoverLayout.railFillWidth(remainingPercent: 41)
  let fortyFour = PopoverLayout.railFillWidth(remainingPercent: 44)

  #expect(fortyOne != fortyFour)
  #expect(fortyFour > fortyOne)
  #expect(PopoverLayout.railFillWidth(remainingPercent: 0) == 0)
  #expect(
    PopoverLayout.railFillWidth(remainingPercent: 100)
      == PopoverLayout.railTrackWidth
  )
}

/// Colour is reserved for state. A comfortable window is monochrome so the
/// two windows that need attention are the only coloured things on screen.
@Test("rail tone is neutral until a window needs watching")
func toneIsReservedForStates() {
  #expect(PopoverLayout.tone(remainingPercent: 100) == .neutral)
  #expect(PopoverLayout.tone(remainingPercent: 41) == .neutral)
  #expect(PopoverLayout.tone(remainingPercent: 26) == .neutral)
  #expect(PopoverLayout.tone(remainingPercent: 25) == .watch)
  #expect(PopoverLayout.tone(remainingPercent: 11) == .watch)
  #expect(PopoverLayout.tone(remainingPercent: 10) == .critical)
  #expect(PopoverLayout.tone(remainingPercent: 0) == .critical)
}

/// The rhythm is a 2 pt grid. Half-pixel metrics are what make a dense list
/// look blurry on a non-Retina display.
@Test("every vertical metric sits on the 2 pt rhythm")
func verticalRhythmIsWhole() {
  let metrics: [CGFloat] = [
    PopoverLayout.headerHeight,
    PopoverLayout.footerHeight,
    PopoverLayout.sectionTopPadding,
    PopoverLayout.sectionBottomPadding,
    PopoverLayout.providerHeaderHeight,
    PopoverLayout.providerHeaderGap,
    PopoverLayout.windowRowHeight,
    PopoverLayout.noticeGap,
    PopoverLayout.noticeHeight,
    PopoverLayout.globalBannerHeight,
    PopoverLayout.globalBannerGap,
  ]

  for metric in metrics {
    #expect(metric.truncatingRemainder(dividingBy: 2) == 0)
  }
}
