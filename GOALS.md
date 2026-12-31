# GOALS — what this branch is for

Draft for alignment, 2026-12-27. Sharpen together; this document wins when the
conversation and the code disagree.

## What this is

A personal branch of [gary23w/f-ck_data_brokers](https://github.com/gary23w/f-ck_data_brokers) —
a tool that writes and sends data-removal requests to brokers — plus the macOS
features built on it here. Since 2026-12-27 it lives as a **public fork**,
[GreenDavidA/f-ck_data_brokers](https://github.com/GreenDavidA/f-ck_data_brokers):
the owner's explicit choice — a real fork, name kept, and the branch's history
public by acceptance. The branch itself is **never contributed upstream**;
tool-side changes worth proposing go through the second track in
`docs/upstream-contributions.md`, only with the owner's consent for each.
The repo holds code only: `state.json`, letters and mail settings are never
committed — public or not. The earlier private copy was renamed `f-ck_data_brokers-archive`
and is now redundant.

Syncing stays conflict-free by policy: **no existing code is changed.**
Everything we add is supplemental — new directories (`macos/`, `docs/`,
`contract/`, …) or additional files in existing directories. The fork's `main`
is never pushed to; it stays pure upstream. The standing exceptions are noted
under Standing constraints. The working rules for coding agents — branch
topology, guardrails, verification commands — live in `AGENTS.md`; this
document wins when the two disagree.

## The app is a first-class surface

The Mac app is not a thin wrapper to be grudgingly maintained. It is the primary
way a person works with this tool, and it is held to four bars:

1. **Parity floor.** The app does, at minimum, every command a person performs
   as part of exercising their rights — and the journey around them: getting
   started is not a named exception, so the app owns first-time setup too (the
   walkthrough; Design record). Every such command has a screen; a new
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
   without running a command. The agreed design adds the other half: the
   dashboard also answers *"what needs me?"* — an action stack of widgets over
   the raw records, with controls that follow the direct-run rule (Design
   record).
4. **The terminal stays the reference.** Functionality is defined by the CLI's
   own behavior, not reinvented in Swift. The app may exceed the CLI with native
   features, but it may not fork the tool's meaning — that is what keeps
   upstream refreshes cheap.

**Deferred by choice (updated 2026-12-27):** deeper dashboard visibility is
now being designed — see the Design record below. Push notifications for
*scheduled* runs stay deferred: scheduled-run awareness is pull-based by
design (Dashboard widgets + an `auto.log` tail), and the app notifies only
for its own runs, from the before/after record diff.

## How the app is built

- **Loose coupling through interfaces.** The UI talks to the tool through a small
  seam: each screen declares fields and a `build` closure producing a `Run`
  (argv + piped stdin), a runner executes it, and a decoder reads `state.json`
  back. A change in the CLI's prompts or flags should require editing the mapping
  layer and its anchors — never a refactor of views.
- **Core logic out of the UI.** SwiftUI views render; logic lives in types and
  engine files (`Form.swift`, `Records.swift`, `Tool.swift`), where Swift apps
  keep it.
- **Parity is guarded, not hoped for.** The contract layer is pinned at both
  ends by four mechanisms: `tests/test_contract.py` (CLI ↔
  `contract/commands.json`, regenerated from the CLI's own source by
  `contract/extract.py`), `tests/test_macos_screens.py` (command coverage +
  prompt-order anchors, read out of the Swift sources),
  `macos/Tests/FDBAppTests/ContractTests.swift` (contract ↔ screens), and the
  mapping tests (what each screen actually pipes and when). They run after
  every upstream merge; a failure names the screen or command to fix — fix
  the mapping, never the test.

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
  in new files or directories, so syncing the fork never conflicts. The
  `schedule` feature and `--json` output were once registered in `cli.py` /
  `commands.py` as exceptions; both were unwrapped (the schedule is written
  by the app itself, notifications diff the records) so no upstream file is
  modified at all. One display exception, documented in `BrokerKinds`: kind
  headers (*Phone company*, *People search*) are app-invented from the keys
  because the CLI has no display names; the descriptions under them stay
  verbatim from `kinds.TYPES`.
- **Consent before outward action.** Never file, comment on, or open a pull
  request against an upstream issue without the owner's explicit consent for
  that specific action. Tool-side changes worth proposing are registered —
  candidates only, nothing filed — in `docs/upstream-contributions.md`; the
  working rules for that second track live in `AGENTS.md`.
- **The app is read-only toward the tool's data.** It runs commands and reads
  records; it never writes `state.json`, `mail.json`, drafts, or `auto.log`.
  What the app owns — its run log, its skip records — lives beside them,
  plainly the app's.

## Where this stands today

| Goal | State |
|---|---|
| Parity floor | All person-facing commands screened; `mcp` and `update-list` are named exceptions above; guarded by the drift check |
| Native scheduling | Done — `schedule` installs a LaunchAgent behind `auto` |
| Notifications | App-driven `--json` runs notify; scheduled runs are pull-based by design (widgets + `auto.log` tail) — subscriptions deferred by choice |
| Visibility | Counts and state shown today; the action-oriented dashboard is agreed — see the Design record; build started 2026-12-28 under decisions D1–D12 below |
| User flows & structure | Walkthrough, navigation treeview, action-layer dashboard, two-source Log view, and two-layer run logging agreed 2026-12-27; decisions D1–D12 approved 2026-12-28 and the build is under way (decoder corrections, navigation regrouping, walkthrough, dashboard action layer, two-layer logging, Schedule upgrades, prerequisites) |
| Interface seam | `contract/commands.json` — generated from the CLI's own source, policed at both ends by the test suites; screens stay hand-designed against it. `Screen.build → Run → Tool` unchanged |
| Packaging Action | Standard steps; on demand (`workflow_dispatch`) while the macOS runner pool is under capacity — push trigger paused |
| Mailbox setup | Pending on the owner: app-specific password → `setup --mail smtp --remember` → `schedule install` |

## Design record — user flows, structure, dashboard

Recorded as decisions land. The structure phase is complete: the flows,
navigation, dashboard model, views and logging below were agreed 2026-12-27,
and **no code has been written for them yet** — the per-screen reviews come
first. They proceed in order: Write letters, Review & send a regional batch,
Mailbox, Dashboard, then the remaining screens; each review adds its own
entry here.

**Dashboard count alignment (2026-12-27).** Three divergences between the app's
counts and the terminal were investigated and dismissed as gaps in the app's
decoder, not tool bugs — the CLI is internally consistent (see
`docs/upstream-contributions.md`, "Investigated and dismissed"). The fixes
land in `macos/Sources/FDBApp/Records.swift`, pinned by fixture unit tests:

1. **Overdue** must count everything `waiting_for_reply` covers — `sent`,
   `acknowledged`, `answered`, and non-telecom `suppressed` — minus `left_out`
   and `skip` brokers (mirrors `tracker.status` + `tracker.waiting_for_reply`).
   The app currently counts only `sent`/`acknowledged`.
2. **Forms waiting** is its own count — `form` state and `via == form` drafts —
   excluding `skip` and `left_out` brokers (mirrors `records.forms_waiting`).
   The app currently folds them into "drafts".
3. **State overlays** that ride on raw fields — form sheet written
   (`via == form`), answer written not sent (`answered` + `answer-*` mail
   queued), off the list (`brokers[k].left_out`) — mirror
   `tracker.request_states`. The regional-coverage overlay is CLI judgment
   (`regions.allowed`) and stays the Status screen's; a documented known
   limitation.

Each Swift test names the CLI function it mirrors; fixtures are golden
`state.json` captures from sandboxed CLI runs, so a future divergence fails a
test that names the root of the difference.

**Run logging (agreed 2026-12-27, two-layer shape).** The app persists its own
run log to an app-owned plain-text file — `fdb-app.log` — **colocated with
`auto.log`** in the records home. Two files, never merged: `auto.log` is
launchd's output target and the app never writes it. The two layers, per
Apple's logging practice:

1. **The file is the user-facing history** — timestamped lines (Apple's own
   logging guidance leads with timestamps; `auto.log` carries none, ours must),
   capped (app-owned bound, replacing the in-memory 500-line cap), and **secrets
   redacted at write time** using the contract's secret marks. It inherits the
   records home's `0o700` privacy posture and follows `FDB_HOME` if moved.
2. **The built-in `os.log` `Logger` mirrors run events** for system-side
   diagnostics (Console.app / `log stream`), with dynamic content left private
   by default — a second safety net behind the write-time redaction.

**No third-party logging libraries** — the SPM package stays dependency-free;
Foundation plus the built-in `Logger` covers both layers. Revisit swift-log only
if the app ever grows multiple sinks or a shared logging frontend. The Log view
shows both sources as labeled sections: app-driven runs from `fdb-app.log`,
scheduled runs as a raw tail of `auto.log` (read-only, never parsed). The
colocation deliberately deviates from Apple's Application-Support convention:
troubleshooting correlation is the point, and the records home is already
privacy-hardened by the CLI.

**User flows and the two experiences (agreed 2026-12-27).** First launch (no
profile in `state.json`) opens the walkthrough as the whole window: a
checklist that guides in order — details → broker list → first letters →
send, mirroring the CLI's own Get-started page — with Mailbox as an
explicitly optional step ("needed for automated sending / reading replies").
**Next on an unfinished step is the skip record**: stamped in app-side
storage (the tool's records are never written by the app), steps never
vanish, and `state.json` truth always wins — a step done in the terminal is
Done here. The walkthrough ends when every step is Done or Skipped;
re-entry is the Dashboard's "Continue setup" banner plus "Run setup again"
in Settings. After setup, the Dashboard is the landing view. The parity
floor covers the journey, not just the commands: getting started is not a
named exception, so the app owns it.

**Navigation (agreed 2026-12-27).** A hybrid inspired by the CLI's menu —
journey sections on top, app infrastructure at the bottom — keeping the
menu's own static page names (its pages are *always* "Get started",
"Manage requests", "More tools", set up or not):

```
Dashboard            landing — or the walkthrough on first run
Get started          Your details · Mailbox (optional) · Download the list ·
                     Write letters · Send what is waiting · Record sent by
                     hand · Review & send a regional batch
Manage requests      Check inbox · Answer a reply · Forms for brokers without
                     email · Chase the late ones · A form went wrong · Check a
                     form's fields · Carry on without ID · The whole routine
More tools           ▸ Your setup: SimpleLogin aliases · Letter language ·
                       Work contacts · Registry brokers only · Leak check ·
                       Update check
                     ▸ Broker tools: Add a broker by hand · Find brokers ·
                       Types of company · Correct a broker · Skip brokers ·
                       Phone company · App platforms · Browser or device control
                     ▸ Letter helpers: Blank opt-out template
                     ▸ See & share: Status · Teach a misread · Share your
                       rules · Every request on one line · More privacy steps
This Mac             Schedule · Log
```

Settings stays in the macOS standard position. Demotions relocate, never
remove: Status moved to See & share (the Dashboard topline replaces it at a
glance; the screen keeps the terminal-faithful full output); Check inbox
stays in Manage (the Dashboard quick action is the shortcut, Manage keeps
the full reply workflow). Every screen keeps a home — parity is locate, not
remove.

**Dashboard (agreed 2026-12-27).** The dashboard is the app's action layer:
an action stack of widgets whose conditions are true, a quick-actions row,
the topline, and the CLI's footer note. Widgets merge where they share a
destination (one Chase widget: overdue + refused twice + ID walls; one Send
widget: letters + answers written). Quick actions: **"Run a round now"**
(direct `auto`) and **"Check inbox now"** (direct `inbox`,
once `mail.json` exists). **Direct-run rule:** read-only or draft-writing
commands run directly with no confirm dialog; anything that sends navigates
to its screen — review-first is the tool's culture. Widget conditions and
controls:

| Widget | Condition (raw facts) | Control |
|---|---|---|
| Warning gate | `warningNeeded` && first-letter drafts > 0 | → Send (shows the warning's words) |
| Held addresses | queued mail for `unseen` brokers | → Send |
| Set-aside replies | `to_read` > 0 | → Inbox |
| Chase | overdue (corrected) / refused / id_wall counts | → Chase |
| Send queue | email drafts + `answer-*` mail > 0 | → Send |
| Forms | forms waiting (minus `skip`/`left_out`) | → Forms |
| Bounced | bounced > 0 | → Every request on one line |
| Nothing scheduled | LaunchAgent plist absent | → Schedule |
| Can't send on schedule | `mail.json` remember=false && plist carries `--send` | → Mailbox |
| Replies not checked | `mail.json` exists && plist lacks `--inbox` | → Schedule |
| No list | no brokers, or only `me-` hand-adds | → Download the list |

**Topline:** state-phrase chips mirroring `status()`'s own grouping (raw
states plus the decodable overlays), stance chips linked to their toggle
screens, and the brokers count; zero counts omitted, sorted descending.
Footer, verbatim from `status()`: *"A sent letter is not a deletion. 'Done'
means the broker said so."* All-quiet state: *"All quiet — N requests sent
and waiting. The Mac checks your mailbox daily at HH:MM."* Known
limitation: the regional-coverage overlay is CLI judgment and stays the
Status screen's.

**Views (agreed 2026-12-27).** Log: two labeled sections — app-driven runs
from `fdb-app.log`, scheduled runs as a raw tail of `auto.log`; never
merged, never parsed. Schedule: written by the app itself — it builds the
LaunchAgent plist and drives `launchctl` (install/status/run/remove, daily
HH:MM or every 1–720 hours, `--send`, `--inbox`, `--limit` default 20,
always passed, clamped 0–200); raw plist facts fill the "Current" card
(installed?, daily HH:MM or every N hours, flags), and status reads
`launchctl print` plus the `auto.log` tail. "Run now" is a launchd
kickstart of the real agent; the Dashboard quick action is the direct
`auto`. Native upgrades
proposed for per-screen review: a DatePicker instead of the HH:MM text
field, the plist "Current" card, dependency notes on the send/read toggles,
and an optional `--limit` stepper.

**Setup health checks (agreed 2026-12-27).** The walkthrough verifies raw
facts only: profile exists and `place` is a valid region; brokers loaded and
not all `me-` hand-adds; `mail.json` remember=true for scheduled sending
(launchd carries no environment); the plist's flags match the chosen
automation; "can I write letters" is verified by having drafts — eligibility
is CLI judgment and is never re-derived.

**Build decisions D1–D12 (approved 2026-12-28, as recommended).** The
structure phase above is now being built. The points the plan session left
to decide, settled:

- **D1 — Bundled tool.** `build.sh` (and the CI bundle step) copies the
  launcher and `src/` into `Contents/Resources/fdb/`, and `Config.program`
  falls back to that copy when no repository folder is configured. The
  checkout stays the development override.
- **D2 — Send warning is a banner only.** The warning's words show as a
  banner on the Send screen and as the dashboard's warning-gate widget;
  there is no confirmation dialog and no extra app field. The CLI still
  decides (a piped run holds first letters until the warning is answered
  once at a terminal).
- **D3 — Overdue excludes `skip` and `left_out`.** Overdue counts
  `waiting_for_reply` requests past `due_at` whose broker is neither in
  `state.skip` nor `left_out`. `regions.allowed` is CLI judgment and is
  *not* re-derived: the app's counts can differ from `status()` for a
  request outside current regional coverage. Documented limitation,
  same as the regional-coverage overlay on the topline.
- **D4 — Place keys are embedded.** `Places.swift` embeds the
  `laws.PLACES` keys as checked against the CLI source: **76 keys** (the
  plan's "85" was a miscount; a Python guard test compares the embedded
  list with `laws.PLACES` so a future upstream addition fails loudly
  instead of silently staling the picker). The Your details place field
  is a picker over these keys.
- **D5 — Walkthrough Done criteria, plist not a gate.** A step is Done
  from raw facts only: details — a profile whose `place` is a valid
  PLACES key; mailbox (optional) — `mail.json` exists; first letters — a
  draft or form sheet exists; send — a request has `sent_at`. The
  broker list is not a step: it downloads automatically (`brokers`)
  once the details are saved, and on startup when a profile exists but
  no list does (`hasList` — brokers loaded and not all `me-` hand-adds
  — remains the Dashboard widget's fact). Skipped steps are stamped in
  app-side storage and `state.json` truth wins over a skip. Having a
  LaunchAgent plist is *not* a walkthrough gate.
- **D6 — All-quiet is narrow.** The "All quiet" line appears only when
  the widget stack is empty *and* a LaunchAgent plist exists.
- **D7 — Schedule `--limit` always passed.** Schedule install always
  passes `--limit`, clamped to 0–200, default 20.
- **D8 — `fdb-app.log` bound and private.** The app's run log is capped
  at 5,000 lines and written with mode `0o600` beside `auto.log`.
- **D9 — Held means queued mail joining unseen brokers.** Held counts
  `mail` items whose request's broker has `unseen` set — the queued-mail
  join only, not draft requests.
- **D10 — Quick actions are bare.** "Run a round now" runs bare
  `auto` and "Check inbox now" bare `inbox`, the latter
  only once `mail.json` exists. No toggles, no confirm dialog (direct-run
  rule: draft-writing / read-only). Notifications after a run come from
  the before/after record diff, not from any structured CLI output.
- **D11 — Mailbox refuses before a profile.** The Mailbox screen refuses
  to run before a profile exists (`setup --mail clear` excepted, as the
  CLI allows it); the refusal names Your details as the first step.
- **D12 — `optout-all` default is empty.** The answers box starts empty,
  not `S`: sending a regional batch is a conscious choice, not a default.

Phases: (1) this record, (2) the build — decoder corrections with
fixtures, navigation regrouping, walkthrough, dashboard action layer,
two-layer logging, Schedule upgrades, prerequisites, (3) `python3 -m
unittest` + `swift test` + `swift build -c release` all green, (4)
`build.sh` → `/Applications`, sandboxed smoke test, commit on `personal`
only. Supplemental files only — never upstream Python, never push to
`main`, no upstream actions.

## Open questions

1. ~~`mcp` and `update-list`~~ — resolved 2026-12-27: named exceptions above.
2. **The contract layer** — resolved 2026-12-27: built and wired. A machine-readable
   specification of each command's control path — inputs (flags, positionals,
   choices, defaults), prompts (order, wording, secret-or-not, skip rules) and
   outputs (how the app presents the result) — recorded as an intermediary
   between CLI and app.
   Screens are then hand-designed *against* the spec: each one we explicitly
   decide to build gets its user flow, its controls and their mapping decided
   on purpose. Drift is then computed on both ends: CLI ↔ spec (checked from
   the tool's own `COMMANDS` table and prompt anchors) and spec ↔ app screens
   (coverage: every input mapped or defaulted, every prompt answered or
   skipped, every output presented or named). Built 2026-12-27:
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
