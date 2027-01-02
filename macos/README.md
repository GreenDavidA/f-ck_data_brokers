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

The app targets macOS 14+ (one binary for 14–27; Liquid Glass and other 26+/27-only APIs are gated with
`#available`, and standard controls adopt the system glass automatically on 26+). Layout uses native chrome —
`NavigationSplitView` with a `.sidebar` list, `navigationTitle`s, toolbars, and `ContentUnavailableView` empty
states — rather than hand-drawn cards. The design layer is deliberately small (`Design.swift`): the banner's
green as the window tint, one SF Symbol per screen (`ScreenIcon`), system fonts and colors, and a single
hand-built Liquid Glass cluster (the dashboard quick actions, 26+ only, bordered-prominent below). Glass
never goes on scrollable content; standard controls carry it on 26+.

Dashboards read `state.json` directly (defensively); every action is a CLI subprocess. The app has no write path
to the records — it persists only its own settings (UserDefaults), walkthrough skip stamps (UserDefaults),
and its own run log `fdb-app.log` beside `auto.log` (timestamped, capped at 5,000 lines, mode `0o600`,
secret field values redacted; mirrored to `os.log`).

## The screens

First launch (no `state.json` yet) opens the first-run agent splash — the CLI's 36-frame animation,
ported from `intro.py` (`Agent.swift`/`AgentData.swift`) — then the walkthrough instead of the sidebar.
The splash plays once per install (app-side `introSeen` stamp, tap/key skips it, static frame under
reduced motion). The walkthrough itself: Your details, Mailbox (optional), First letters,
Review first set of letters, Send — the broker list downloads itself once the details are saved,
Done from raw `state.json` / `mail.json` facts (the review stamp is app-side), Next on an
unfinished step records an app-side skip. Re-entry is the Dashboard's "Continue setup"
banner and Settings → "Run setup again".

The sidebar follows the CLI menu's page names, in journey order. All 35 screens (33 commands; `setup` is
four screens), in `Navigation.swift`:

**Get started** — Your details (`setup`; place is a picker over the embedded `laws.PLACES` keys),
Mailbox (`setup --mail …`; refuses before a profile, `clear` excepted; Remember → Keychain),
Download the list (`brokers`), Write letters (`letters`; one-time warning answered inline),
Review drafts (a view, not a command: a native list + detail over the waiting `.eml` drafts
in `state.json`, with Open in my mail app / Open in Gmail, copy buttons, and per-letter
"I sent this one" piping `sent`; plain empty state until the first run), Send what is waiting (`send`; the warning shows as a banner only),
Record sent by hand (`sent`), Review & send a regional batch (`optout-all`; answers box starts empty).

**Manage requests** — Check inbox (`inbox`), Answer a reply (`reply`; paste until a lone dot, or a file),
Forms for brokers without email (`forms`), Chase the late ones (`chase`), A form went wrong
(`formproblem`), Check a form's fields (`checkform`), Carry on without ID (`noid`), The whole routine
(`auto`).

**More tools › Your setup** — SimpleLogin aliases, Letter language, Work contacts, Registry brokers
only, Leak check, Update check. **› Broker tools** — Add a broker by hand, Find brokers, Types of
company, Correct a broker, Skip brokers, Phone company, App platforms, Browser or device control.
**› Letter helpers** — Blank opt-out template. **› See & share** — Status, Teach a misread, Share your
rules, Every request on one line, More privacy steps.

**This Mac** — Schedule (written by the app itself: it builds the LaunchAgent plist and drives
`launchctl`; raw plist "Current" card, DatePicker, `--limit` 0–200 always passed) and Log (two sections:
app-driven runs from `fdb-app.log`, scheduled runs as a raw, never-parsed tail of `auto.log`).

**Dashboard** — reads `state.json` every 5 seconds: topline state-phrase chips and stance chips, an
action stack of widgets over raw facts (warning gate, held addresses, set-aside replies, chase, send
queue, forms, bounced, scheduling and mailbox gaps, no list), quick actions running bare
`auto` / `inbox` (the latter once `mail.json` exists), the "All quiet" line only when the
stack is empty and a plist exists, and the CLI's footer note. Decoder counts mirror
`tracker.waiting_for_reply` / `records.forms_waiting` / `tracker.request_states`; `regions.allowed`
is not re-derived — a documented limitation.

Deliberately absent: `mcp` (a server for your AI, not a daily action) and `update-list` (the list maintainer's
tool). Everything else has a screen.

## Build and run

Needs the Xcode command-line tools (or Xcode). From this folder:

```
./build.sh        # builds and bundles build/FDB.app, signed ad-hoc, with the tool in
                  # Contents/Resources/fdb/ so it runs without a checkout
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

## Testing and injection

The package is Swift 6 (tools 6.0, strict concurrency: `Screen`/`Field`/`Run`/`Facts` are `Sendable`).
There is no DI container: injection is by constructor at the two external boundaries only — `Tool`
takes an executor closure (defaulting to the real `Process` runner) and `Records` takes a
`StateFileLoading` loader. `Config` has a test init that sets explicit values without touching
`UserDefaults`. Views keep taking the concrete `Tool`/`Records`; decisions that used to live in
views are pure types (`ProfilePages`, `MailboxPages`, `LaunchGate`, `FormSeed`, `Walkthrough`),
tested directly.

Pure-decision suites run on Swift Testing (`@Suite`/`@Test`, parameterized where the cases are
tables); suites that touch `Config`, files or the executor stay on XCTest. Never mix the two in
one file: a failing `XCTAssert*` inside a `@Test` (or `#expect` inside an `XCTestCase`) silently
passes. `scripts/check-drift.py` check 5 polices that separation.

Three layers cover the CLI boundary, each isolated from the next:
`MappingTests` pins what a screen *would* pipe; `ToolTests` pins the executor seam (fake
executor, no subprocess); `LiveCLITests` pipes `Screen.build` output through the real CLI into a
throwaway `FDB_HOME` and asserts what the tool actually saved, seeding `me-` brokers so the
list is treated as current and never downloaded. Mail traffic goes to stand-in SMTP/IMAP
servers (`Tests/FDBAppTests/Fixtures/mock_mail.py`, implicit TLS via `FDB_MAIL_CA_FILE`) —
never a real mailbox, never `--remember`. UI behaviour
is tested with ViewInspector (test-only dependency, never linked into the app): `ViewTests`
renders `FieldControl`/`LetterLimitControl`/`ScreenView` against a fake executor and drives them
by `.accessibilityIdentifier` (`field.<id>`, `screen.run`/`next`/`back`, `letter-limit`).
There is still no black-box driver (XCUITest/Appium): that needs a UI test target or a
permission-granted host, and is a separate decision from these layers.

## What is NOT here

No mail logic, no letter writing, no state editing — all of that stays in the Python CLI, where the tests are.
