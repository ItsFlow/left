import Foundation

/// The single freshness statement. The redesign study found the old popover
/// said how current the data was in three competing places; there is now one
/// sentence, and this is where it comes from.
public enum Freshness {
  public static func statement(lastCheck: Date?, now: Date = Date()) -> String {
    guard let lastCheck else {
      return "not checked yet"
    }
    let age = compactAge(from: lastCheck, to: now)
    return age == nil ? "checked just now" : "checked \(age!) ago"
  }

  /// A short age for a dense column: `12m`, `4h`, `3d`. `nil` means the
  /// difference rounds to nothing, so the caller can say "just now" rather
  /// than print a misleading `0m`.
  public static func compactAge(from: Date, to now: Date) -> String? {
    let seconds = now.timeIntervalSince(from)
    guard seconds >= 60 else {
      return nil
    }
    let minutes = Int(seconds / 60)
    if minutes < 60 {
      return "\(minutes)m"
    }
    let hours = minutes / 60
    if hours < 24 {
      return "\(hours)h"
    }
    return "\(hours / 24)d"
  }
}
