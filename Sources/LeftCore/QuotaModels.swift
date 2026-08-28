import Foundation

public struct QuotaReport: Decodable, Sendable {
  public let generatedAt: Date
  public let schemaVersion: Int
  public let providers: [QuotaProvider]
}

public struct QuotaProvider: Decodable, Sendable {
  public let provider: String
  public let label: String
  public let source: String
  public let plan: String?
  public let windows: [QuotaWindow]
  public let state: QuotaProviderState
}

public struct QuotaWindow: Decodable, Sendable {
  public let id: String
  public let label: String
  public let kind: String
  public let percentUsed: Double?
  public let percentRemaining: Double?
  public let resetsAt: Date?
}

public struct QuotaProviderState: Decodable, Sendable {
  public let status: String
  public let stale: Bool
  public let refreshedAt: Date?
  public let reason: String?
  public let remedyCommand: String?
  /// Free-form explanation from the provider (for example
  /// `"Claude sign-in required"`). Present whenever a refresh could not reach
  /// the provider, including when the report still carries cached windows.
  public let error: String?
}

public enum QuotaDecodingError: Error, Equatable, Sendable {
  case unsupportedSchema(Int)
}

public enum QuotaReportDecoder {
  /// quota-axi schema versions this build understands. Additive bumps stay
  /// backward-compatible with the model above, so accept the known set rather
  /// than pinning a single version (which stalls the app the moment quota-axi
  /// ships a new one).
  static let supportedSchemaVersions: Set<Int> = [2, 3]

  public static func decode(_ data: Data) throws -> QuotaReport {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .custom { decoder in
      let value = try decoder.singleValueContainer().decode(String.self)
      let fractional = ISO8601DateFormatter()
      fractional.formatOptions = [
        .withInternetDateTime,
        .withFractionalSeconds,
      ]
      if let date = fractional.date(from: value) {
        return date
      }
      let standard = ISO8601DateFormatter()
      standard.formatOptions = [.withInternetDateTime]
      if let date = standard.date(from: value) {
        return date
      }
      throw DecodingError.dataCorruptedError(
        in: try decoder.singleValueContainer(),
        debugDescription: "Expected an ISO 8601 timestamp"
      )
    }
    let report = try decoder.decode(QuotaReport.self, from: data)
    // quota-axi bumps schemaVersion on additive changes; v3 added forward-only
    // fields (windowSeconds, percentRemaining, pace, quotaSemantics, credits)
    // that Decodable ignores. Everything the model needs is unchanged, so both
    // 2 and 3 decode. A hard `== 2` here was the "Refresh failed" bug: fresh v3
    // reports were rejected after the data arrived intact.
    guard Self.supportedSchemaVersions.contains(report.schemaVersion) else {
      throw QuotaDecodingError.unsupportedSchema(report.schemaVersion)
    }
    return report
  }
}
