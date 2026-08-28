import AppKit
import Foundation
import LeftCore

@main
enum LeftMain {
  @MainActor
  static func main() {
    let arguments = Array(CommandLine.arguments.dropFirst())
    if arguments.first == "--render-preview", arguments.count == 3 {
      do {
        try PreviewRenderer.render(
          fixture: URL(fileURLWithPath: arguments[1]),
          output: URL(fileURLWithPath: arguments[2])
        )
        Foundation.exit(EXIT_SUCCESS)
      } catch {
        Foundation.exit(EXIT_FAILURE)
      }
    }
    if arguments.first == "--render-status", arguments.count == 3 {
      do {
        try PreviewRenderer.renderStatus(
          fixture: URL(fileURLWithPath: arguments[1]),
          output: URL(fileURLWithPath: arguments[2])
        )
        Foundation.exit(EXIT_SUCCESS)
      } catch {
        Foundation.exit(EXIT_FAILURE)
      }
    }
    if arguments.first == "--render-iconset", arguments.count == 2 {
      do {
        try IconRenderer.renderIconset(
          to: URL(fileURLWithPath: arguments[1])
        )
        Foundation.exit(EXIT_SUCCESS)
      } catch {
        Foundation.exit(EXIT_FAILURE)
      }
    }

    let adapter: (any QuotaProviderAdapter)?
    if arguments.first == "--fixture", arguments.count == 2 {
      adapter = FixtureQuotaAdapter(
        fileURL: URL(fileURLWithPath: arguments[1])
      )
    } else {
      adapter = try? QuotaAXIAdapter.live()
    }

    let application = NSApplication.shared
    let delegate = AppDelegate(adapter: adapter)
    application.delegate = delegate
    application.run()
  }
}
