# GOALS — what this branch is for

Draft for alignment, 2026-12-27. Sharpen together; this document wins when the
conversation and the code disagree.

## What this is

A private, personal branch of [gary23w/f-ck_data_brokers](https://github.com/gary23w/f-ck_data_brokers) —
a tool that writes and sends data-removal requests to brokers — plus the macOS
features built on it here. It is mirrored to
[GreenDavidA/f-ck_data_brokers](https://github.com/GreenDavidA/f-ck_data_brokers)
and **never contributed upstream**. The repo holds code only: `state.json`,
letters and mail settings never leave the machine.

The mirror is a **copy, not a fork, on purpose**: GitHub keeps every fork of a
public repository public, and a fork would publish this branch's personal
commits — the app, the schedule, every experiment. A copy plus an `upstream`
remote gives the same refresh path (`git fetch upstream && git merge upstream/main`)
with nothing exposed. What a copy forgoes — the "forked from" link, the
Sync-fork button, one-click PRs to upstream — is exactly what this branch
never wants.

## The app is a first-class surface

The Mac app is not a thin wrapper to be grudgingly maintained. It is the primary
way a person works with this tool, and it is held to four bars:

1. **Parity floor.** The app does, at minimum, every command a person performs
   as part of exercising their rights. Every such command has a screen; a new
   command upstream earns a screen, and the drift check fails loudly until it
   has one. Named exceptions, each recorded with its reason:
   - `mcp` — runs the tool as a server for an AI client; its user is not a
     person at a window. If AI-driven operation is ever wanted, it earns a
     settings info panel (the config snippet to paste into the AI client),
     not a screen.
   - `update-list` — the list maintainer's tool for rewriting the bundled
     broker registry from downloaded CSVs; users receive updated lists by
     syncing from upstream, never by running this.
2. **Native where logical.** Where macOS can do better than a terminal, the app
   does: background scheduling (a LaunchAgent behind `schedule`, not a cron
   script), notifications, native windows over pipe-driven prompts. Native
   features layer on top of the tool's semantics — they never change what the
   tool means to do.
3. **Visibility.** The app shows the whole picture of a person's total effort
   towards removal: current state, what is waiting, what was answered, what is
   running on schedule. A screen a person opens should answer "where do I stand?"
   without running a command.
4. **The terminal stays the reference.** Functionality is defined by the CLI's
   own behavior, not reinvented in Swift. The app may exceed the CLI with native
   features, but it may not fork the tool's meaning — that is what keeps
   upstream refreshes cheap.

**Parked (2026-12-27):** deeper dashboard visibility and subscribable event
notifications are deferred — there are more fundamental issues to solve first
(see Open questions). The goals stand; the work waits for the contract layer.

## How the app is built

- **Loose coupling through interfaces.** The UI talks to the tool through a small
  seam: each screen declares fields and a `build` closure producing a `Run`
  (argv + piped stdin), a runner executes it, and a decoder reads `state.json`
  back. A change in the CLI's prompts or flags should require editing the mapping
  layer and its anchors — never a refactor of views.
- **Core logic out of the UI.** SwiftUI views render; logic lives in types and
  engine files (`Form.swift`, `Records.swift`, `Tool.swift`), where Swift apps
  keep it.
- **Parity is guarded, not hoped for.** Two automated checks pin both ends of the
  contract: `tests/test_macos_screens.py` (command coverage + prompt-order
  anchors, read out of the Swift sources) and `macos/Tests/FDBAppTests` (what each
  screen actually pipes and when). They run after every upstream merge; a failure
  names the screen to fix.

## Distribution

No App Store — the $99 developer account is not part of this. Instead:

- A GitHub Action (`.github/workflows/package-app.yml`) builds `FDB.app` on every
  push to `personal`, runs the mapping tests first, and uploads a zip as an
  artifact (90-day retention). Install on a laptop: download the artifact, unzip,
  drag to Applications, and open once with right-click > Open (the build is
  ad-hoc signed, so Gatekeeper asks the first time).
- This workflow is the **only** Actions workflow on the private mirror.
  Upstream's six were removed from both branches so their hourly jobs cannot fire
  here and spend the monthly macOS minutes (macOS runner time counts 10×).
  Merging upstream may re-add them; keep them removed — rerere remembers.

## Standing constraints

- **Free mailbox.** No paid Proton Bridge. The chosen mailbox is iCloud via an
  app-specific password (`setup --mail smtp --remember`). Free-account limits are
  assumed everywhere.
- **Private data stays private.** The mirror holds code; the owner's requests,
  letters and Keychain entries stay local. Nothing here is a service.
- **New features in new files.** Upstream-owned files change only when removing
  our own additions or when a merge requires it, keeping refreshes clean.

## Where this stands today

| Goal | State |
|---|---|
| Parity floor | All person-facing commands screened; `mcp` and `update-list` are named exceptions above; guarded by the drift check |
| Native scheduling | Done — `schedule` installs a LaunchAgent behind `auto` |
| Notifications | Schedule-run notifications done; event subscriptions parked until the contract layer lands |
| Visibility | Dashboard shows counts and state; deeper views parked until the contract layer lands |
| Interface seam | `Screen.build → Run → Tool` + `Records` decoder; views mostly render-only. The contract spec below is the proposed formalization |
| Packaging Action | Added; standard steps; first run pending on enabling Actions |
| Mailbox setup | Pending on the owner: app-specific password → `setup --mail smtp --remember` → `schedule install` |

## Open questions

1. ~~`mcp` and `update-list`~~ — resolved 2026-12-27: named exceptions above.
2. **The contract layer (the current fundamental work).** A machine-readable
   specification of each command's control path — inputs (flags, positionals,
   choices, defaults), prompts (order, wording, secret-or-not, skip rules) and
   outputs (structured where the CLI offers `--json`, otherwise how the app
   presents the result) — recorded as an intermediary between CLI and app.
   Screens are then hand-designed *against* the spec: each one we explicitly
   decide to build gets its user flow, its controls and their mapping decided
   on purpose. Drift is then computed on both ends: CLI ↔ spec (checked from
   the tool's own `COMMANDS` table and prompt anchors) and spec ↔ app screens
   (coverage: every input mapped or defaulted, every prompt answered or
   skipped, every output presented or named). Pending decisions: spec format
   and home; how much is generated versus hand-written; output presentation
   policy. Proposed home for the design: `docs/app-contract.md`.
3. **Mirror visibility.** Private copy (today) versus a real public fork. A
   fork of a public repository cannot be private; the owner said privacy was
   never the intent, so this is an explicit choice to make, not a default.
   Affects: what is public, the fork's Sync/PR affordances, and how the
   packaging workflow and the upstream-workflow purge carry over.
