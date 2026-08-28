import Foundation

/// Every user-visible name the app answers to, in one place, so the menu bar,
/// the overlay, the bundle, and the installer cannot drift apart.
public enum AppIdentity {
  public static let name = "Left"
  public static let executableName = "Left"
  public static let bundleFileName = "Left.app"
  public static let tagline = "Claude Code + Codex allowance"

  /// Deliberately still the pre-rename identifier. macOS keys login-item
  /// registration, TCC decisions, and keychain ACLs to the bundle identifier,
  /// so changing it would present a brand-new app and silently drop every
  /// grant the installed bundle already holds. `Left` is a presentation
  /// rename, not a new application.
  public static let bundleIdentifier = "local.firstmate.usagebar"

  public static let legacyName = "UsageBar"
  public static let legacyBundleFileName = "UsageBar.app"
}
