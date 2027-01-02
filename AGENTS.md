# AGENTS.md

Working rules and technical context for coding agents in this repository.
`GOALS.md` is the alignment document and **wins when the two disagree**.

## Project overview

- **The tool** (`src/fuck_data_brokers/`): writes and sends data-removal
  requests to data brokers. Pure Python (>= 3.8), **zero runtime dependencies**,
  entry script `fuck_data_brokers.py`; no arguments opens its paged menu.
- **This branch**: a personal fork carrying, *in addition*, a macOS SwiftUI app
  (`macos/`) and a contract layer (`contract/`). The app is the primary way a
  person works with the tool — see the four bars in `GOALS.md` (parity floor,
  native where logical, visibility, terminal-is-the-reference).
- **Architecture**: the app runs CLI commands as subprocesses and reads the
  tool's records **read-only**. `contract/commands.json` is generated from the
  CLI's own source and policed at both ends by test suites; nothing reads it at
  runtime — it is a tested artifact between CLI and app, not a dependency.

## Repository layout

| Path | What it is |
|---|---|
| `src/fuck_data_brokers/` | the tool — upstream code; never modified (see guardrails) |
| `fuck_data_brokers.py` | entry script |
| `tests/` | unittest suite mirroring CLI behavior, incl. the contract and screen-coverage checks |
| `contract/` | `extract.py` + generated `commands.json` |
| `macos/` | the Swift app: SPM package (`Sources/FDBApp`, `Tests/FDBAppTests`; tools 6.0, macOS 14+, no runtime dependencies — ViewInspector is test-target only) + `build.sh` |
| `docs/` | `app-contract.md`, `upstream-contributions.md`, decision records |
| `GOALS.md` | goals, constraints, current state — wins over this file |
| `policy.md`, `SECURITY.md` | upstream's project policies; read before any second-track work |

## Setup

- **CLI**: nothing to install — run from the checkout. (`pyproject.toml`
  supports packaging; `requires-python >= 3.8`.)
- **App**: macOS 14+ and a Swift toolchain (Xcode or Command Line Tools). No
  packages to fetch.
- **Records home**: the tool's data lives under `FDB_HOME` (the app's
  `Config.fdbHome`). **Sandbox every experiment** — never point one at real
  records:

  ```bash
  FDB_HOME="$(mktemp -d)" python3 fuck_data_brokers.py status
  ```

## Running the tool

```bash
python3 fuck_data_brokers.py              # the paged menu (no arguments)
python3 fuck_data_brokers.py status       # one command
python3 fuck_data_brokers.py auto --send --inbox   # the whole routine
```

Scheduling is macOS-only and lives in the app: its Schedule screen builds
the LaunchAgent plist itself and drives `launchctl`. Its output goes to
`auto.log` beside the records.

## Branch topology and sync

- `main` — pure upstream. Never committed to, never pushed.
- `personal` — all work happens here; pushed to `origin`
  (`GreenDavidA/f-ck_data_brokers`, a public fork), `personal` branch only.
- `upstream` — gary23w's repo, fetch-only.
- Sync ritual: Sync-fork the fork's `main` on GitHub, fetch `origin`, merge
  `origin/main` into `personal`. `personal` is never pushed to the fork's
  `main`. With no upstream files modified, a sync should merge cleanly;
  any conflict means a personal-only file was touched upstream — stop and
  ask before resolving it.

## Testing

```bash
python3 -m unittest                          # full Python suite, from the repo root (~600 tests)
python3 -m unittest tests.test_contract -v   # one suite — tests/ is a package
cd macos && swift test                       # Swift: screen mapping + contract↔screens
python3 contract/extract.py                  # regenerate the contract after ANY CLI change,
                                             # then re-run both suites above
```

What each guard covers:

- `tests/test_contract.py` — CLI ↔ contract (every command's inputs/prompts).
- `tests/test_macos_screens.py` — command coverage + prompt-order anchors read
  out of the Swift sources.
- `macos/Tests/FDBAppTests` — what each screen actually pipes (`ContractTests.swift`
  polices contract ↔ screens; the mapping tests pin argv/stdin).

A failure **names the screen or command to fix**; fix the mapping, never the
test. After every upstream merge, run all three commands — the merge re-check
ritual is in `macos/README.md`.

### Testing and injection standards (app)

Priority: a wrong command piped to the CLI is the worse failure than a wrong
control on screen. Test the pipe first.

- **Dependency injection, by constructor only.** No container, no TCA, no
  `@Environment` injection. Two external boundaries only: `Tool` takes an
  executor closure (defaulting to the real `Process` runner) and `Records`
  takes a `StateFileLoading` loader (default `StateFileLoader`; `poll:` can be
  switched off). `Config` has a test init that sets explicit values without
  reading or writing `UserDefaults`. Views keep taking the concrete
  `Tool`/`Records`.
- **Extract decisions, don't test views.** Logic that used to live in views
  lives in pure types (`ProfilePages`, `MailboxPages`, `LaunchGate`, `FormSeed`,
  `Walkthrough`, `ReviewPageState`) and is tested directly. Views render.
- **Swift 6, strict concurrency.** `Field`/`Values`/`Run`/`Facts`/`Screen`/
  `NavGroup`/`NavSubgroup` are `Sendable` with `@Sendable` `build`/`check`
  closures.
- **Framework split — never mix in one file.** Pure-decision suites run on
  Swift Testing (`@Test`, parameterized where the cases are tables); anything
  touching `Config`, files, the executor or a subprocess stays on XCTest.
  A failing `XCTAssert*` inside a `@Test` (or `#expect` inside an
  `XCTestCase`) silently passes; `scripts/check-drift.py` check 5 polices it.
- **Three layers over the CLI boundary, each isolated from the next:**
  1. `MappingTests` — what a screen *would* pipe (argv/stdin).
  2. `ToolTests` — the executor seam, with a fake executor, no subprocess.
  3. `LiveCLITests` — `Screen.build` output through the real CLI into a
     throwaway `FDB_HOME`, asserting what the tool actually saved. Seed
     `me-` (hand-added) brokers so `roster.outdated` treats the list as
     current and `keep_current` never downloads. Mail traffic goes to
     stand-in SMTP/IMAP servers (`Tests/FDBAppTests/Fixtures/mock_mail.py`,
     implicit TLS, cert trusted via `FDB_MAIL_CA_FILE`) — never a real
     mailbox, and never `--remember` (that writes to the real Keychain).
- **UI tests are ViewInspector, test-target only** (`Package.resolved`
  pinned, never linked into the app). Controls carry
  `.accessibilityIdentifier`s (`field.<id>`, `field.<id>.clear`,
  `screen.run`/`next`/`back`, `letter-limit`) and `ViewTests` drives them
  against a fake executor. No black-box driver (XCUITest/Appium) yet.
- **New-feature checklist:** a mapping test for anything that pipes the CLI;
  a live test when it should change saved state or talk to a mailbox; a
  pure-decision test for any extracted type; a ViewInspector test for any
  new control. A feature that pipes nothing (a pure view over a file, like
  Review drafts) needs only the decision and view tests.

## Build and packaging

```bash
cd macos && swift build -c release   # compile check
macos/build.sh                       # local FDB.app bundle (ad-hoc signed: first open is right-click > Open)
gh workflow run package-app.yml -R GreenDavidA/f-ck_data_brokers --ref personal   # CI, on demand
```

The CI push trigger is **paused** while GitHub's macOS runner pool is under
capacity (actions/runner#4833); `package-app.yml` comments carry the restore
instructions. Artifact: `FDB-app` zip, 90-day retention. Install: unzip →
Applications → right-click > Open.

## Code style

- **Python**: match the conventions of the file you are in — plain-language
  docstrings, `errors.Oops` for fixable problems, and **no new dependencies,
  ever** (zero-dependency is a project promise).
- **Swift**: views render; logic lives in types (`Form.swift`, `Records.swift`,
  `Tool.swift`). `Field.Kind` maps 1:1 to the contract's vocabulary. Decode
  `state.json` defensively: an upstream rename must degrade to "cannot read",
  never to a crash or a wrong number.
- **No UI codegen.** Screens are hand-designed against `contract/commands.json`.
- **Shared controls first.** Before writing a control, field, header, row,
  notice or other repeated UI, check whether one already exists
  (`FieldControl`, `EmailListControl`, `WalkthroughHeader`, `NavigationRow`,
  `Notice`) and reuse it; extract a shared control when a second use appears
  instead of copying the first. A control that only ever has one caller may
  stay local.
- **Prose** (docs, user-facing strings): plain, concrete words — the house
  style of both the tool and these documents.

## Hard guardrails — consent before outward action

- **Never file, comment on, or close an upstream issue, and never open a pull
  request against upstream, without the owner's explicit consent for that
  specific action.** Finding a bug is not consent. Registering a candidate in
  `docs/upstream-contributions.md` is not consent.
- Never push to the fork's `main`.
- Never modify upstream files — no exceptions. `src/fuck_data_brokers/`
  stays byte-identical to upstream; features the app needs are wrapped
  app-side (the schedule is written by Swift, notifications diff the
  records). Anything that seems to need an upstream-file edit is a
  stop-and-ask.
- The app is **read-only** toward the tool's data: never write `state.json`,
  `mail.json`, records, drafts, or `auto.log`. New app-owned files are fine;
  the tool's files are the tool's.

## The terminal stays the reference (app rules)

- Functionality is defined by the CLI's own behavior; CLI logic (eligibility,
  chase reasons, regional coverage) is never reimplemented in Swift.
- Dashboard and widget conditions use **raw `state.json` / `mail.json` /
  LaunchAgent-plist facts only**. Anything requiring the tool's judgment is a
  navigation into a screen, never an app-computed count.
- `state.json` is decoded defensively (see Code style).
- Scheduled runs happen under launchd with the app possibly closed; the app's
  visibility into them is pull-based (records + `auto.log` tail), and
  notifications only fire for app-driven runs, from the before/after
  record diff.

## Design process

User flows are discussed and agreed **before** per-screen design; the agreed
flows drive UI structure and organisation. Screens are then reviewed against
`contract/commands.json`, one at a time. **Nothing gets built from an unagreed
flow.** Agreed flows and structure decisions are recorded in `GOALS.md`.

## Second track — possible upstream contributions

Changes to the tool itself (Python, not the app) live on their own branches cut
from **upstream `main`** — never on `personal`, never on the fork's `main` —
and only with owner consent per the guardrails above. Process, candidates and
watchlist: `docs/upstream-contributions.md`. App changes (`macos/`, `contract/`,
`docs/`) never ride along in an upstream PR.

## Security considerations

- **The repo is public.** Assume everything pushed is public. Never commit
  `state.json`, letters, mail settings, records, or Keychain material — code
  only, public or not.
- Mail passwords live in the user's Keychain vault (`vault.py`; no plaintext
  fallback). Scheduled sending requires `remember` — launchd's plist carries no
  environment. `FDB_SMTP_PASS` is read from the environment for interactive
  runs: never log it, never persist it.
- Anything the app persists about runs (planned: an app-owned log file beside
  `auto.log`) must **redact secret inputs** — the contract marks which prompts
  are secret.
- The app never writes the tool's data (guardrails above).

## Troubleshooting

- App says *"state.json could not be decoded"* → check the `FDB_HOME`/Config
  paths; the tool may be newer than the app's decoder. Re-run the suites after
  a sync.
- A scheduled run "did nothing" → its words are in `auto.log` beside the
  records; the app is pull-based (see above).
- Contract drift tests fail after a sync → `python3 contract/extract.py`, then
  fix the mapping the failure names.
- CI jobs queue then cancel → the runner-capacity pause; use the dispatch
  command above and read `package-app.yml` comments.

## Pointers

- `GOALS.md` — goals, constraints, current state (wins over this file).
- `docs/app-contract.md` — contract shape and the control-to-UI mapping.
- `docs/upstream-contributions.md` — the second track's register.
- `macos/README.md` — app build, screen catalog, merge re-check ritual.
- `policy.md` — upstream's use/privacy policy (read before second-track work).
