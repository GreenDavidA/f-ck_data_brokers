# GOALS — what this branch is for

Draft for alignment, 2026-12-27. Sharpen together; this document wins when the
conversation and the code disagree.

## What this is

A personal branch of [gary23w/f-ck_data_brokers](https://github.com/gary23w/f-ck_data_brokers) —
a tool that writes and sends data-removal requests to brokers — plus the macOS
features built on it here. Since 2026-12-27 it lives as a **public fork**,
[GreenDavidA/f-ck_data_brokers](https://github.com/GreenDavidA/f-ck_data_brokers):
the owner's explicit choice — a real fork, name kept, and the branch's history
public by acceptance. It is **never contributed upstream**, and the repo still
holds code only: `state.json`, letters and mail settings are never committed —
public or not. The earlier private copy was renamed `f-ck_data_brokers-archive`
and is now redundant.

Syncing stays conflict-free by policy: **no existing code is changed.**
Everything we add is supplemental — new directories (`macos/`, `docs/`,
`contract/`, …) or additional files in existing directories. The fork's `main`
is never pushed to; it stays pure upstream. The standing exceptions are noted
under Standing constraints.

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

- A GitHub Action (`.github/workflows/package-app.yml`) builds `FDB.app`, runs
  the mapping tests first, and uploads a zip as an artifact (90-day retention).
  Its push trigger is **paused** while GitHub's macOS runner pool is under
  capacity — jobs queue ~15 minutes, then cancel without a runner
  (actions/runner#4833; GitHub plans more capacity in January) — so the
  workflow now runs on demand (`workflow_dispatch`). Re-add the push trigger
  once runs reliably acquire a runner. Install on a laptop: download the
  artifact, unzip, drag to Applications, and open once with right-click > Open
  (the build is ad-hoc signed, so Gatekeeper asks the first time).
- The fork is public, so Actions minutes are free and unlimited — the old
  quota worry is gone. Upstream's six workflow files still sit on the fork's
  `main`, kept there so `main` stays identical to upstream and the Sync-fork
  button never conflicts; `personal` carries only `package-app.yml`. The six
  are not registered on the fork (the Actions API lists only package-app); if
  one ever registers and fires, disable it through the Actions API — a
  repository setting, never a file edit — so `main` stays pure.

## Standing constraints

- **Free mailbox.** No paid Proton Bridge. The chosen mailbox is iCloud via an
  app-specific password (`setup --mail smtp --remember`). Free-account limits are
  assumed everywhere.
- **Private data stays private.** The mirror holds code; the owner's requests,
  letters and Keychain entries stay local. Nothing here is a service.
- **Supplemental-only changes.** Existing code is not changed; additions live
  in new files or directories, so syncing the fork never conflicts. The two
  exceptions already on the branch — `schedule` and `--json` — had to register
  themselves in `cli.py` and `commands.py`; those are the only files a sync can
  conflict in, and rerere remembers their resolutions.

## Where this stands today

| Goal | State |
|---|---|
| Parity floor | All person-facing commands screened; `mcp` and `update-list` are named exceptions above; guarded by the drift check |
| Native scheduling | Done — `schedule` installs a LaunchAgent behind `auto` |
| Notifications | Schedule-run notifications done; event subscriptions parked until the contract layer lands |
| Visibility | Dashboard shows counts and state; deeper views parked until the contract layer lands |
| Interface seam | `contract/commands.json` — generated from the CLI's own source, policed at both ends by the test suites; screens stay hand-designed against it. `Screen.build → Run → Tool` unchanged |
| Packaging Action | Standard steps; on demand (`workflow_dispatch`) while the macOS runner pool is under capacity — push trigger paused |
| Mailbox setup | Pending on the owner: app-specific password → `setup --mail smtp --remember` → `schedule install` |

## Open questions

1. ~~`mcp` and `update-list`~~ — resolved 2026-12-27: named exceptions above.
2. **The contract layer** — resolved 2026-12-28: built and wired. A machine-readable
   specification of each command's control path — inputs (flags, positionals,
   choices, defaults), prompts (order, wording, secret-or-not, skip rules) and
   outputs (structured where the CLI offers `--json`, otherwise how the app
   presents the result) — recorded as an intermediary between CLI and app.
   Screens are then hand-designed *against* the spec: each one we explicitly
   decide to build gets its user flow, its controls and their mapping decided
   on purpose. Drift is then computed on both ends: CLI ↔ spec (checked from
   the tool's own `COMMANDS` table and prompt anchors) and spec ↔ app screens
   (coverage: every input mapped or defaulted, every prompt answered or
   skipped, every output presented or named). Built 2026-12-28:
   `contract/extract.py` generates `contract/commands.json` from the CLI's own source
   (35 commands, 72 inputs, 21 prompt sites, 42 prompts); `docs/app-contract.md`
   records the shape and the control-to-UI mapping. Neither side reads the JSON at
   runtime: `tests/test_contract.py` polices the CLI-to-contract end and
   `ContractTests.swift` the contract-to-screens end. Code generation was considered
   and rejected on feasibility (a generator is a third artifact to keep honest; SPM
   cannot cleanly run a Python step inside `swift build`; the contract's consumers are
   the test suites). Spec home, as proposed: `docs/app-contract.md`.
3. ~~Mirror visibility~~ — resolved 2026-12-27: a real **public fork**,
   GreenDavidA/f-ck_data_brokers, name kept; the owner accepts that the
   branch's history is public. The old private copy was renamed
   f-ck_data_brokers-archive — a redundant backup, deletable on the owner's
   word. The fork's `main` is never pushed to; it stays pure upstream so
   syncing never conflicts, and all work lives on `personal`, supplemental-only.
