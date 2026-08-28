import Foundation

@testable import LeftCore

/// The synthetic, credential-free demo report, shared by every suite that
/// needs a three-provider day.
func loadDemoReport() throws -> QuotaReport {
  let testFile = URL(fileURLWithPath: #filePath)
  let fixture =
    testFile
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .appendingPathComponent("Fixtures/demo-quota.json")
  return try QuotaReportDecoder.decode(Data(contentsOf: fixture))
}
