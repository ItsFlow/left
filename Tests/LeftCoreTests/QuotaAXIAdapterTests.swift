import Foundation
import Testing

@testable import LeftCore

@Test("quota-axi invocation has fixed secret-free arguments")
func invocationHasFixedSecretFreeArguments() {
  let invocation = QuotaAXIInvocation(
    executableURL: URL(fileURLWithPath: "/opt/homebrew/bin/quota-axi")
  )

  #expect(
    invocation.arguments
      == ["--provider", "claude,codex,grok", "--json"]
  )
  #expect(!invocation.arguments.contains("--full"))
  #expect(!invocation.arguments.contains(where: { $0.contains("token") }))
  #expect(!invocation.arguments.contains(where: { $0.contains("key") }))
}

@Test("quota-axi failures return a sanitized adapter error")
func commandFailureIsSanitized() async {
  let runner = StubCommandRunner(
    result: CommandResult(
      standardOutput: Data("secret-provider-output".utf8),
      exitCode: 1
    )
  )
  let adapter = QuotaAXIAdapter(
    invocation: QuotaAXIInvocation(
      executableURL: URL(fileURLWithPath: "/quota-axi")
    ),
    runner: runner
  )

  await #expect(throws: QuotaAdapterError.commandFailed) {
    try await adapter.fetch()
  }
}

@Test("malformed quota output returns a sanitized adapter error")
func malformedOutputIsSanitized() async {
  let runner = StubCommandRunner(
    result: CommandResult(
      standardOutput: Data("access_token=do-not-display".utf8),
      exitCode: 0
    )
  )
  let adapter = QuotaAXIAdapter(
    invocation: QuotaAXIInvocation(
      executableURL: URL(fileURLWithPath: "/quota-axi")
    ),
    runner: runner
  )

  await #expect(throws: QuotaAdapterError.invalidResponse) {
    try await adapter.fetch()
  }
}

@Test("executable lookup covers Homebrew on Apple and Intel Macs")
func executableLookupCoversHomebrew() {
  let candidates = QuotaAXIExecutableLocator.candidatePaths(
    pathEnvironment: "/custom/bin:/usr/bin"
  )

  #expect(candidates.first == "/opt/homebrew/bin/quota-axi")
  #expect(candidates.contains("/usr/local/bin/quota-axi"))
  #expect(candidates.contains("/custom/bin/quota-axi"))
  #expect(Set(candidates).count == candidates.count)
}

@Test("fixture adapter uses the same normalized decoder")
func fixtureAdapterUsesNormalizedDecoder() async throws {
  let testFile = URL(fileURLWithPath: #filePath)
  let fixture =
    testFile
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .appendingPathComponent("Fixtures/demo-quota.json")

  let report = try await FixtureQuotaAdapter(fileURL: fixture).fetch()

  #expect(report.providers.map(\.provider) == ["claude", "codex", "grok"])
}

@Test("live adapter finds the installed quota-axi")
func liveAdapterFindsInstalledExecutable() {
  #expect(throws: Never.self) {
    _ = try QuotaAXIAdapter.live()
  }
}

@Suite(.serialized)
struct ProcessRunnerEnvironmentTests {
  @Test("minimal GUI PATH reaches sibling Node and user-local helper")
  func minimalGUIPathReachesRuntimeAndHelper() async throws {
    let root = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: root) }
    let home = root.appendingPathComponent("home", isDirectory: true)
    let bin = root.appendingPathComponent("bin", isDirectory: true)
    let localBin = home.appendingPathComponent(".local/bin", isDirectory: true)
    try FileManager.default.createDirectory(
      at: localBin,
      withIntermediateDirectories: true
    )
    try FileManager.default.createDirectory(
      at: bin,
      withIntermediateDirectories: true
    )

    try FileManager.default.createSymbolicLink(
      at: bin.appendingPathComponent("node"),
      withDestinationURL: URL(fileURLWithPath: "/bin/sh")
    )
    try makeExecutable(
      at: localBin.appendingPathComponent("usagebar-test-codex"),
      contents: """
        #!/bin/sh
        printf '{"codex":"found"}'
        """
    )
    let executable = bin.appendingPathComponent("quota-axi")
    try makeExecutable(
      at: executable,
      contents: """
        #!/usr/bin/env node
        usagebar-test-codex
        """
    )

    let result = try await withProcessEnvironment([
      "HOME": home.path,
      "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
    ]) {
      try await ProcessQuotaCommandRunner().run(
        QuotaAXIInvocation(executableURL: executable)
      )
    }

    #expect(result.exitCode == 0)
    #expect(
      String(decoding: result.standardOutput, as: UTF8.self)
        == #"{"codex":"found"}"#
    )
  }

  @Test("child PATH has deterministic deduplicated order")
  func childPathIsOrderedAndDeduplicated() async throws {
    let root = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: root) }
    let home = root.appendingPathComponent("home", isDirectory: true)
    let bin = root.appendingPathComponent("bin", isDirectory: true)
    try FileManager.default.createDirectory(
      at: bin,
      withIntermediateDirectories: true
    )
    let executable = bin.appendingPathComponent("quota-axi")
    try makeExecutable(
      at: executable,
      contents: """
        #!/bin/sh
        printf '%s' "$PATH"
        """
    )

    let result = try await withProcessEnvironment([
      "HOME": home.path,
      "PATH":
        "/usr/bin:/opt/homebrew/bin:/custom/bin:/usr/bin:/bin:relative",
    ]) {
      try await ProcessQuotaCommandRunner().run(
        QuotaAXIInvocation(executableURL: executable)
      )
    }
    let expected = [
      bin.path,
      "/opt/homebrew/bin",
      "/usr/local/bin",
      home.appendingPathComponent(".local/bin").path,
      "/usr/bin",
      "/bin",
      "/usr/sbin",
      "/sbin",
      "/custom/bin",
    ].joined(separator: ":")

    #expect(result.exitCode == 0)
    #expect(String(decoding: result.standardOutput, as: UTF8.self) == expected)
  }

  @Test("child does not inherit secrets from the app environment")
  func childDoesNotInheritSecrets() async throws {
    let root = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: root) }
    let home = root.appendingPathComponent("home", isDirectory: true)
    let executable = root.appendingPathComponent("quota-axi")
    try makeExecutable(
      at: executable,
      contents: """
        #!/bin/sh
        env
        """
    )

    let result = try await withProcessEnvironment([
      "HOME": home.path,
      "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
      "ANTHROPIC_API_KEY": "env-secret-must-not-leak",
      "NODE_OPTIONS": "--require /tmp/evil.js",
      "SECRET_TOKEN": "do-not-pass",
      "SSH_AUTH_SOCK": "/tmp/secret.sock",
    ]) {
      try await ProcessQuotaCommandRunner().run(
        QuotaAXIInvocation(executableURL: executable)
      )
    }
    let output = String(decoding: result.standardOutput, as: UTF8.self)

    #expect(result.exitCode == 0)
    #expect(output.contains("HOME=\(home.path)"))
    #expect(!output.contains("ANTHROPIC_API_KEY"))
    #expect(!output.contains("NODE_OPTIONS"))
    #expect(!output.contains("SECRET_TOKEN"))
    #expect(!output.contains("SSH_AUTH_SOCK"))
    #expect(!output.contains("do-not-pass"))
    #expect(!output.contains("env-secret-must-not-leak"))
  }

  @Test("stdout larger than the cap is rejected without reading to EOF")
  func stdoutLargerThanTheCapIsRejected() async throws {
    let root = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: root) }
    let executable = root.appendingPathComponent("quota-axi")
    try makeExecutable(
      at: executable,
      contents: """
        #!/bin/sh
        dd if=/dev/zero bs=1024 count=64 2>/dev/null
        """
    )

    await #expect(throws: QuotaCommandRunnerError.outputTooLarge) {
      try await ProcessQuotaCommandRunner(maximumOutputBytes: 1024).run(
        QuotaAXIInvocation(executableURL: executable)
      )
    }
  }

  @Test("stdout at the cap is accepted")
  func stdoutAtTheCapIsAccepted() async throws {
    let root = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: root) }
    let executable = root.appendingPathComponent("quota-axi")
    try makeExecutable(
      at: executable,
      contents: """
        #!/bin/sh
        printf 'xxxx'
        """
    )

    let result = try await ProcessQuotaCommandRunner(maximumOutputBytes: 4)
      .run(QuotaAXIInvocation(executableURL: executable))

    #expect(result.exitCode == 0)
    #expect(result.standardOutput.count == 4)
  }

  @Test("missing HOME uses the current user's home directory")
  func missingHomeUsesCurrentUserHome() async throws {
    let root = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: root) }
    let executable = root.appendingPathComponent("quota-axi")
    try makeExecutable(
      at: executable,
      contents: """
        #!/bin/sh
        printf '%s' "$PATH"
        """
    )

    let result = try await withProcessEnvironment([
      "HOME": nil,
      "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
    ]) {
      try await ProcessQuotaCommandRunner().run(
        QuotaAXIInvocation(executableURL: executable)
      )
    }
    let path = String(decoding: result.standardOutput, as: UTF8.self)
    let fallback = FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent(".local/bin").path

    #expect(result.exitCode == 0)
    #expect(path.split(separator: ":").contains(Substring(fallback)))
  }

  private func makeTemporaryDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(
      at: directory,
      withIntermediateDirectories: true
    )
    return directory
  }

  private func makeExecutable(
    at url: URL,
    contents: String
  ) throws {
    try contents.write(to: url, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes(
      [.posixPermissions: 0o755],
      ofItemAtPath: url.path
    )
  }

  private func withProcessEnvironment<T>(
    _ changes: [String: String?],
    operation: () async throws -> T
  ) async throws -> T {
    let environment = ProcessInfo.processInfo.environment
    let original = Dictionary(
      uniqueKeysWithValues: changes.keys.map { ($0, environment[$0]) }
    )
    for (key, value) in changes {
      if let value {
        setenv(key, value, 1)
      } else {
        unsetenv(key)
      }
    }
    defer {
      for (key, value) in original {
        if let value {
          setenv(key, value, 1)
        } else {
          unsetenv(key)
        }
      }
    }
    return try await operation()
  }
}

private struct StubCommandRunner: QuotaCommandRunning {
  let result: CommandResult

  func run(_ invocation: QuotaAXIInvocation) async throws -> CommandResult {
    result
  }
}
