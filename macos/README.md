# FDB.app — a Mac window over the CLI

A SwiftUI app for the `personal` branch of f-ck_data_brokers. It follows one rule: **the tool's own commands are
the workflow.** The app never reimplements anything — it runs the same commands a person types, and reads the same
files the CLI keeps.

## What it does

- **Dashboard** — decodes `state.json` directly (defensively): request counts by state, overdue, answers queued,
  notices kept for you, and whether `+` tagging is on. Read-only; it changes nothing by itself.
- **Actions** — buttons for `letters`, `send`, `inbox --json` and `auto --json`. Results come back as the CLI's
  own JSON (or its words, on failure) and are shown in the Log tab. The letters warning is answered by a checkbox
  that types your "yes" — nothing more.
- **Schedule** — installs, shows, runs now and removes the LaunchAgent through the `schedule` command. The
  scheduled runs happen whether or not the app is open.
- **Notifications** — a macOS notification when a run finds new replies, something was refused, or a scheduled
  run needs you.
- **Settings** — the repository folder, the Python to run it with, and `FDB_HOME`. These must match what the CLI
  and the schedule use, or the app shows a different world than the tool lives in.

## Build and run

Needs the Xcode command-line tools (or Xcode). From this folder:

```
./build.sh        # builds and bundles build/FDB.app, signed ad-hoc
open build/FDB.app
```

Or during development: `swift run` (window only, no bundle).

There is no `.xcodeproj`: the Swift package is the source of truth, and `build.sh` assembles the bundle around it,
so nothing here fights with upstream merges.

## What is NOT here

No mail logic, no letter writing, no state editing — all of that stays in the Python CLI, where the tests are.
If the app and the terminal ever disagree, the terminal is right.
