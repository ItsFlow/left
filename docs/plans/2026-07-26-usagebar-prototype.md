# UsageBar Prototype Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Build an installable macOS menu-bar app that displays Claude Code and ChatGPT/Codex subscription windows from `quota-axi`.

**Architecture:** A Swift package separates normalized quota parsing and display state from a `QuotaProviderAdapter` protocol. The production adapter runs a fixed, secret-free `quota-axi` command; a fixture adapter drives tests, demo mode, and visual evidence. An AppKit status item hosts a compact SwiftUI dropdown.

**Tech Stack:** Swift 6, Swift Package Manager, AppKit, SwiftUI, XCTest, shell packaging scripts.

---

### Task 1: Define normalized quota parsing

**Files:**

- Create: `Package.swift`
- Create: `Sources/UsageBarCore/QuotaModels.swift`
- Create: `Tests/UsageBarCoreTests/QuotaModelsTests.swift`
- Create: `Fixtures/demo-quota.json`

**Steps:**

1. Add one decoder test for fresh Claude and Codex windows.
2. Run `swift test --filter QuotaModelsTests` and confirm it fails because the models are missing.
3. Add the smallest `Codable` report, provider, window, and state models.
4. Run the filtered test and confirm it passes.
5. Add failing tests for stale, auth-required, and unknown-field input one at a time; implement only the required parsing after each failure.

### Task 2: Derive safe display state

**Files:**

- Create: `Sources/UsageBarCore/UsagePresentation.swift`
- Create: `Tests/UsageBarCoreTests/UsagePresentationTests.swift`

**Steps:**

1. Add a failing test for the compact worst-window summary.
2. Implement the summary for fresh providers.
3. Add failing tests for stale, authentication-error, unavailable, and missing-provider summaries.
4. Implement explicit state badges and safe error copy.
5. Add and pass tests for reset countdown formatting and model-window grouping.

### Task 3: Add modular adapters

**Files:**

- Create: `Sources/UsageBarCore/QuotaProviderAdapter.swift`
- Create: `Sources/UsageBarCore/QuotaAXIAdapter.swift`
- Create: `Tests/UsageBarCoreTests/QuotaAXIAdapterTests.swift`

**Steps:**

1. Add a failing test that asserts the fixed command contains no credential values and omits `--full`.
2. Implement executable discovery and the fixed `claude,codex` JSON invocation.
3. Add a failing test for nonzero exit and malformed JSON.
4. Implement bounded, sanitized adapter errors without returning command output.
5. Add a fixture adapter for deterministic local use.

### Task 4: Build the menu-bar UI

**Files:**

- Create: `Sources/UsageBar/UsageStore.swift`
- Create: `Sources/UsageBar/UsagePopoverView.swift`
- Create: `Sources/UsageBar/AppDelegate.swift`
- Create: `Sources/UsageBar/main.swift`

**Steps:**

1. Build a store that refreshes on launch, on a five-minute timer, and on the refresh button.
2. Build a compact status-item title from the presentation model.
3. Build a dropdown with provider state, every window, remaining percentage, reset time, last refresh, and explicit repair guidance.
4. Add demo mode that reads only the repository fixture.
5. Add preview rendering from the same dropdown view.

### Task 5: Package and document

**Files:**

- Create: `scripts/install.sh`
- Create: `scripts/verify.sh`
- Create: `README.md`
- Create: `docs/demo.png`
- Create or update: `AGENTS.md`

**Steps:**

1. Write a deterministic installer that checks macOS, Swift, and `quota-axi`, builds release mode, creates a menu-only `.app`, ad-hoc signs it, and copies it to an explicit destination.
2. Add a verification script for formatting, tests, release build, secret-pattern checks, installer dry-run, and preview generation.
3. Render `docs/demo.png` from `Fixtures/demo-quota.json`.
4. Refresh project agent notes (`AGENTS.md`) and keep commands and architecture pointers concise.
5. Run fresh verification, inspect the preview, audit the diff, rebase if needed, and commit the finished branch.
