import Foundation
import Testing

@testable import LeftCore

@Test("the app presents itself as Left everywhere a person can read it")
func visibleNamingIsLeft() {
  #expect(AppIdentity.name == "Left")
  #expect(AppIdentity.bundleFileName == "Left.app")
  #expect(AppIdentity.executableName == "Left")
  #expect(AppIdentity.tagline == "Claude Code + Codex allowance")
}

/// The reverse-DNS identifier deliberately does *not* follow the rename.
/// Changing it would hand macOS a brand-new app: login-item registration,
/// TCC grants, and any keychain ACL the bundle has accrued are all keyed to
/// the identifier, and the rename is a presentation change, not a new app.
@Test("the bundle identifier survives the rename so grants are preserved")
func bundleIdentifierIsPreservedAcrossTheRename() {
  #expect(AppIdentity.bundleIdentifier == "local.firstmate.usagebar")
}

@Test("the previous install is named so migration can find it")
func legacyInstallIsAddressable() {
  #expect(AppIdentity.legacyName == "UsageBar")
  #expect(AppIdentity.legacyBundleFileName == "UsageBar.app")
}

/// The status item is a drawn template, so its only spoken form is the
/// accessibility label. It has to name the app rather than leave a screen
/// reader with bare punctuation.
@Test("menu-bar placeholders are named, never bare punctuation")
func statusPlaceholdersCarryTheName() {
  #expect(
    MenuBarStatus.accessibilityLabel(for: []) == "Left — no reading yet"
  )
}
