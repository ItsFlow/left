import Foundation

public struct QuotaAXIInvocation: Sendable {
  public let executableURL: URL
  public let arguments = ["--provider", "claude,codex,grok", "--json"]

  public init(executableURL: URL) {
    self.executableURL = executableURL
  }
}

public enum QuotaAXIExecutableLocator {
  public static func candidatePaths(
    pathEnvironment: String?
  ) -> [String] {
    let homebrewPaths = [
      "/opt/homebrew/bin/quota-axi",
      "/usr/local/bin/quota-axi",
    ]
    let environmentPaths = (pathEnvironment ?? "")
      .split(separator: ":")
      .map { "\($0)/quota-axi" }
    var seen = Set<String>()
    return (homebrewPaths + environmentPaths).filter {
      seen.insert($0).inserted
    }
  }

  public static func resolve(
    environment: [String: String] = ProcessInfo.processInfo.environment,
    fileManager: FileManager = .default
  ) -> URL? {
    candidatePaths(pathEnvironment: environment["PATH"])
      .first(where: fileManager.isExecutableFile(atPath:))
      .map { URL(fileURLWithPath: $0) }
  }
}

public struct CommandResult: Sendable {
  public let standardOutput: Data
  public let exitCode: Int32

  public init(standardOutput: Data, exitCode: Int32) {
    self.standardOutput = standardOutput
    self.exitCode = exitCode
  }
}

public protocol QuotaCommandRunning: Sendable {
  func run(_ invocation: QuotaAXIInvocation) async throws -> CommandResult
}

public protocol QuotaProviderAdapter: Sendable {
  func fetch() async throws -> QuotaReport
}

public struct FixtureQuotaAdapter: QuotaProviderAdapter {
  private let fileURL: URL

  public init(fileURL: URL) {
    self.fileURL = fileURL
  }

  public func fetch() async throws -> QuotaReport {
    let data = try Data(contentsOf: fileURL)
    return try QuotaReportDecoder.decode(data)
  }
}

public enum QuotaCommandRunnerError: Error, Sendable {
  case outputTooLarge
}

public final class ProcessQuotaCommandRunner:
  QuotaCommandRunning,
  @unchecked Sendable
{
  private let maximumOutputBytes: Int

  public init(maximumOutputBytes: Int = 1_048_576) {
    self.maximumOutputBytes = maximumOutputBytes
  }

  public func run(
    _ invocation: QuotaAXIInvocation
  ) async throws -> CommandResult {
    try await withCheckedThrowingContinuation { continuation in
      DispatchQueue.global(qos: .utility).async { [self] in
        continuation.resume(
          with: Result {
            try runSynchronously(invocation)
          }
        )
      }
    }
  }

  private func runSynchronously(
    _ invocation: QuotaAXIInvocation
  ) throws -> CommandResult {
    let process = Process()
    let output = Pipe()
    process.executableURL = invocation.executableURL
    process.arguments = invocation.arguments
    process.environment = childEnvironment(for: invocation)
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    try process.run()
    let handle = output.fileHandleForReading
    do {
      let data = try readCappedOutput(from: handle)
      process.waitUntilExit()
      return CommandResult(
        standardOutput: data,
        exitCode: process.terminationStatus
      )
    } catch {
      if process.isRunning {
        process.terminate()
      }
      try? handle.close()
      process.waitUntilExit()
      throw error
    }
  }

  /// Reads stdout in bounded chunks and stops at `maximumOutputBytes`.
  /// Buffering to EOF first would let a runaway child fill memory.
  private func readCappedOutput(from handle: FileHandle) throws -> Data {
    var data = Data()
    while true {
      let toRead = min(65_536, maximumOutputBytes - data.count + 1)
      let chunk = try handle.read(upToCount: toRead) ?? Data()
      if chunk.isEmpty {
        return data
      }
      if data.count + chunk.count > maximumOutputBytes {
        throw QuotaCommandRunnerError.outputTooLarge
      }
      data.append(chunk)
    }
  }

  /// Keys copied from the parent process. `HOME` and `PATH` are set below,
  /// not inherited as-is. Tokens, API keys, and the rest of the app
  /// environment stay out of the child.
  private static let inheritedEnvironmentKeys: Set<String> = [
    "LANG",
    "LC_ALL",
    "LC_COLLATE",
    "LC_CTYPE",
    "LC_MESSAGES",
    "LC_MONETARY",
    "LC_NUMERIC",
    "LC_TIME",
    "LOGNAME",
    "TEMP",
    "TMP",
    "TMPDIR",
    "USER",
  ]

  private func childEnvironment(
    for invocation: QuotaAXIInvocation
  ) -> [String: String] {
    let parent = ProcessInfo.processInfo.environment
    var environment: [String: String] = [:]
    for key in Self.inheritedEnvironmentKeys {
      if let value = parent[key], !value.isEmpty {
        environment[key] = value
      }
    }

    let configuredHome = parent["HOME"].flatMap {
      $0.hasPrefix("/") && !$0.isEmpty ? $0 : nil
    }
    let home =
      configuredHome ?? FileManager.default.homeDirectoryForCurrentUser.path
    environment["HOME"] = home

    let inheritedPaths = (parent["PATH"] ?? "")
      .split(separator: ":", omittingEmptySubsequences: true)
      .map(String.init)
    let preferredPaths = [
      invocation.executableURL.deletingLastPathComponent().path,
      "/opt/homebrew/bin",
      "/usr/local/bin",
      URL(fileURLWithPath: home)
        .appendingPathComponent(".local/bin").path,
      "/usr/bin",
      "/bin",
      "/usr/sbin",
      "/sbin",
    ]
    var seen = Set<String>()
    environment["PATH"] = (preferredPaths + inheritedPaths)
      .filter { $0.hasPrefix("/") && seen.insert($0).inserted }
      .joined(separator: ":")
    return environment
  }
}

public enum QuotaAdapterError: Error, Equatable, Sendable {
  case executableNotFound
  case commandFailed
  case invalidResponse
}

public struct QuotaAXIAdapter: QuotaProviderAdapter {
  private let invocation: QuotaAXIInvocation
  private let runner: any QuotaCommandRunning

  public init(
    invocation: QuotaAXIInvocation,
    runner: any QuotaCommandRunning
  ) {
    self.invocation = invocation
    self.runner = runner
  }

  public static func live() throws -> QuotaAXIAdapter {
    guard let executableURL = QuotaAXIExecutableLocator.resolve() else {
      throw QuotaAdapterError.executableNotFound
    }
    return QuotaAXIAdapter(
      invocation: QuotaAXIInvocation(executableURL: executableURL),
      runner: ProcessQuotaCommandRunner()
    )
  }

  public func fetch() async throws -> QuotaReport {
    let result: CommandResult
    do {
      result = try await runner.run(invocation)
    } catch {
      throw QuotaAdapterError.commandFailed
    }
    guard result.exitCode == 0 else {
      throw QuotaAdapterError.commandFailed
    }
    do {
      return try QuotaReportDecoder.decode(result.standardOutput)
    } catch {
      throw QuotaAdapterError.invalidResponse
    }
  }
}
