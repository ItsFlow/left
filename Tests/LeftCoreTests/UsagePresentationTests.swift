import Foundation
import Testing

@testable import LeftCore

/// The status item and the popover read from the same two fields, so a
/// provider cannot say one thing in the menu bar and another in the overlay.
/// The compact value is the tightest window's, because that is the one that
/// will stop work first.
@Test("each provider carries its own short name and compact value")
func providersCarryTheirCompactReading() throws {
  let now = try #require(
    ISO8601DateFormatter().date(from: "2026-07-26T14:10:00Z")
  )
  let presentation = UsagePresentation(report: try loadDemoReport(), now: now)
  let claude = try #require(
    presentation.providers.first(where: { $0.id == "claude" })
  )
  let codex = try #require(
    presentation.providers.first(where: { $0.id == "codex" })
  )
  let grok = try #require(
    presentation.providers.first(where: { $0.id == "grok" })
  )

  #expect(claude.shortName == "Claude")
  #expect(claude.compactValue == "~40%")
  #expect(codex.shortName == "GPT")
  #expect(codex.compactValue == "50%")
  #expect(grok.shortName == "Grok")
  #expect(grok.displayName == "Grok")
  #expect(grok.compactValue == "80%")
}

@Test("stale provider data is labeled with safe repair guidance")
func staleProviderIsExplicit() throws {
  let report = try loadDemoReport()
  let now = try #require(
    ISO8601DateFormatter().date(from: "2026-07-26T14:10:00Z")
  )

  let claude = try #require(
    UsagePresentation(report: report, now: now)
      .providers.first(where: { $0.id == "claude" })
  )

  #expect(claude.health == .stale)
  #expect(claude.stateTitle == "Last good reading")
  #expect(
    claude.stateMessage == "Last good reading 12m ago · keychain blocked"
  )
  #expect(
    claude.safeRemedyCommand == "quota-axi --allow-keychain-prompt"
  )
}

@Test("authentication failures replace percentages with an error marker")
func authenticationFailureIsExplicit() throws {
  let data = try #require(
    """
    {
      "generatedAt": "2026-07-26T14:10:00Z",
      "schemaVersion": 2,
      "providers": [{
        "provider": "claude",
        "label": "Claude",
        "source": "unavailable",
        "windows": [],
        "state": {
          "status": "auth_required",
          "stale": false,
          "sourcesTried": ["oauth"],
          "reason": "oauth_expired"
        }
      }]
    }
    """.data(using: .utf8)
  )

  let presentation = UsagePresentation(
    report: try QuotaReportDecoder.decode(data)
  )
  let claude = try #require(presentation.providers.first)

  #expect(claude.compactValue == "!")
  // The absent provider is not the same as one that answered with nothing.
  #expect(presentation.providers.last?.compactValue == "—")
  #expect(claude.health == .authRequired)
  #expect(claude.stateTitle == "Sign-in needed")
  #expect(claude.stateMessage == "Sign in again to refresh this")
  #expect(claude.safeRemedyCommand == nil)
}

/// Regression for the 2026-07-27 MacBook Pro incident: the Claude OAuth
/// access token expired, `quota-axi` fell back to its last good snapshot and
/// reported `state.error = "Claude sign-in required"` alongside
/// `status: "stale"`. The popover dropped that reason and showed only the
/// generic stale wording, so frozen percentages looked like an ordinary lag
/// instead of an expired credential.
///
/// The reason still has to survive — but in the captain's words, not the
/// provider's. The raw string moves to the tooltip.
@Test("stale data explains itself in plain words and keeps the raw reason")
func staleProviderExplainsItselfPlainly() throws {
  let data = try #require(
    """
    {
      "generatedAt": "2026-07-27T22:39:05.122Z",
      "schemaVersion": 2,
      "providers": [
        {
          "provider": "claude",
          "label": "Claude",
          "source": "cache",
          "plan": "max",
          "windows": [{
            "id": "five_hour",
            "label": "session",
            "kind": "session",
            "percentUsed": 0,
            "percentRemaining": 100
          }],
          "state": {
            "status": "stale",
            "stale": true,
            "sourcesTried": ["oauth-file", "keychain", "cache"],
            "refreshedAt": "2026-07-27T19:41:00.033Z",
            "error": "Claude sign-in required"
          }
        },
        {
          "provider": "codex",
          "label": "Codex",
          "source": "cli-rpc",
          "plan": "prolite",
          "windows": [{
            "id": "weekly",
            "label": "week",
            "kind": "weekly",
            "percentUsed": 20,
            "percentRemaining": 80
          }],
          "state": {
            "status": "fresh",
            "stale": false,
            "sourcesTried": ["oauth", "cli-rpc"],
            "refreshedAt": "2026-07-27T22:39:05.120Z"
          }
        }
      ]
    }
    """.data(using: .utf8)
  )
  let now = try #require(
    ISO8601DateFormatter().date(from: "2026-07-27T22:39:05Z")
  )

  let presentation = UsagePresentation(
    report: try QuotaReportDecoder.decode(data),
    now: now
  )
  let claude = try #require(
    presentation.providers.first(where: { $0.id == "claude" })
  )
  let codex = try #require(
    presentation.providers.first(where: { $0.id == "codex" })
  )

  #expect(claude.health == .stale)
  #expect(claude.stateTitle == "Last good reading")
  // Why it is frozen still reaches the surface — as a plain cause.
  #expect(claude.stateMessage == "Last good reading 2h ago · sign-in expired")
  // The provider's own wording is kept for the tooltip, not the line.
  #expect(claude.technicalDetail == "Claude sign-in required")
  #expect(claude.safeRemedyCommand == nil)
  // The healthy provider in the same report stays untouched.
  #expect(codex.health == .fresh)
  #expect(codex.stateMessage == "Up to date")
  #expect(codex.technicalDetail == nil)
  #expect(claude.compactValue == "~100%")
  #expect(codex.compactValue == "80%")
}

@Test("a fresh provider never inherits a stale reason")
func freshProviderIgnoresStaleReason() throws {
  let data = try #require(
    """
    {
      "generatedAt": "2026-07-27T22:41:16.347Z",
      "schemaVersion": 2,
      "providers": [{
        "provider": "claude",
        "label": "Claude",
        "source": "oauth",
        "plan": "max",
        "windows": [{
          "id": "five_hour",
          "label": "session",
          "kind": "session",
          "percentUsed": 10,
          "percentRemaining": 90
        }],
        "state": {
          "status": "fresh",
          "stale": false,
          "sourcesTried": ["keychain", "oauth", "oauth-profile"],
          "refreshedAt": "2026-07-27T22:41:16.064Z"
        }
      }]
    }
    """.data(using: .utf8)
  )

  let claude = try #require(
    UsagePresentation(report: try QuotaReportDecoder.decode(data))
      .providers.first(where: { $0.id == "claude" })
  )

  #expect(claude.health == .fresh)
  #expect(claude.stateMessage == "Up to date")
}

@Test("a missing target provider remains visible as no data")
func missingProviderRemainsVisible() throws {
  let data = try #require(
    """
    {
      "generatedAt": "2026-07-26T14:10:00Z",
      "schemaVersion": 2,
      "providers": []
    }
    """.data(using: .utf8)
  )

  let presentation = UsagePresentation(
    report: try QuotaReportDecoder.decode(data)
  )
  let codex = try #require(
    presentation.providers.first(where: { $0.id == "codex" })
  )

  #expect(presentation.providers.count == 3)
  #expect(codex.health == .unavailable)
  #expect(codex.stateTitle == "No data")
  #expect(codex.stateMessage == "No usage data from this provider")
  #expect(codex.windows.isEmpty)
}

@Test("quota provider failures have distinct display states")
func providerFailuresHaveDistinctStates() throws {
  let cases: [(String, ProviderHealth, String)] = [
    ("rate_limited", .rateLimited, "Waiting for the provider"),
    ("unavailable", .unavailable, "No data"),
    ("error", .error, "Refresh failed"),
  ]

  for (status, expectedHealth, expectedTitle) in cases {
    let json = """
      {
        "generatedAt": "2026-07-26T14:10:00Z",
        "schemaVersion": 2,
        "providers": [{
          "provider": "codex",
          "label": "Codex",
          "source": "unavailable",
          "windows": [],
          "state": {
            "status": "\(status)",
            "stale": false,
            "sourcesTried": []
          }
        }]
      }
      """
    let report = try QuotaReportDecoder.decode(Data(json.utf8))
    let provider = try #require(
      UsagePresentation(report: report)
        .providers.first(where: { $0.id == "codex" })
    )

    #expect(provider.health == expectedHealth)
    #expect(provider.stateTitle == expectedTitle)
  }
}

@Test("all subscription and model windows include reset countdowns")
func windowsIncludeResetCountdowns() throws {
  let now = try #require(
    ISO8601DateFormatter().date(from: "2026-07-26T14:10:00Z")
  )
  let claude = try #require(
    UsagePresentation(report: loadDemoReport(), now: now)
      .providers.first(where: { $0.id == "claude" })
  )
  let session = try #require(
    claude.windows.first(where: { $0.kind == "session" })
  )
  let model = try #require(
    claude.windows.first(where: { $0.kind == "model" })
  )

  #expect(claude.windows.count == 3)
  #expect(session.remainingPercent == 70)
  #expect(session.resetText == "in 4h 20m")
  #expect(model.label == "Opus week")
  #expect(model.remainingPercent == 80)
}

/// Finding #7 of the redesign study: freshness used to be stated three ways
/// (a badge, a coloured sentence, and a "Provider data updated … ago" line).
/// There is now exactly one age statement, and it belongs to the header.
@Test("freshness is stated once, in words, from the last successful check")
func freshnessIsStatedOnce() throws {
  let now = try #require(
    ISO8601DateFormatter().date(from: "2026-07-26T14:10:00Z")
  )

  #expect(Freshness.statement(lastCheck: nil, now: now) == "not checked yet")
  #expect(
    Freshness.statement(lastCheck: now, now: now) == "checked just now"
  )
  #expect(
    Freshness.statement(
      lastCheck: now.addingTimeInterval(-12 * 60),
      now: now
    ) == "checked 12m ago"
  )
  #expect(
    Freshness.statement(
      lastCheck: now.addingTimeInterval(-4 * 3600),
      now: now
    ) == "checked 4h ago"
  )
  #expect(
    Freshness.statement(
      lastCheck: now.addingTimeInterval(-3 * 86400),
      now: now
    ) == "checked 3d ago"
  )
}

/// The per-provider badge carries the provider's own age only when that age
/// is bad news, which is what makes it a state label rather than a second
/// freshness statement competing with the header.
@Test("the provider badge names the state and ages only what is stale")
func providerBadgeNamesTheState() throws {
  let report = try loadDemoReport()
  let now = try #require(
    ISO8601DateFormatter().date(from: "2026-07-26T14:10:00Z")
  )
  let presentation = UsagePresentation(report: report, now: now)
  let claude = try #require(
    presentation.providers.first(where: { $0.id == "claude" })
  )
  let codex = try #require(
    presentation.providers.first(where: { $0.id == "codex" })
  )

  #expect(claude.badgeText(now: now) == "12m OLD")
  #expect(codex.badgeText(now: now) == "LIVE")
}

@Test("every unhealthy state has its own short badge")
func unhealthyStatesHaveBadges() throws {
  let cases: [(String, String)] = [
    ("auth_required", "SIGN IN"),
    ("rate_limited", "WAITING"),
    ("unavailable", "NO DATA"),
    ("error", "FAILED"),
  ]

  for (status, expected) in cases {
    let json = """
      {
        "generatedAt": "2026-07-26T14:10:00Z",
        "schemaVersion": 2,
        "providers": [{
          "provider": "codex",
          "label": "Codex",
          "source": "unavailable",
          "windows": [],
          "state": {"status": "\(status)", "stale": false, "sourcesTried": []}
        }]
      }
      """
    let provider = try #require(
      UsagePresentation(report: try QuotaReportDecoder.decode(Data(json.utf8)))
        .providers.first(where: { $0.id == "codex" })
    )

    #expect(provider.badgeText() == expected)
  }
}

/// The dense grid has one line per window, so the reset has to be a short
/// clock reading, not the long "in 4h 20m · 18:30" pair the old card used.
@Test("each window carries an exact reset clock reading for its column")
func windowsCarryAnExactResetReading() throws {
  let now = try #require(
    ISO8601DateFormatter().date(from: "2026-07-26T14:10:00Z")
  )
  let claude = try #require(
    UsagePresentation(report: try loadDemoReport(), now: now)
      .providers.first(where: { $0.id == "claude" })
  )
  let session = try #require(claude.windows.first)

  #expect(session.compactResetText == "4h20m")
  #expect(session.resetText == "in 4h 20m")
  #expect(session.resetsAt != nil)

  let week = try #require(
    claude.windows.first(where: { $0.kind == "weekly" })
  )
  #expect(week.compactResetText == "3d18h")
}

/// `.capitalized` used to run over the provider's own casing. The label column
/// is fixed width, so it also has to shorten the trailing unit rather than let
/// a model window truncate.
@Test("window labels keep provider casing and fit the fixed label column")
func windowLabelsAreColumnReady() throws {
  let now = try #require(
    ISO8601DateFormatter().date(from: "2026-07-26T14:10:00Z")
  )
  let presentation = UsagePresentation(
    report: try loadDemoReport(),
    now: now
  )
  let labels = presentation.providers.flatMap { provider in
    provider.windows.map(\.displayLabel)
  }

  #expect(
    labels == [
      "Session", "Week", "Opus wk",
      "Session", "Week", "GPT-5.2-Codex wk",
      "Credits", "Grok Build",
    ]
  )
  // The raw label stays available for the row's tooltip.
  #expect(
    presentation.providers.first(where: { $0.id == "codex" })?
      .windows.last?.label == "GPT-5.2-Codex week"
  )
}

@Test("a window with no reset time says so instead of inventing one")
func missingResetIsHonest() throws {
  let json = """
    {
      "generatedAt": "2026-07-26T14:10:00Z",
      "schemaVersion": 2,
      "providers": [{
        "provider": "codex",
        "label": "Codex",
        "source": "cli-rpc",
        "windows": [{
          "id": "weekly",
          "label": "week",
          "kind": "weekly",
          "percentUsed": 20,
          "percentRemaining": 80
        }],
        "state": {"status": "fresh", "stale": false, "sourcesTried": []}
      }]
    }
    """
  let window = try #require(
    UsagePresentation(report: try QuotaReportDecoder.decode(Data(json.utf8)))
      .providers.first(where: { $0.id == "codex" })?.windows.first
  )

  #expect(window.compactResetText == "—")
}
