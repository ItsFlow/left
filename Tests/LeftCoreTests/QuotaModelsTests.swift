import Foundation
import Testing

@testable import LeftCore

@Test("decodes normalized quota windows")
func decodesNormalizedQuotaWindows() throws {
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
          "percentRemaining": 64,
          "resetsAt": "2026-07-29T09:00:00Z"
        }],
        "state": {
          "status": "fresh",
          "stale": false,
          "sourcesTried": ["cli-rpc"],
          "refreshedAt": "2026-07-26T14:10:00Z"
        }
      }]
    }
    """

  let report = try QuotaReportDecoder.decode(Data(json.utf8))

  #expect(report.schemaVersion == 2)
  #expect(report.providers.first?.windows.first?.percentRemaining == 64)
}

@Test("decodes stale repair guidance")
func decodesStaleRepairGuidance() throws {
  let data = try #require(
    """
    {
      "generatedAt": "2026-07-26T14:10:00Z",
      "schemaVersion": 2,
      "providers": [{
        "provider": "claude",
        "label": "Claude",
        "source": "cache",
        "windows": [],
        "state": {
          "status": "stale",
          "stale": true,
          "sourcesTried": ["oauth", "cache"],
          "refreshedAt": "2026-07-26T13:58:00Z",
          "reason": "keychain_access_required",
          "remedyCommand": "quota-axi --allow-keychain-prompt"
        }
      }]
    }
    """.data(using: .utf8)
  )

  let state = try #require(
    QuotaReportDecoder.decode(data).providers.first?.state
  )

  #expect(state.stale)
  #expect(state.refreshedAt != nil)
  #expect(state.reason == "keychain_access_required")
  #expect(state.remedyCommand == "quota-axi --allow-keychain-prompt")
}

@Test("decodes fractional ISO 8601 timestamps")
func decodesFractionalTimestamps() throws {
  let data = try #require(
    """
    {
      "generatedAt": "2026-07-26T14:10:00.123Z",
      "schemaVersion": 2,
      "providers": []
    }
    """.data(using: .utf8)
  )

  let report = try QuotaReportDecoder.decode(data)

  #expect(report.generatedAt.timeIntervalSince1970 > 0)
}

@Test("decodes schema version 3 with forward-only fields")
func decodesSchemaVersion3() throws {
  // A realistic quota-axi v3 report: same shape the model needs, plus
  // additive fields (windowSeconds, percentRemaining, pace, quotaSemantics,
  // credits, sourcesTried) that Decodable must ignore rather than reject.
  let data = try #require(
    """
    {
      "generatedAt": "2026-08-13T10:38:04.501Z",
      "schemaVersion": 3,
      "providers": [{
        "provider": "claude",
        "label": "Claude",
        "source": "oauth",
        "plan": "max",
        "windows": [{
          "id": "five_hour",
          "label": "session",
          "kind": "session",
          "percentUsed": 20,
          "resetsAt": "2026-08-13T14:19:59.750688+00:00",
          "windowSeconds": 18000,
          "percentRemaining": 80,
          "pace": { "status": "behind", "burnMultiple": 0.774 }
        }],
        "quotaSemantics": { "kind": "rolling" },
        "state": {
          "status": "fresh",
          "stale": false,
          "sourcesTried": ["keychain", "oauth-profile"],
          "refreshedAt": "2026-08-13T10:38:04.501Z"
        }
      }]
    }
    """.data(using: .utf8)
  )

  let report = try QuotaReportDecoder.decode(data)

  #expect(report.schemaVersion == 3)
  let provider = try #require(report.providers.first)
  #expect(provider.state.status == "fresh")
  #expect(provider.windows.first?.percentUsed == 20)
  #expect(provider.windows.first?.percentRemaining == 80)
}

@Test("decodes a grok credits window from schema 3 without inventing fields")
func decodesGrokCreditsWindow() throws {
  let data = try #require(
    """
    {
      "generatedAt": "2026-08-19T22:38:19.387Z",
      "schemaVersion": 3,
      "providers": [{
        "provider": "grok",
        "label": "Grok",
        "source": "web",
        "windows": [{
          "id": "credits",
          "label": "credits",
          "kind": "credits",
          "percentUsed": 27,
          "percentRemaining": 73,
          "resetsAt": "2026-08-26T20:08:41.000Z"
        }, {
          "id": "product:grok_build",
          "label": "Grok Build",
          "kind": "credits",
          "percentUsed": 12,
          "percentRemaining": 88,
          "resetsAt": "2026-08-26T20:08:41.000Z"
        }],
        "credits": { "remaining": 0, "unit": "credits" },
        "state": {
          "status": "fresh",
          "stale": false,
          "sourcesTried": ["web"],
          "refreshedAt": "2026-08-19T22:38:19.578Z"
        }
      }]
    }
    """.data(using: .utf8)
  )

  let report = try QuotaReportDecoder.decode(data)
  let grok = try #require(report.providers.first)

  #expect(report.schemaVersion == 3)
  #expect(grok.provider == "grok")
  #expect(grok.windows.map(\.id) == ["credits", "product:grok_build"])
  #expect(grok.windows.map(\.kind) == ["credits", "credits"])
  #expect(grok.windows.first?.percentRemaining == 73)
  #expect(grok.windows.last?.percentRemaining == 88)
}

@Test("rejects an unsupported quota schema")
func rejectsUnsupportedSchema() throws {
  let data = try #require(
    """
    {
      "generatedAt": "2026-07-26T14:10:00Z",
      "schemaVersion": 99,
      "providers": [],
      "futureField": "ignored only within a supported schema"
    }
    """.data(using: .utf8)
  )

  #expect(throws: QuotaDecodingError.unsupportedSchema(99)) {
    try QuotaReportDecoder.decode(data)
  }
}
