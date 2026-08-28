import AppKit
import Combine
import LeftCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private let store: UsageStore
  private let statusItem = NSStatusBar.system.statusItem(
    withLength: NSStatusItem.variableLength
  )
  private let popover = NSPopover()
  private var subscriptions = Set<AnyCancellable>()
  private var refreshTimer: Timer?

  init(adapter: (any QuotaProviderAdapter)?) {
    store = UsageStore(adapter: adapter)
    super.init()
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.setActivationPolicy(.accessory)
    retireOtherInstances()
    configureStatusItem()
    configurePopover()
    observeStore()
    refreshTimer = Timer.scheduledTimer(
      withTimeInterval: 300,
      repeats: true
    ) { [weak self] _ in
      Task { @MainActor in
        await self?.store.refresh()
      }
    }
    Task {
      await store.refresh()
    }
  }

  func applicationWillTerminate(_ notification: Notification) {
    refreshTimer?.invalidate()
  }

  /// The rename means a `UsageBar.app` and a `Left.app` can sit side by side
  /// with the same bundle identifier, and macOS is happy to run both. Two
  /// status items reading the same allowance is confusing and doubles the
  /// provider polling, so a launching instance retires the others.
  private func retireOtherInstances() {
    // Only a real bundle claims the identifier. A bare `swift run` has no
    // bundle identifier and must not be able to terminate the installed app.
    guard let identifier = Bundle.main.bundleIdentifier else {
      return
    }
    let current = NSRunningApplication.current
    for application in NSRunningApplication.runningApplications(
      withBundleIdentifier: identifier
    ) where application.processIdentifier != current.processIdentifier {
      application.terminate()
    }
  }

  private func configureStatusItem() {
    guard let button = statusItem.button else {
      return
    }
    // The whole readout is one template image: glyphs and digits alike live in
    // its alpha channel, so macOS owns the light, dark, and highlighted
    // appearances instead of the app guessing at them.
    button.imagePosition = .imageOnly
    button.title = ""
    button.target = self
    button.action = #selector(togglePopover)
    button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    apply(entries: store.statusEntries)
  }

  private func configurePopover() {
    popover.behavior = .transient
    popover.animates = true
    popover.appearance = NSAppearance(named: .darkAqua)
    popover.contentViewController = NSHostingController(
      rootView: UsagePopoverView(
        store: store,
        quit: { NSApp.terminate(nil) }
      )
    )
    resizePopover()
  }

  private func observeStore() {
    store.$statusEntries
      .receive(on: RunLoop.main)
      .sink { [weak self] entries in
        self?.apply(entries: entries)
      }
      .store(in: &subscriptions)

    // A provider gaining or losing a window changes how tall the surface is,
    // so the popover is resized from the same arithmetic the view uses.
    store.$presentation
      .combineLatest(store.$globalError)
      .receive(on: RunLoop.main)
      .sink { [weak self] _, _ in
        self?.resizePopover()
      }
      .store(in: &subscriptions)
  }

  private func apply(entries: [MenuBarStatus.Entry]) {
    guard let button = statusItem.button else {
      return
    }
    let label = MenuBarStatus.accessibilityLabel(for: entries)
    button.image = MenuBarStatus.image(for: entries)
    // The readout is drawn, so assistive technology has nothing to read from
    // the image itself. This is the only spoken version of the status.
    button.setAccessibilityLabel(label)
    button.toolTip = "\(AppIdentity.name) — \(label)"
  }

  private func resizePopover() {
    popover.contentSize = NSSize(
      width: PopoverLayout.width,
      height: PopoverLayout.surfaceHeight(
        for: store.presentation,
        showsGlobalBanner: store.globalError != nil
      )
    )
  }

  @objc private func togglePopover() {
    if popover.isShown {
      popover.performClose(nil)
      return
    }
    guard let button = statusItem.button else {
      return
    }
    resizePopover()
    popover.show(
      relativeTo: button.bounds,
      of: button,
      preferredEdge: .minY
    )
    popover.contentViewController?.view.window?.makeKey()
    Task {
      await store.refresh()
    }
  }
}
