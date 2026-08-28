import Foundation
import LeftCore

@MainActor
final class UsageStore: ObservableObject {
  enum GlobalError {
    case quotaAXINotFound
    case refreshFailed

    var title: String {
      switch self {
      case .quotaAXINotFound:
        "quota-axi not found"
      case .refreshFailed:
        "Refresh failed"
      }
    }

    var message: String {
      switch self {
      case .quotaAXINotFound:
        "Install quota-axi, then refresh."
      case .refreshFailed:
        "Existing values may be stale."
      }
    }
  }

  @Published private(set) var presentation: UsagePresentation?
  @Published private(set) var isRefreshing = false
  @Published private(set) var globalError: GlobalError?
  /// What the status item draws. Derived here rather than in the delegate so
  /// the menu bar and the overlay always describe the same report.
  @Published private(set) var statusEntries: [MenuBarStatus.Entry] = []
  @Published private(set) var lastSuccessfulRefresh: Date?

  private let adapter: (any QuotaProviderAdapter)?

  init(adapter: (any QuotaProviderAdapter)?) {
    self.adapter = adapter
    if adapter == nil {
      globalError = .quotaAXINotFound
    }
  }

  func refresh() async {
    guard !isRefreshing else {
      return
    }
    guard let adapter else {
      globalError = .quotaAXINotFound
      return
    }
    isRefreshing = true
    defer { isRefreshing = false }
    do {
      let report = try await adapter.fetch()
      let next = UsagePresentation(report: report)
      presentation = next
      globalError = nil
      lastSuccessfulRefresh = Date()
      statusEntries = MenuBarStatus.entries(for: next)
    } catch {
      globalError = .refreshFailed
      // The numbers we still hold are the previous report's, so they are
      // restated as the last known reading rather than left looking live.
      statusEntries = MenuBarStatus.entries(
        for: presentation,
        refreshFailed: true
      )
    }
  }
}
