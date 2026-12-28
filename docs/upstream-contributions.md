# Possible upstream contributions — the second track

A register of changes to the tool itself (the Python CLI), kept separate from the supplemental-only
app work on `personal`. Status: **candidates only — nothing filed, nothing submitted.**

## Process (agreed with the owner 2026-12-27)

1. **Reproduce** the problem locally first, concretely.
2. **Search the existing issues** — the repo is issue-driven; the code cites issues as its memory
   (#104, #113, #115, #244 all appear in comments). Duplicates are not contributions.
3. **Stop and get the owner's explicit consent** before filing, commenting, or opening a PR.
   Finding a bug is not consent; registering a candidate here is not consent.
4. With consent: work on a branch cut from **upstream `main`** — never from `personal`, never on
   the fork's `main` — so the sync ritual stays clean.
5. Follow the repo's observed PR conventions: the full test suite passes, and the PR body
   **discloses AI assistance** (the maintainer merges community PRs that disclose it).

App changes (`macos/`, `contract/`, `docs/`) never ride along in an upstream PR.

## Candidates

| Candidate | Why | Precedent |
|---|---|---|
| `chase --json` | `do_chase(state)` has no structured output, so the app cannot render reminders/complaints inline without parsing stdout text — a drift surface | `auto --json` exists (`do_auto(..., as_json=False)`) |
| `status --json` | Same for the status dict; would let the app check its dashboard counts against the CLI's own computation | `tracker.status` already returns a dict |
| Complaint tracking | `chase`'s complaints leave **no trace in `state.json`** — pure advice; the person acts with a regulator outside the tool, so nothing is observable about whether one was prepared, filed, or is still awaited. A record (date, regulator, what was promised) would give the app's visibility bar something real to surface and follow up on. Design questions for upstream: does the tool record "advised" vs "filed" (it cannot know the latter without a command), and does tracking human-side actions fit its semantics? | The tool already records human-judgment outcomes (`answers`, `to_read`, `reminded`), so the precedent exists — but this is a semantics change, so consent matters more here |
| From reading #199 / #298 | Queued after the design work: reply-reading findings and vendor-reply grading touch the Inbox screen design | — |

## Watchlist (read before designing the related screens)

- **#199** — reply-reading findings hub.
- **#298** — auto-grading vendor replies by `their_ref`; directly about the `to_read` /
  "unconfirmed" backlog the dashboard surfaces.

## Investigated and dismissed — do not file

On 2026-12-27, three dashboard-count divergences (the overdue definition, the
forms-waiting split, the state overlays) were investigated and **dismissed as
gaps in our app's decoder, not tool bugs** — the CLI is internally consistent.
They must not be filed upstream. The fix details and the fixture-test plan
that pins them live in the design record in `GOALS.md`.
