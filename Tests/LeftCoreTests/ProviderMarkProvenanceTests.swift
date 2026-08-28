import CoreGraphics
import CryptoKit
import Foundation
import Testing

@testable import LeftCore

/// The provenance gate.
///
/// Left draws trademarks it does not own. The only defensible version of
/// that is: the geometry on screen is the geometry the vendor publishes, and
/// nobody can quietly substitute an interpretation of it. These tests are what
/// makes that checkable rather than a claim in a comment.
///
/// Three links in the chain, each held separately:
///
///  1. `Assets/provider-marks/*.svg` still hashes to the bytes recorded in
///     `PROVENANCE.json` at retrieval — the vendored asset is unedited.
///  2. `ProviderMarkGeometry` carries those files' `d` attributes verbatim —
///     the compiled geometry is the vendored geometry.
///  3. What `ProviderMark` actually draws still matches the official
///     silhouette — the drawing code did not get re-pointed at something
///     hand-made while the constants sat there looking innocent.
///
/// Break any link and the mark on screen stops being the official one, which is
/// exactly the regression this project has already shipped once.

private func repositoryRoot() -> URL {
  URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
}

private struct ProvenanceRecord: Decodable {
  let file: String
  let sourceURL: String
  let sha256: String
  let byteCount: Int
  let viewBox: String
  let pathDataSHA256: String
}

private struct ProvenanceManifest: Decodable {
  let retrievedAt: String
  let assets: [String: ProvenanceRecord]
}

private func loadManifest() throws -> ProvenanceManifest {
  let url = repositoryRoot()
    .appendingPathComponent("Assets/provider-marks/PROVENANCE.json")
  return try JSONDecoder().decode(
    ProvenanceManifest.self,
    from: Data(contentsOf: url)
  )
}

private func loadAsset(_ record: ProvenanceRecord) throws -> Data {
  try Data(
    contentsOf: repositoryRoot()
      .appendingPathComponent("Assets/provider-marks/\(record.file)")
  )
}

private func sha256(_ data: Data) -> String {
  SHA256.hash(data: data)
    .map { String(format: "%02x", $0) }
    .joined()
}

/// The mark's path data as the vendor script compiles it. A one-path favicon
/// is taken as written. Grok's plated favicon concatenates the unmasked
/// official-colour blades; the rounded plate and the masked hairline stay out.
/// No whitespace normalising: byte fidelity is the whole point.
private func pathData(inSVG svg: String, mark: ProviderMark) throws -> String {
  switch mark {
  case .claude, .gpt:
    let pattern = try NSRegularExpression(pattern: "d=\"([^\"]+)\"")
    let range = NSRange(svg.startIndex..., in: svg)
    let matches = pattern.matches(in: svg, range: range)
    #expect(matches.count == 1, "a mark asset must hold exactly one path")
    let match = try #require(matches.first)
    return String(svg[try #require(Range(match.range(at: 1), in: svg))])
  case .grok:
    let tag = try NSRegularExpression(pattern: "<path\\b([^>]*)>")
    let range = NSRange(svg.startIndex..., in: svg)
    var pieces: [String] = []
    for match in tag.matches(in: svg, range: range) {
      let attrs = String(svg[try #require(Range(match.range(at: 1), in: svg))])
      guard attrs.contains("fill=\"#FCFCFC\"") else { continue }
      guard !attrs.contains("mask=") else { continue }
      let data = try NSRegularExpression(pattern: "d=\"([^\"]+)\"")
      let found = try #require(
        data.firstMatch(in: attrs, range: NSRange(attrs.startIndex..., in: attrs)))
      pieces.append(String(attrs[try #require(Range(found.range(at: 1), in: attrs))]))
    }
    #expect(pieces.count == 2, "Grok's mark is two unmasked blades")
    return pieces.joined()
  }
}

private func viewBox(inSVG svg: String) throws -> String {
  let pattern = try NSRegularExpression(pattern: "viewBox=\"([^\"]+)\"")
  let range = NSRange(svg.startIndex..., in: svg)
  let match = try #require(pattern.firstMatch(in: svg, range: range))
  return String(svg[try #require(Range(match.range(at: 1), in: svg))])
}

private func record(for mark: ProviderMark) throws -> ProvenanceRecord {
  let manifest = try loadManifest()
  return try #require(manifest.assets[mark.rawValue])
}

// MARK: - Link 1: the vendored bytes are the retrieved bytes

@Test(
  "each vendored asset still hashes to what was retrieved from the vendor",
  arguments: ProviderMark.allCases
)
func vendoredAssetsAreUnedited(mark: ProviderMark) throws {
  let record = try record(for: mark)
  let data = try loadAsset(record)

  #expect(sha256(data) == record.sha256)
  #expect(data.count == record.byteCount)
}

/// A first-party URL is the entire licence to draw these shapes. A logo lifted
/// from a third-party icon pack is a different provenance claim, and this is
/// the assertion that keeps a well-meaning refresh from making one.
@Test(
  "every asset is recorded against a first-party vendor origin",
  arguments: ProviderMark.allCases
)
func assetsCameFromFirstPartyOrigins(mark: ProviderMark) throws {
  let record = try record(for: mark)
  let host = try #require(URL(string: record.sourceURL)?.host)

  #expect(record.sourceURL.hasPrefix("https://"))
  switch mark {
  case .claude:
    #expect(host == "claude.ai" || host.hasSuffix(".anthropic.com"))
  case .gpt:
    #expect(host == "chatgpt.com" || host.hasSuffix(".openai.com"))
  case .grok:
    #expect(host == "grok.com" || host == "x.ai" || host.hasSuffix(".x.ai"))
  }
}

// MARK: - Link 2: the compiled geometry is the vendored geometry

/// The constant the app compiles is compared against the file byte for byte.
/// This is the assertion that fails the moment someone "tidies up" a curve.
@Test(
  "the compiled path data is the asset's path data, verbatim",
  arguments: ProviderMark.allCases
)
func compiledGeometryMatchesTheAsset(mark: ProviderMark) throws {
  let record = try record(for: mark)
  let svg = try #require(String(data: try loadAsset(record), encoding: .utf8))

  let compiled = ProviderMarkGeometry.forMark(mark)

  #expect(compiled.pathData == (try pathData(inSVG: svg, mark: mark)))
  #expect(compiled.viewBox == (try viewBox(inSVG: svg)))
  #expect(compiled.viewBox == record.viewBox)
  #expect(sha256(Data(compiled.pathData.utf8)) == record.pathDataSHA256)
}

@Test(
  "the vendored geometry parses whole, with every piece of the mark",
  arguments: ProviderMark.allCases
)
func vendoredGeometryParses(mark: ProviderMark) throws {
  let geometry = ProviderMarkGeometry.forMark(mark)
  let path = try SVGPath.path(from: geometry.pathData)

  #expect(!path.isEmpty)
  #expect(SVGPath.subpathCount(of: path) == geometry.subpathCount)
  // The artwork fills its own canvas; a mark shrunk into a corner means the
  // parse dropped commands.
  let box = path.boundingBoxOfPath
  #expect(box.width > geometry.canvas.width * 0.5)
  #expect(box.height > geometry.canvas.height * 0.5)
}

// MARK: - Link 3: what is drawn is still the official silhouette

/// A coarse 32×32 one-bit print of the rendered mark, committed below.
///
/// It is deliberately low resolution: fine enough that no other logo lands on
/// it, coarse enough that antialiasing differences between macOS releases do
/// not. Swapping the Claude burst for a cloud, or the OpenAI knot for a
/// hexagon, moves this by tens of percent — the tolerance is 3%.
private func silhouettePrint(_ mark: ProviderMark) throws -> [Bool] {
  let raster = try Raster(image: mark.template(height: 32), pixelSize: 32)
  var bits: [Bool] = []
  bits.reserveCapacity(32 * 32)
  for y in 0..<32 {
    for x in 0..<32 {
      bits.append(raster.alpha(atX: x, y: y) > 0.5)
    }
  }
  return bits
}

private func decodePrint(_ hex: String) -> [Bool] {
  var bits: [Bool] = []
  for character in hex {
    let nibble = character.hexDigitValue ?? 0
    for shift in stride(from: 3, through: 0, by: -1) {
      bits.append((nibble >> shift) & 1 == 1)
    }
  }
  return bits
}

private func disagreement(_ lhs: [Bool], _ rhs: [Bool]) -> Double {
  guard lhs.count == rhs.count, !lhs.isEmpty else {
    return 1
  }
  let different = zip(lhs, rhs).reduce(0) { $0 + ($1.0 == $1.1 ? 0 : 1) }
  return Double(different) / Double(lhs.count)
}

@Test(
  "the drawn mark still prints as the official artwork",
  arguments: ProviderMark.allCases
)
func drawnMarkMatchesTheOfficialSilhouette(mark: ProviderMark) throws {
  let expected = decodePrint(ProviderMarkGeometry.forMark(mark).silhouettePrint)
  let actual = try silhouettePrint(mark)
  let drift = disagreement(actual, expected)

  #expect(
    drift < 0.03,
    "the drawn \(mark.rawValue) mark has drifted; print=\(encodePrint(actual))"
  )
}

private func encodePrint(_ bits: [Bool]) -> String {
  var hex = ""
  var nibble = 0
  for (index, bit) in bits.enumerated() {
    nibble = (nibble << 1) | (bit ? 1 : 0)
    if index % 4 == 3 {
      hex.append(String(nibble, radix: 16))
      nibble = 0
    }
  }
  return hex
}

/// The negative half of the same statement, naming the two symbols this
/// change removed so neither can quietly come back.
///
/// The cloud was a solid horizontal body with empty upper corners. Claude's
/// published mark is a radiating burst: ink runs out along the diagonals into
/// every corner of its canvas, which is the one thing a cloud cannot do.
@Test("the Claude mark radiates into its corners, as a cloud never would")
func claudeIsNotACloud() throws {
  let raster = try Raster(
    image: ProviderMark.claude.template(height: 44),
    pixelSize: 44
  )
  let corners = [
    CGRect(x: 0.10, y: 0.10, width: 0.16, height: 0.16),
    CGRect(x: 0.74, y: 0.10, width: 0.16, height: 0.16),
    CGRect(x: 0.10, y: 0.74, width: 0.16, height: 0.16),
    CGRect(x: 0.74, y: 0.74, width: 0.16, height: 0.16),
  ]

  for corner in corners {
    #expect(raster.meanAlpha(inRelativeRect: corner) > 0.05)
  }
}

/// The GPT glyph was a regular hexagonal ring: one thick band around one empty
/// middle. OpenAI's published mark is an *interlaced knot*, and the difference
/// is countable — walk out from the centre and a single band gives one run of
/// ink, while the knot's overlapping strands give several. Anything that
/// crosses ink only once on the way out is a ring again, whatever it is called.
@Test("the GPT mark is an interlaced knot, not a single-band ring")
func gptIsNotAHexRing() throws {
  let raster = try Raster(
    image: ProviderMark.gpt.template(height: 128),
    pixelSize: 128
  )

  #expect(raster.inkRunsFromCentreToRightEdge() >= 3)
}

/// Grok's published mark is two blades, not a single invented stroke or a
/// letter. Dropping a path would collapse the silhouette to one subpath.
@Test("the Grok mark is two blades, not a stand-in glyph")
func grokIsTwoBlades() throws {
  let geometry = ProviderMarkGeometry.grok
  #expect(geometry.subpathCount == 2)
  let path = try SVGPath.path(from: geometry.pathData)
  #expect(SVGPath.subpathCount(of: path) == 2)
}
