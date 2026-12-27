# FDB.app — a Mac window over the CLI

A SwiftUI app for the `personal` branch of f-ck_data_brokers. It follows one rule: **the tool's own commands are
the workflow.** The app never reimplements anything — it runs the same commands a person types, and reads the same
files the CLI keeps. If the app and the terminal ever disagree, the terminal is right.

## How a screen works

Every command in the tool has a screen (below). A screen is a small set of curated fields plus one closure that
turns their values into the exact `argv` — and, for interactive commands, the exact stdin answers — a person would
type at a terminal. The tool reads piped input with plain `input()`, so an answer on a line *is* an answer,
including for password prompts (which are never echoed to the Log).

The app knows two things from `state.json` that change which prompts a command asks, and pipes answers accordingly:

- whether the one-time **letters warning** has been answered yet (`letters_warning_accepted`, or any non-regional
  letter already sent) — the Write Letters screen only pipes a `y`/`n` answer while the tool would still ask;
- whether a **profile** exists yet — the regional batch (`optout-all`) only asks "where do you live" without one.

Dashboards read `state.json` directly (defensively); every action is a CLI subprocess. The app has no write path
to the records — the only thing it persists is its own settings (UserDefaults).

## The screens

**You & Mail**
| Screen | Command | Notes |
|---|---|---|
| Your details | `setup` | The interview as fields; `-` clears, blank keeps. Place takes a key like `california`. |
| Mailbox | `setup --mail …` | SMTP/IMAP host, security, users, CA; Remember → Keychain (what schedules use); graph/gmail pipe the client ID, then sign-in finishes in a browser. iCloud: app-specific password from appleid.apple.com. |
| SimpleLogin aliases | `setup --simplelogin …` | auto / a specific ID / off |
| Letter language | `setup --language …` | en / de |
| + tagging | `tagging` | blank shows the current setting |
| Work contacts | `business` | blank shows the current setting |
| Registry brokers only | `registered` | blank shows the current setting |
| Leak check | `password` | secret field; blank skips |
| Update check | `update` | changes nothing |

**Broker list**
| Screen | Command |
|---|---|
| Download the list | `brokers` |
| Add a broker by hand | `add` |
| Find brokers | `find` (name, type, registry, opt-out way) |
| Types of company | `types` |
| Correct a broker | `fix` (email, page, undo) |
| App platforms | `apps` (view / off / on) |
| Phone company | `telecom` (carrier, number, drop) |
| Skip brokers | `skip` (text or ref, undo) |

**Letters & sending**
| Screen | Command | Notes |
|---|---|---|
| Write letters | `letters` | limit, type, match, registry, everything, own phone (HK/TW), and the one-time warning answered inline |
| Forms | `forms` | brokers without email; limit 0 shows waiting forms |
| Review & send a regional batch | `optout-all` | preview / everyone, plus an answers box for its review questions (S / D / cancel) |
| Blank opt-out template | `optout` | region, language, kind; template appears in the Log to copy |
| Record sent by hand | `sent` | refs, `all`, or `REF:LABEL` |
| Browser or device control | `control` | |
| Chase the late ones | `chase` | reminders and complaint routes |
| Send what is waiting | `send` | `--json` for summary + notifications |
| The whole routine | `auto` | `--json`; notifies on replies/refusals |

**Replies**
| Screen | Command | Notes |
|---|---|---|
| Check inbox | `inbox` | `--json`; notifies on new replies |
| Answer a reply | `reply` | paste until a lone dot, or give a file; supplies the reference if the reply lacks it |
| Carry on without ID | `noid` | |
| A form went wrong | `formproblem` | broken / details / retry |
| Check a form's fields | `checkform` | |
| Teach a misread | `teach` | |
| Share your rules | `share` | |

**See where things stand**
| Screen | Command |
|---|---|
| Every request on one line | `list` (filter, page, hide, html, note the broker's number) |
| Status | `status` (raw answer, JSON or words) |
| More privacy steps | `more` |

**Routines** — the Schedule panel installs, shows, runs now and removes the LaunchAgent through `schedule`.
**Overview** — the Dashboard (reads `state.json` every 5 seconds) and the Log (every run, as typed).

Deliberately absent: `mcp` (a server for your AI, not a daily action) and `update-list` (the list maintainer's
tool). Everything else has a screen.

## Build and run

Needs the Xcode command-line tools (or Xcode). From this folder:

```
./build.sh        # builds and bundles build/FDB.app, signed ad-hoc
open build/FDB.app
```

Or during development: `swift run` (window only, no bundle).

There is no `.xcodeproj`: the Swift package is the source of truth, and `build.sh` assembles the bundle around it,
so nothing here fights with upstream merges.

## Keeping the screens honest across upstream merges

Two automated checks, run after every merge from upstream:

```
python3 -m unittest tests.test_macos_screens   # from the repository folder
cd macos && swift test
```

The Python check (`tests/test_macos_screens.py`) reads the app's mapping out of the Swift sources and
compares it with the tool's own `COMMANDS` table: every command must have a screen (except `mcp` and
`update-list`), no screen may run a command the CLI does not have, and the prompt order and wording of
the commands the app pipes answers into are pinned — `do_setup`'s field order, the letters warning and
phone prompts, the reply paste's dot, the regional batch's questions, the mail settings and OAuth
questions, telecom and the leak check. A merge that reorders, renames or removes any of them fails the
test, and the failure names the screen whose `build` closure must change.

The Swift tests (`macos/Tests/FDBAppTests/MappingTests.swift`) assert the mapping's side: the letters
warning is piped only while the tool would ask it, the reply paste ends with the lone dot, the profile
interview omits the reply-only answer without a second address, each mail provider gets exactly the
answers it asks for, telecom's number is piped only when the tool would ask, and every screen builds a
real command. Together the two ends cannot drift silently.

If a check fails, the fix is in the mapping, not the tool: update the screen's fields or `build`
closure in `macos/Sources/FDBApp/Screens*.swift` (and the matching anchor in the Python test) to match
what the merged CLI now does.

The `state.json` decoder in `Records.swift` is the third line of defence: it reads only what a dashboard
needs, so an upstream rename of a record field degrades to "records cannot be read" on the Dashboard,
never to a crash or a wrong number.

## What is NOT here

No mail logic, no letter writing, no state editing — all of that stays in the Python CLI, where the tests are.
