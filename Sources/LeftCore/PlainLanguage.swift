import Foundation

/// Every sentence the overlay says about a provider's state.
///
/// `quota-axi` reports engineering strings — `keychain_access_required`,
/// `Claude Code endpoint rate limit`, an HTTP status. Those used to be printed
/// verbatim, which told the captain nothing he could act on. They are now
/// translated where we recognise them and dropped where we do not; the raw
/// text survives as `ProviderPresentation.technicalDetail`, which reaches only
/// the row's tooltip.
///
/// The rule for stale data is fixed: say when the last successful reading was,
/// then why it stopped. Never "cached", never "endpoint".
public enum PlainLanguage {
  /// Translates an upstream reason into a short plain cause, or `nil` when we
  /// cannot. Half-understood jargon on the surface is worse than the plain
  /// sentence on its own.
  public static func cause(for raw: String?) -> String? {
    guard
      let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
      !raw.isEmpty
    else {
      return nil
    }
    let text = raw.lowercased()
    // Keychain first: it is the one cause with a repair the app can offer, and
    // its strings also mention sign-ins.
    if text.contains("keychain") {
      return "keychain blocked"
    }
    if text.contains("429") || text.contains("throttl")
      || (text.contains("rate") && text.contains("limit"))
    {
      return "too many requests"
    }
    for marker in [
      "network", "offline", "timeout", "timed out", "connection",
      "unreachable", "dns",
    ] where text.contains(marker) {
      return "no connection"
    }
    for marker in [
      "sign-in", "sign in", "signin", "auth", "expired", "credential",
    ] where text.contains(marker) {
      return "sign-in expired"
    }
    return nil
  }

  public static func title(for health: ProviderHealth) -> String {
    switch health {
    case .fresh:
      return "Live"
    case .stale:
      return "Last good reading"
    case .authRequired:
      return "Sign-in needed"
    case .rateLimited:
      return "Waiting for the provider"
    case .unavailable:
      return "No data"
    case .error:
      return "Refresh failed"
    }
  }

  public static func message(
    health: ProviderHealth,
    refreshedAt: Date?,
    reason: String?,
    now: Date = Date()
  ) -> String {
    let age = refreshedAt.flatMap { Freshness.compactAge(from: $0, to: now) }
    let cause = cause(for: reason)
    switch health {
    case .fresh:
      return "Up to date"
    case .stale:
      let lead =
        age.map { "Last good reading \($0) ago" }
        ?? "Showing the last good reading"
      return cause.map { "\(lead) · \($0)" } ?? lead
    case .authRequired:
      return cause == "keychain blocked"
        ? "macOS blocked access to the saved sign-in"
        : "Sign in again to refresh this"
    case .rateLimited:
      return "Provider is limiting requests"
    case .unavailable:
      return "No usage data from this provider"
    case .error:
      return age.map { "Refresh failed · last good reading \($0) ago" }
        ?? "Refresh failed"
    }
  }

  /// The short state label on the provider row. It ages only what is stale, so
  /// the header keeps sole ownership of the freshness statement.
  public static func badge(
    health: ProviderHealth,
    refreshedAt: Date?,
    now: Date = Date()
  ) -> String {
    switch health {
    case .fresh:
      return "LIVE"
    case .stale:
      guard let refreshedAt,
        let age = Freshness.compactAge(from: refreshedAt, to: now)
      else {
        return "OLD"
      }
      return "\(age) OLD"
    case .authRequired:
      return "SIGN IN"
    case .rateLimited:
      return "WAITING"
    case .unavailable:
      return "NO DATA"
    case .error:
      return "FAILED"
    }
  }

  /// The tightest window's reading as the status item prints it. A provider
  /// absent from the report is not the same as one that answered and had
  /// nothing to say, so it gets the neutral dash rather than a cross.
  public static func compactValue(
    health: ProviderHealth,
    remainingPercent: Int?,
    isMissing: Bool = false
  ) -> String {
    guard !isMissing else {
      return "—"
    }
    switch health {
    case .authRequired, .error:
      return "!"
    case .rateLimited:
      return "⏳"
    case .unavailable:
      return "×"
    case .fresh, .stale:
      guard let remainingPercent else {
        return "—"
      }
      return health == .stale
        ? "~\(remainingPercent)%"
        : "\(remainingPercent)%"
    }
  }

  /// What VoiceOver says for one provider's reading. The status item draws its
  /// numbers into a template image, which assistive technology cannot read, so
  /// this is the only version of the status that gets spoken.
  public static func spokenValue(
    health: ProviderHealth,
    remainingPercent: Int?
  ) -> String {
    switch health {
    case .fresh:
      return remainingPercent.map { "\($0)% left" } ?? "no data"
    case .stale:
      return remainingPercent.map { "\($0)% left, last known reading" }
        ?? "no data"
    case .authRequired:
      return "sign-in needed"
    case .rateLimited:
      return "waiting for the provider"
    case .unavailable:
      return "no data"
    case .error:
      return "not readable"
    }
  }
}
