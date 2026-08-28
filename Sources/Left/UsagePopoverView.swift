import AppKit
import LeftCore
import SwiftUI

struct UsagePopoverView: View {
  @ObservedObject var store: UsageStore
  let quit: () -> Void

  var body: some View {
    UsagePopoverContent(
      presentation: store.presentation,
      isRefreshing: store.isRefreshing,
      globalError: store.globalError,
      lastSuccessfulRefresh: store.lastSuccessfulRefresh,
      refresh: {
        Task { await store.refresh() }
      },
      quit: quit
    )
  }
}

/// The compact dark overlay: one fixed-grid line per allowance window, all six
/// visible without scrolling. Every metric comes from `PopoverLayout`, so the
/// fit is guaranteed by the layout tests rather than by a screenshot, and the
/// surface is exactly as tall as what it draws.
struct UsagePopoverContent: View {
  let presentation: UsagePresentation?
  let isRefreshing: Bool
  let globalError: UsageStore.GlobalError?
  let lastSuccessfulRefresh: Date?
  let refresh: () -> Void
  let quit: () -> Void
  var now: Date = Date()

  var body: some View {
    VStack(spacing: 0) {
      header
      hairline
      content
      hairline
      footer
    }
    .frame(width: PopoverLayout.width, height: surfaceHeight)
    .background(Color(nsColor: Palette.surface))
    .environment(\.colorScheme, .dark)
  }

  var surfaceHeight: CGFloat {
    PopoverLayout.surfaceHeight(
      for: presentation,
      showsGlobalBanner: globalError != nil
    )
  }

  private var hairline: some View {
    Rectangle()
      .fill(Color(nsColor: Palette.divider))
      .frame(height: PopoverLayout.dividerHeight)
  }

  // MARK: Header

  private var header: some View {
    HStack(spacing: 8) {
      Image(nsImage: LeftMark.template())
        .renderingMode(.template)
        .foregroundStyle(Color(nsColor: Palette.primary))
        .accessibilityHidden(true)

      Text(AppIdentity.name)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(Color(nsColor: Palette.primary))

      // The one freshness statement on the whole surface.
      Text(Freshness.statement(lastCheck: lastSuccessfulRefresh, now: now))
        .font(.system(size: 11))
        .foregroundStyle(Color(nsColor: Palette.muted))

      Spacer(minLength: 6)

      RefreshButton(isRefreshing: isRefreshing, action: refresh)
    }
    .padding(.horizontal, PopoverLayout.horizontalPadding)
    .frame(height: PopoverLayout.headerHeight)
  }

  // MARK: Body

  @ViewBuilder private var content: some View {
    VStack(spacing: 0) {
      if let globalError {
        GlobalBanner(error: globalError)
          .padding(.horizontal, PopoverLayout.horizontalPadding)
          .padding(.top, PopoverLayout.globalBannerGap)
      }
      // These two conditions are the ones `PopoverLayout.surfaceHeight(for:)`
      // branches on. They have to stay identical to it, or the surface
      // reserves height for a block that is never drawn.
      if let presentation, !presentation.providers.isEmpty {
        ForEach(Array(presentation.providers.enumerated()), id: \.element.id) {
          index, provider in
          if index > 0 {
            hairline
          }
          ProviderSection(provider: provider, now: now)
        }
      } else if globalError == nil {
        loadingPlaceholder
      }
    }
  }

  private var loadingPlaceholder: some View {
    HStack(spacing: 8) {
      ProgressView().controlSize(.small)
      Text("Reading allowance windows…")
        .font(.system(size: 12))
        .foregroundStyle(Color(nsColor: Palette.muted))
    }
    .frame(maxWidth: .infinity, minHeight: PopoverLayout.placeholderHeight)
  }

  // MARK: Footer

  private var footer: some View {
    HStack(spacing: 6) {
      Text("quota-axi")
        .font(.system(size: 10.5))
        .foregroundStyle(Color(nsColor: Palette.muted))
      Spacer()
      Button("Quit", action: quit)
        .buttonStyle(.plain)
        .font(.system(size: 10.5))
        .foregroundStyle(Color(nsColor: Palette.muted))
    }
    .padding(.horizontal, PopoverLayout.horizontalPadding)
    .frame(height: PopoverLayout.footerHeight)
  }
}

// MARK: - Refresh

/// Labelled, bordered, and never a bare glyph: the study found the refresh
/// affordance has to be obvious enough to reach for while the data is stale.
private struct RefreshButton: View {
  let isRefreshing: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 5) {
        if isRefreshing {
          ProgressView()
            .controlSize(.small)
            .scaleEffect(0.6)
            .frame(width: 10, height: 10)
        } else {
          Image(systemName: "arrow.clockwise")
            .font(.system(size: 9, weight: .semibold))
        }
        Text(isRefreshing ? "Refreshing" : "Refresh")
          .font(.system(size: 11.5, weight: .semibold))
      }
      .foregroundStyle(Color(nsColor: Palette.secondary))
      .padding(.horizontal, 8)
      .padding(.vertical, 3)
      .overlay(
        RoundedRectangle(cornerRadius: 4)
          .stroke(Color(nsColor: Palette.controlBorder), lineWidth: 1)
      )
    }
    .buttonStyle(.plain)
    .disabled(isRefreshing)
    .accessibilityLabel("Refresh allowance now")
    .help("Refresh allowance now")
  }
}

// MARK: - Provider

private struct ProviderSection: View {
  let provider: ProviderPresentation
  let now: Date

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: PopoverLayout.providerMarkGap) {
        // The vendors' own artwork in the vendors' own colour. The menu bar has
        // to be a monochrome template — macOS owns a status item's appearance —
        // but nothing forces that here, and the more faithful rendering is the
        // one that makes the row recognisable at a glance. `PaletteTests` holds
        // both colours to the 3:1 non-text requirement on this surface.
        Image(
          nsImage: provider.mark.officialColourImage(
            height: PopoverLayout.providerMarkHeight
          )
        )
        .accessibilityHidden(true)

        Text(provider.displayName)
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(Color(nsColor: Palette.primary))
        if let plan = provider.plan {
          PlanChip(plan: plan)
        }
        Spacer(minLength: 6)
        StateBadge(provider: provider, now: now)
      }
      .frame(height: PopoverLayout.providerHeaderHeight)

      Spacer().frame(height: PopoverLayout.providerHeaderGap)

      if provider.windows.isEmpty {
        Text("No allowance windows reported")
          .font(.system(size: 11.5))
          .foregroundStyle(Color(nsColor: Palette.muted))
          .frame(height: PopoverLayout.windowRowHeight)
      } else {
        ForEach(provider.windows, id: \.id) { window in
          WindowRow(window: window)
        }
      }

      if provider.health != .fresh {
        Spacer().frame(height: PopoverLayout.noticeGap)
        NoticeRow(provider: provider)
      }
    }
    .padding(.horizontal, PopoverLayout.horizontalPadding)
    .padding(.top, PopoverLayout.sectionTopPadding)
    .padding(.bottom, PopoverLayout.sectionBottomPadding)
  }
}

private struct PlanChip: View {
  let plan: String

  var body: some View {
    Text(plan.uppercased())
      .font(.system(size: 9, weight: .semibold))
      .tracking(0.5)
      .foregroundStyle(Color(nsColor: Palette.muted))
      .padding(.horizontal, 4)
      .padding(.vertical, 1)
      .overlay(
        RoundedRectangle(cornerRadius: 3)
          .stroke(Color(nsColor: Palette.border), lineWidth: 1)
      )
      .accessibilityLabel("\(plan) plan")
  }
}

private struct StateBadge: View {
  let provider: ProviderPresentation
  let now: Date

  var body: some View {
    HStack(spacing: 4) {
      Circle()
        .fill(Color(nsColor: colour))
        .frame(width: 5, height: 5)
      Text(provider.badgeText(now: now))
        .font(.system(size: 9.5, weight: .semibold))
        .tracking(0.6)
        .monospacedDigit()
    }
    .foregroundStyle(Color(nsColor: colour))
    .accessibilityElement(children: .combine)
    .accessibilityLabel(provider.stateTitle)
  }

  private var colour: NSColor {
    switch provider.health {
    case .fresh:
      Palette.accent
    case .stale, .rateLimited:
      Palette.watch
    case .authRequired, .unavailable, .error:
      Palette.critical
    }
  }
}

// MARK: - Rows

/// One allowance window, one line, four fixed columns: what it is, how much is
/// left, the exact percentage, and when it comes back.
private struct WindowRow: View {
  let window: WindowPresentation

  var body: some View {
    HStack(spacing: PopoverLayout.columnGap) {
      Text(window.displayLabel)
        .font(.system(size: 11))
        .foregroundStyle(Color(nsColor: Palette.secondary))
        .lineLimit(1)
        .truncationMode(.tail)
        .help(window.label)
        .frame(width: PopoverLayout.labelColumnWidth, alignment: .leading)

      Rail(remainingPercent: window.remainingPercent)
        .frame(
          width: PopoverLayout.railTrackWidth,
          height: PopoverLayout.railHeight
        )
        .accessibilityHidden(true)

      Text(window.remainingPercent.map { "\($0)%" } ?? "—")
        .font(.system(size: 12, weight: .semibold))
        .monospacedDigit()
        .foregroundStyle(Color(nsColor: valueColour))
        .frame(width: PopoverLayout.valueColumnWidth, alignment: .trailing)

      Text(window.compactResetText)
        .font(.system(size: 10.5))
        .monospacedDigit()
        .foregroundStyle(Color(nsColor: Palette.muted))
        .frame(width: PopoverLayout.resetColumnWidth, alignment: .trailing)
    }
    .frame(height: PopoverLayout.windowRowHeight)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(spokenRow)
  }

  private var spokenRow: String {
    let remaining = window.remainingPercent.map { "\($0)% left" } ?? "no data"
    return "\(window.label), \(remaining), resets \(window.resetText)"
  }

  private var valueColour: NSColor {
    guard let remaining = window.remainingPercent else {
      return Palette.muted
    }
    switch PopoverLayout.tone(remainingPercent: remaining) {
    case .neutral:
      return Palette.primary
    case .watch:
      return Palette.watch
    case .critical:
      return Palette.critical
    }
  }
}

/// A continuous monochrome rail. It only takes colour once a window crosses
/// the watch threshold, so an alarming row is the only alarming thing here.
private struct Rail: View {
  let remainingPercent: Int?

  var body: some View {
    ZStack(alignment: .leading) {
      Capsule()
        .fill(Color(nsColor: Palette.railTrack))
      if let remainingPercent {
        Capsule()
          .fill(
            Color(
              nsColor: Palette.tint(
                for: PopoverLayout.tone(remainingPercent: remainingPercent)
              )
            )
          )
          .frame(
            width: PopoverLayout.railFillWidth(
              remainingPercent: remainingPercent
            )
          )
      }
    }
  }
}

/// Why this provider is not live, in plain words, plus the one allowlisted
/// repair command when there is one. The provider's own engineering wording
/// stays in the tooltip.
private struct NoticeRow: View {
  let provider: ProviderPresentation

  var body: some View {
    HStack(spacing: 8) {
      Text(provider.stateMessage)
        .font(.system(size: 10.5))
        .foregroundStyle(Color(nsColor: foreground))
        .lineLimit(1)
        .truncationMode(.tail)
        .help(tooltip)
      Spacer(minLength: 4)
      if let command = provider.safeRemedyCommand {
        Button("Copy fix") {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(command, forType: .string)
        }
        .buttonStyle(.plain)
        .font(.system(size: 10.5, weight: .semibold))
        .foregroundStyle(Color(nsColor: foreground))
        .help(command)
        .accessibilityLabel("Copy the repair command")
      }
    }
    .padding(.horizontal, 8)
    .frame(height: PopoverLayout.noticeHeight)
    .background(
      RoundedRectangle(cornerRadius: 4)
        .fill(Color(nsColor: background))
    )
    .overlay(
      RoundedRectangle(cornerRadius: 4)
        .stroke(Color(nsColor: foreground).opacity(0.35), lineWidth: 1)
    )
  }

  private var tooltip: String {
    guard let detail = provider.technicalDetail else {
      return provider.stateMessage
    }
    return "\(provider.stateMessage)\nProvider reported: \(detail)"
  }

  private var isCritical: Bool {
    switch provider.health {
    case .authRequired, .unavailable, .error:
      true
    default:
      false
    }
  }

  private var foreground: NSColor {
    isCritical ? Palette.critical : Palette.watch
  }

  private var background: NSColor {
    isCritical ? Palette.criticalBackground : Palette.watchBackground
  }
}

private struct GlobalBanner: View {
  let error: UsageStore.GlobalError

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: "exclamationmark.triangle.fill")
        .font(.system(size: 11))
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 1) {
        Text(error.title)
          .font(.system(size: 11.5, weight: .semibold))
        Text(error.message)
          .font(.system(size: 10.5))
          .foregroundStyle(Color(nsColor: Palette.secondary))
      }
      Spacer(minLength: 0)
    }
    .foregroundStyle(Color(nsColor: Palette.critical))
    .padding(.horizontal, 10)
    .frame(height: PopoverLayout.globalBannerHeight)
    .background(
      RoundedRectangle(cornerRadius: 4)
        .fill(Color(nsColor: Palette.criticalBackground))
    )
    .overlay(
      RoundedRectangle(cornerRadius: 4)
        .stroke(Color(nsColor: Palette.critical).opacity(0.35), lineWidth: 1)
    )
  }
}
