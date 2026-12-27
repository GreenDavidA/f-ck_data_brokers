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

1. **Parity floor.** The app does, at minimum, everything the CLI can do. Every
   command has a screen (today: all but `mcp` and `update-list` — see Open
   questions). A new command upstream earns a screen, and the drift check fails
   loudly until it has one.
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
| Parity floor | All commands screened except `mcp`, `update-list`; guarded by the drift check |
| Native scheduling | Done — `schedule` installs a LaunchAgent behind `auto` |
| Notifications | Done — UserNotifications on run results (basic) |
| Visibility | Dashboard shows counts and state; deeper effort history not built yet |
| Interface seam | `Screen.build → Run → Tool` + `Records` decoder; views mostly render-only |
| Packaging Action | Added with this document; first run pending |
| Mailbox setup | Pending on the owner: app-specific password → `setup --mail smtp --remember` → `schedule install` |

## Open questions

1. **`mcp` and `update-list`:** excluded from screens as "not daily actions."
   Does the parity floor mean they get screens too, or do they stay excluded
   permanently?
2. **Visibility depth:** how far should "total effort" go — a per-broker timeline,
   sent/answered/chased statistics, a progress-over-time view?
3. **Notification scope:** which events should notify beyond schedule runs —
   letters ready, a reply arrived, a form asking for more?
4. **Seam formalization:** is the current `Run`/argv mapping enough, or should the
   interaction become a formal protocol layer (e.g. a `ToolRunning` protocol the
   screens depend on) before the next round of screens?
