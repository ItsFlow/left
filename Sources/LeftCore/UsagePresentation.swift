import Foundation

public enum ProviderHealth: Equatable, Sendable {
  case fresh
  case stale
  case authRequired
  case rateLimited
  case unavailable
  case error
}

public struct WindowPresentation: Sendable {
  public let id: String
  public let label: String
  public let kind: String
  public let remainingPercent: Int?
  public let resetsAt: Date?
  public let resetText: String
  /// The one-line grid reserves a narrow reset column, so the countdown is
  /// carried as `4h20m` / `3d18h` rather than the prose form.
  public let compactResetText: String

  /// What the fixed label column shows. Provider casing is left alone —
  /// `.capitalized` would turn `GPT-5.2-Codex week` into `Gpt-5.2-Codex Week`
  /// — and a trailing `week` is abbreviated so model windows fit on one line.
  public var displayLabel: String {
    var words = label.split(separator: " ", omittingEmptySubsequences: true)
      .map(String.init)
    guard var first = words.first else {
      return label
    }
    if first.first?.isLowercase == true {
      first = first.prefix(1).uppercased() + first.dropFirst()
      words[0] = first
    }
    if words.count > 1, words[words.count - 1].lowercased() == "week" {
      words[words.count - 1] = "wk"
    }
    return words.joined(separator: " ")
  }
}

public struct ProviderPresentation: Sendable {
  public let id: String
  public let displayName: String
  /// What the status item and VoiceOver call this provider. Short enough for a
  /// menu bar, and the same word in both places.
  public let shortName: String
  public let plan: String?
  public let source: String
  public let health: ProviderHealth
  public let stateTitle: String
  public let stateMessage: String
  /// The provider's own wording, kept for the row's tooltip. It never reaches
  /// the visible line — see `PlainLanguage`.
  public let technicalDetail: String?
  public let safeRemedyCommand: String?
  public let refreshedAt: Date?
  /// The tightest window's reading, as the status item prints it: `50%`,
  /// `~40%` when the reading is the last known one, or a marker when there is
  /// no number to print.
  public let compactValue: String
  /// The same reading in words, for VoiceOver.
  public let spokenValue: String
  /// The tightest window's remaining percentage, or `nil` when there is no
  /// readable window. Kept so the status item can restate the reading as a
  /// last known one after a refresh fails.
  public let remainingPercent: Int?
  /// True when the provider was absent from the report altogether, which is
  /// not the same as answering with nothing.
  public let isMissing: Bool
  public let mark: ProviderMark
  public let windows: [WindowPresentation]

  public func badgeText(now: Date = Date()) -> String {
    PlainLanguage.badge(health: health, refreshedAt: refreshedAt, now: now)
  }
}

public struct UsagePresentation: Sendable {
  public let providers: [ProviderPresentation]

  public init(report: QuotaReport, now: Date = Date()) {
    let providersByID = Dictionary(
      report.providers.map { ($0.provider, $0) },
      uniquingKeysWith: { first, _ in first }
    )
    providers = ["claude", "codex", "grok"].map { id in
      if let provider = providersByID[id] {
        Self.providerPresentation(provider, now: now)
      } else {
        Self.missingProviderPresentation(id: id)
      }
    }
  }

  private static func shortName(for id: String) -> String {
    switch id {
    case "claude":
      return "Claude"
    case "codex":
      return "GPT"
    case "grok":
      return "Grok"
    default:
      return id
    }
  }

  private static func displayName(for id: String) -> String {
    switch id {
    case "claude":
      return "Claude Code"
    case "codex":
      return "ChatGPT / Codex"
    case "grok":
      return "Grok"
    default:
      return id
    }
  }

  private static func providerPresentation(
    _ provider: QuotaProvider,
    now: Date
  ) -> ProviderPresentation {
    let health = health(for: provider.state)
    let safeRemedy =
      provider.state.remedyCommand
        == "quota-axi --allow-keychain-prompt"
      ? provider.state.remedyCommand
      : nil
    // `error` is the provider's free-form explanation; `reason` is its coded
    // one. Either can be the thing that stopped the refresh.
    let rawReason = provider.state.error ?? provider.state.reason
    let windows = provider.windows.map {
      WindowPresentation(
        id: $0.id,
        label: $0.label,
        kind: $0.kind,
        remainingPercent: $0.percentRemaining.map {
          min(100, max(0, Int($0.rounded())))
        },
        resetsAt: $0.resetsAt,
        resetText: resetText(for: $0.resetsAt, now: now),
        compactResetText: compactResetText(for: $0.resetsAt, now: now)
      )
    }
    let tightest = windows.compactMap(\.remainingPercent).min()
    return ProviderPresentation(
      id: provider.provider,
      displayName: displayName(for: provider.provider),
      shortName: shortName(for: provider.provider),
      plan: provider.plan,
      source: provider.source,
      health: health,
      stateTitle: PlainLanguage.title(for: health),
      stateMessage: PlainLanguage.message(
        health: health,
        refreshedAt: provider.state.refreshedAt,
        reason: rawReason,
        now: now
      ),
      technicalDetail: health == .fresh ? nil : rawReason,
      safeRemedyCommand: safeRemedy,
      refreshedAt: provider.state.refreshedAt,
      compactValue: PlainLanguage.compactValue(
        health: health,
        remainingPercent: tightest
      ),
      spokenValue: PlainLanguage.spokenValue(
        health: health,
        remainingPercent: tightest
      ),
      remainingPercent: tightest,
      isMissing: false,
      mark: Self.mark(for: provider.provider),
      windows: windows
    )
  }

  /// A provider absent from the report is not the same as one that answered
  /// and had nothing to say, so it gets the neutral dash rather than a cross.
  private static func missingProviderPresentation(
    id: String
  ) -> ProviderPresentation {
    ProviderPresentation(
      id: id,
      displayName: displayName(for: id),
      shortName: shortName(for: id),
      plan: nil,
      source: "unavailable",
      health: .unavailable,
      stateTitle: PlainLanguage.title(for: .unavailable),
      stateMessage: PlainLanguage.message(
        health: .unavailable,
        refreshedAt: nil,
        reason: nil
      ),
      technicalDetail: nil,
      safeRemedyCommand: nil,
      refreshedAt: nil,
      compactValue: PlainLanguage.compactValue(
        health: .unavailable,
        remainingPercent: nil,
        isMissing: true
      ),
      spokenValue: PlainLanguage.spokenValue(
        health: .unavailable,
        remainingPercent: nil
      ),
      remainingPercent: nil,
      isMissing: true,
      mark: Self.mark(for: id),
      windows: []
    )
  }

  private static func mark(for id: String) -> ProviderMark {
    guard let mark = ProviderMark.forProvider(id) else {
      preconditionFailure("UsagePresentation only maps known providers; got \(id)")
    }
    return mark
  }

  private static func resetText(
    for resetDate: Date?,
    now: Date
  ) -> String {
    guard let resetDate else {
      return "reset time unavailable"
    }
    let seconds = resetDate.timeIntervalSince(now)
    guard seconds > 0 else {
      return "reset due"
    }
    let totalMinutes = Int(seconds / 60)
    if totalMinutes < 1 {
      return "in <1m"
    }
    let totalHours = totalMinutes / 60
    let minutes = totalMinutes % 60
    if totalHours < 48 {
      return "in \(totalHours)h \(minutes)m"
    }
    let days = totalHours / 24
    let hours = totalHours % 24
    return "in \(days)d \(hours)h"
  }

  private static func compactResetText(
    for resetDate: Date?,
    now: Date
  ) -> String {
    guard let resetDate else {
      return "—"
    }
    let seconds = resetDate.timeIntervalSince(now)
    guard seconds > 0 else {
      return "due"
    }
    let totalMinutes = Int(seconds / 60)
    if totalMinutes < 60 {
      return "\(totalMinutes)m"
    }
    let totalHours = totalMinutes / 60
    if totalHours < 48 {
      return String(format: "%dh%02dm", totalHours, totalMinutes % 60)
    }
    return "\(totalHours / 24)d\(totalHours % 24)h"
  }

  private static func health(
    for state: QuotaProviderState
  ) -> ProviderHealth {
    if state.stale || state.status == "stale" {
      return .stale
    }
    switch state.status {
    case "fresh":
      return .fresh
    case "auth_required":
      return .authRequired
    case "rate_limited":
      return .rateLimited
    case "unavailable":
      return .unavailable
    default:
      return .error
    }
  }
}
