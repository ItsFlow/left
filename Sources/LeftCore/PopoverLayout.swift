import CoreGraphics

/// The fixed grid behind the compact overlay. Every metric the view uses is
/// declared here so the "every window, no scrolling" promise is arithmetic
/// a test can check, not something only a screenshot can catch.
///
/// The height is no longer one of those constants. A fixed 478 pt surface left
/// a void under the last Codex row; the surface is now the sum of what is
/// actually drawn, and `AppDelegate` resizes the popover when the presentation
/// changes.
public enum PopoverLayout {
  // MARK: Surface

  public static let width: CGFloat = 340
  public static let cornerRadius: CGFloat = 10

  /// A ceiling, not a size: nothing scrolls, so if a future provider reports
  /// enough windows to pass this the grid needs revisiting rather than a
  /// scroll view.
  public static let maximumHeight: CGFloat = 560

  public static let headerHeight: CGFloat = 34
  public static let footerHeight: CGFloat = 24
  public static let dividerHeight: CGFloat = 1

  // MARK: Vertical rhythm
  //
  // A 2 pt grid. Half-pixel metrics are what make a dense list look blurry on
  // a display without the pixels to hide them.

  public static let sectionTopPadding: CGFloat = 10
  public static let sectionBottomPadding: CGFloat = 10
  public static let providerHeaderHeight: CGFloat = 22
  public static let providerHeaderGap: CGFloat = 6
  public static let windowRowHeight: CGFloat = 24
  public static let noticeGap: CGFloat = 6
  public static let noticeHeight: CGFloat = 26
  public static let globalBannerHeight: CGFloat = 40
  public static let globalBannerGap: CGFloat = 8

  // MARK: Fixed columns

  public static let horizontalPadding: CGFloat = 14
  public static let columnGap: CGFloat = 7
  /// Wide enough for the long model labels the providers actually emit
  /// (`GPT-5.2-Codex week`), which is what keeps every row on one line. Longer
  /// model names still truncate; the row's tooltip carries the full label.
  public static let labelColumnWidth: CGFloat = 130
  public static let valueColumnWidth: CGFloat = 36
  public static let resetColumnWidth: CGFloat = 42
  public static let railHeight: CGFloat = 3

  /// The provider glyph that leads each section header.
  public static let providerMarkHeight: CGFloat = 12
  public static let providerMarkGap: CGFloat = 6

  public static var railTrackWidth: CGFloat {
    width - horizontalPadding * 2 - labelColumnWidth - valueColumnWidth
      - resetColumnWidth - columnGap * 3
  }

  /// Continuous, never quantised: the study explicitly rejected ten-segment
  /// rails because they cannot tell 41% from 44%.
  public static func railFillWidth(
    remainingPercent: Int,
    trackWidth: CGFloat = railTrackWidth
  ) -> CGFloat {
    let clamped = min(100, max(0, remainingPercent))
    return trackWidth * CGFloat(clamped) / 100
  }

  // MARK: Tone

  /// Colour is reserved for the two states worth interrupting for. Everything
  /// comfortable stays monochrome so an alarming row is the only alarming
  /// thing on the surface.
  public enum Tone: Equatable, Sendable {
    case neutral
    case watch
    case critical
  }

  public static let watchThreshold = 25
  public static let criticalThreshold = 10

  public static func tone(remainingPercent: Int) -> Tone {
    if remainingPercent <= criticalThreshold {
      return .critical
    }
    if remainingPercent <= watchThreshold {
      return .watch
    }
    return .neutral
  }

  // MARK: Fit

  public struct Section: Sendable {
    public let windowCount: Int
    public let showsNotice: Bool

    public init(windowCount: Int, showsNotice: Bool) {
      self.windowCount = windowCount
      self.showsNotice = showsNotice
    }

    public var height: CGFloat {
      var total =
        sectionTopPadding + providerHeaderHeight + providerHeaderGap
        + windowRowHeight * CGFloat(max(windowCount, 1))
      if showsNotice {
        total += noticeGap + noticeHeight
      }
      return total + sectionBottomPadding
    }
  }

  public static func contentHeight(
    sections: [Section],
    showsGlobalBanner: Bool = false
  ) -> CGFloat {
    var total = sections.reduce(0) { $0 + $1.height }
    total += dividerHeight * CGFloat(max(sections.count - 1, 0))
    if showsGlobalBanner {
      total += globalBannerHeight + globalBannerGap
    }
    return total
  }

  /// What the popover is actually sized to: header, content, footer, and the
  /// two hairlines between them. Nothing else — no reserve, no void.
  public static func surfaceHeight(
    sections: [Section],
    showsGlobalBanner: Bool = false
  ) -> CGFloat {
    min(
      maximumHeight,
      headerHeight + dividerHeight
        + contentHeight(
          sections: sections,
          showsGlobalBanner: showsGlobalBanner
        )
        + dividerHeight + footerHeight
    )
  }

  /// The surface for a rendered presentation, so the view, the popover, and
  /// the preview renderer cannot disagree about how tall it is.
  public static func surfaceHeight(
    for presentation: UsagePresentation?,
    showsGlobalBanner: Bool
  ) -> CGFloat {
    guard let presentation, !presentation.providers.isEmpty else {
      // Before the first reading the surface shows one block, never two. A
      // banner already says why there is nothing to read, so it replaces the
      // "reading allowance windows…" placeholder rather than stacking above
      // it — reserving both is 96 pt of void the view never draws.
      let body =
        showsGlobalBanner
        ? globalBannerHeight + globalBannerGap
        : placeholderHeight
      return headerHeight + dividerHeight + body + dividerHeight + footerHeight
    }
    return surfaceHeight(
      sections: presentation.providers.map {
        Section(
          windowCount: $0.windows.count,
          showsNotice: $0.health != .fresh
        )
      },
      showsGlobalBanner: showsGlobalBanner
    )
  }

  /// The "reading allowance windows…" state, which is a fixed block rather
  /// than a set of sections.
  public static let placeholderHeight: CGFloat = 96
}
