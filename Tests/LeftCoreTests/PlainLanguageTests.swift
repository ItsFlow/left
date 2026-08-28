import Foundation
import Testing

@testable import LeftCore

/// The captain could not act on `Claude Code endpoint rate limit showing the
/// last …`. Upstream reasons are engineering strings; the popover translates
/// the ones it recognises and drops the ones it does not.
@Test("upstream reasons are translated into plain causes")
func upstreamReasonsAreTranslated() {
  #expect(
    PlainLanguage.cause(for: "keychain_access_required")
      == "keychain blocked"
  )
  #expect(
    PlainLanguage.cause(for: "Claude sign-in required") == "sign-in expired"
  )
  #expect(PlainLanguage.cause(for: "oauth_expired") == "sign-in expired")
  #expect(
    PlainLanguage.cause(for: "rate_limited") == "too many requests"
  )
  #expect(
    PlainLanguage.cause(for: "HTTP 429 from the usage endpoint")
      == "too many requests"
  )
  #expect(
    PlainLanguage.cause(for: "connection timed out")
      == "no connection"
  )
}

/// An untranslatable reason is dropped rather than shown. Half-understood
/// jargon on the surface is worse than the plain sentence on its own.
@Test("jargon we cannot translate never reaches the surface")
func untranslatableJargonIsDropped() {
  #expect(PlainLanguage.cause(for: nil) == nil)
  #expect(PlainLanguage.cause(for: "   ") == nil)
  #expect(PlainLanguage.cause(for: "ECONNRESET in provider shim 7") == nil)
}

@Test("stale data is explained as a last successful reading with its age")
func staleIsExplainedAsALastReading() {
  let now = Date(timeIntervalSince1970: 1_800_000_000)

  #expect(
    PlainLanguage.message(
      health: .stale,
      refreshedAt: now.addingTimeInterval(-12 * 60),
      reason: "Claude sign-in required",
      now: now
    ) == "Last good reading 12m ago · sign-in expired"
  )
  #expect(
    PlainLanguage.message(
      health: .stale,
      refreshedAt: now.addingTimeInterval(-12 * 60),
      reason: "keychain_access_required",
      now: now
    ) == "Last good reading 12m ago · keychain blocked"
  )
  // No age on record: say so rather than invent one.
  #expect(
    PlainLanguage.message(
      health: .stale,
      refreshedAt: nil,
      reason: nil,
      now: now
    ) == "Showing the last good reading"
  )
}

@Test("every state has a plain sentence and no implementation words")
func everyStateHasAPlainSentence() {
  let now = Date(timeIntervalSince1970: 1_800_000_000)
  let messages: [String] = [
    PlainLanguage.message(
      health: .fresh,
      refreshedAt: now,
      reason: nil,
      now: now
    ),
    PlainLanguage.message(
      health: .stale,
      refreshedAt: now.addingTimeInterval(-4 * 3600),
      reason: "Claude Code endpoint rate limit",
      now: now
    ),
    PlainLanguage.message(
      health: .authRequired,
      refreshedAt: nil,
      reason: "oauth_expired",
      now: now
    ),
    PlainLanguage.message(
      health: .rateLimited,
      refreshedAt: now.addingTimeInterval(-60),
      reason: "429",
      now: now
    ),
    PlainLanguage.message(
      health: .unavailable,
      refreshedAt: nil,
      reason: nil,
      now: now
    ),
    PlainLanguage.message(
      health: .error,
      refreshedAt: now.addingTimeInterval(-3 * 3600),
      reason: nil,
      now: now
    ),
  ]

  let banned = ["endpoint", "oauth", "http", "429", "_", "api", "token"]
  for message in messages {
    let lowered = message.lowercased()
    for word in banned {
      #expect(!lowered.contains(word), "\(message) still says \(word)")
    }
    // The notice is a single line in a 340 pt surface; anything longer than
    // this truncates before the reader gets to the point.
    #expect(message.count <= 46, "\(message) is too long for one line")
    #expect(message.first?.isUppercase == true)
  }
}

@Test("state badges name the state in plain words")
func badgesArePlain() {
  let now = Date(timeIntervalSince1970: 1_800_000_000)

  #expect(
    PlainLanguage.badge(health: .fresh, refreshedAt: now, now: now) == "LIVE"
  )
  #expect(
    PlainLanguage.badge(
      health: .stale,
      refreshedAt: now.addingTimeInterval(-12 * 60),
      now: now
    ) == "12m OLD"
  )
  #expect(
    PlainLanguage.badge(health: .stale, refreshedAt: nil, now: now) == "OLD"
  )
  #expect(
    PlainLanguage.badge(health: .authRequired, refreshedAt: nil, now: now)
      == "SIGN IN"
  )
  #expect(
    PlainLanguage.badge(health: .rateLimited, refreshedAt: nil, now: now)
      == "WAITING"
  )
  #expect(
    PlainLanguage.badge(health: .unavailable, refreshedAt: nil, now: now)
      == "NO DATA"
  )
  #expect(
    PlainLanguage.badge(health: .error, refreshedAt: nil, now: now)
      == "FAILED"
  )
}
