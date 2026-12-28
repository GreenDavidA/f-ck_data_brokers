# The app contract

The contract is a machine-readable specification of every command's control path: what
it takes, what it asks, in what order, and how it answers. It is the seam between the
CLI and the Mac app — the app is a map of the CLI, and the contract makes the territory
checkable.

Two things it is **not**:

- **Not a runtime dependency.** Neither the CLI nor the app reads it when running. The
  app keeps its hand-designed screens; the CLI keeps its prompts.
- **Not a UI generator.** Screens are designed by hand *against* the spec: each screen's
  flow, controls, and mapping decided on purpose. Auto-generated UI was considered and
  rejected.

What the contract is for: **drift**. The screens were written against the CLI as it was;
upstream changes, or this branch's own additions, can stale the map. The contract sits
between the two and is policed at both ends, so drift fails a test that names what to
update — instead of the app quietly answering the wrong question.

## Files

| File | Role |
|---|---|
| `contract/extract.py` | The generator. Read-only against the CLI's source, standard library only, deterministic: same source, same bytes |
| `contract/commands.json` | The generated contract. Committed; its diff is reviewed whenever it changes |
| `tests/test_contract.py` | The CLI end of the seam |
| `macos/Tests/FDBAppTests/ContractTests.swift` | The app end of the seam |
| `docs/app-contract.md` | This document |

Regenerate after any change to the command table, the dispatch, or the prompts:

    python3 contract/extract.py

Then run both suites and read the JSON's diff before committing. The contract directory
is supplemental — new files only — so it never merge-conflicts with upstream; the risk
is silent staleness, which the CLI-end test catches.

## Shape

A command entry, as generated (abbreviated):

```json
{
 "name": "letters",
 "help": "write deletion letters as drafts",
 "handler": "commands.do_letters",
 "json_output": false,
 "inputs": [
  {"arg": "--limit", "control": "number", "dest": "limit", "default": 20},
  {"arg": "--type", "control": "text", "dest": "kind", "default": "", "metavar": "TYPE",
   "help": "only one type of company, for example people-search; run \"types\" to see them"},
  {"arg": "--registered", "control": "toggle", "dest": "registered",
   "help": "only brokers on a government registry, for this run"}
 ]
}
```

A prompt site, as generated:

```json
{
 "module": "commands.py",
 "function": "do_letters",
 "prompts": [
  {"at": "commands.py:228", "via": "ask", "control": "text",
   "text": "\nWrite to every broker, or only names containing a word? (Enter for every broker)",
   "literal": true, "function": "do_letters", "skip_if": "match is None"}
 ]
}
```

Where each part comes from:

- **inputs** — `cli.COMMANDS`, which is already a data table. Each input gets a control
  kind (below), its `dest`, declared choices, default, and help.
- **handler** — the dispatch table in `cli.py`, plus the six commands special-cased
  before it (`mcp`, `optout`, `update`, `password`, `update-list`, `optout-all`). The
  special cases are checked against the source, so a rename fails the extraction loudly
  instead of recording something stale. `null` where a command is dispatched as an
  inline expression (`sent`, `status`).
- **prompt sites** — an AST scan of the modules that call the prompts API (`commands.py`,
  `mailsettings.py`, `cloudmail.py`, `menu.py`), one site per function, in the order
  first asked. Each prompt keeps its source location, the API call that asks it, the
  control kind its answer takes, its text (or the source expression when the text is
  built at runtime, with `literal: false`), and `skip_if` — the condition of the
  innermost enclosing `if`, which is the skip rule.
- **reaches** — the prompt sites a command's flags reach beyond its own handler:
  `setup --mail smtp|bridge` → `mailsettings.py:configure`, `setup --mail graph|gmail`
  → `cloudmail.py:configure`. Hand-listed, but validated: extraction fails if a named
  function is gone.
- **interview_fields** — on `setup` only: the interview's field order, lifted from the
  `fields` list in `do_setup`.

## Controls, and how they map to the UI

The closed vocabulary lives in the contract's `control_vocabulary`. Each kind has exactly
one rendering and one destination:

| Contract kind | What it is | App control (`Field.Kind`, Form.swift) | Where the value goes |
|---|---|---|---|
| `text` | free text | `.text` | argv flag, or a stdin line |
| `number` | whole number | `.number` | argv flag |
| `choice` | one of a declared list | `.choice([...])` | argv flag |
| `toggle` | `store_true` flag | `.toggle` | argv flag, present or absent |
| `secret` | password-style prompt | `.secret` | stdin line, never argv |
| `confirm` | yes/no prompt | `.toggle` or a confirmation | stdin line (`y`/`n`) |
| `menu` | numbered choice | numbered picker | stdin line (the number) |

Inputs become `Field`s; their values travel as argv flags. Prompts are answered through
stdin: a screen renders a control for the kind — or pipes a fixed or blank answer — and
the contract's prompt order is the order the screen assembles its stdin payload in. The
app's `Field.Kind` also has `.area` (a multi-line paste box), which has no CLI control of
its own: it feeds a stdin prompt the contract records as `text` (the reply screen's
paste, which the tool reads until a lone dot).

**Skip rules** are the contract's way of encoding "the tool won't ask this if…": when
another control already satisfies the condition, the screen leaves the answer out. The
`letters` screen is the worked example: the "write to every broker, or only names…"
prompt carries `skip_if: "match is None"`, so the screen pipes nothing for it when
`--match` is filled — the tool asks it only while `match` is unset. `MappingTests`
asserts exactly that.

## What is enforced, where

| Drift | Caught by |
|---|---|
| The CLI changed — a flag, a prompt, the dispatch, an order | `tests/test_contract.py`: committed JSON vs a fresh extraction, plus the shape invariants below |
| A screen runs a command the contract does not describe | `ContractTests.swift` |
| A command without a screen is missing from the contract | `ContractTests.swift` (the named exceptions: `mcp`, `update-list`) |
| A control kind outside the vocabulary | both ends |
| Command coverage and prompt-order wording | `tests/test_macos_screens.py` (existing) |
| What each screen pipes, in what order, and when | `macos/…/MappingTests.swift` (existing) |

The shape invariants the app end relies on — checked in `tests/test_contract.py`:
choices only on `choice` controls, secrets only from `read_prompt`, `json_output` true
exactly where the `--json` flag exists, every prompt site a function that really exists,
every `reaches` entry a real site.

The two contract tests are the new seam; the existing suites keep pinning wording and
flow. Together, a change on either side fails a test that names what to update.

## Known limits (v1)

- **Dynamic prompt text** (built at runtime, e.g. `protocol + ' username'`) is recorded
  as its source expression with `literal: false`. The screen — not the contract — knows
  the words.
- **`skip_if` captures the innermost enclosing condition per prompt**, not the full
  decision tree. Branching flow stays the screen's authority; the contract and the
  anchor tests police the seam.
- **`handler` is `null`** for commands dispatched as inline expressions (`sent`,
  `status`).
- **`reaches` is hand-listed** (two entries), validated against the source.

## Considered and rejected: code generation

Generating Swift types from the contract was weighed and set aside, on feasibility
rather than taste:

- A generator would be a third artifact to keep honest, while the parity bars are
  already enforced by two test suites.
- SPM cannot cleanly run a Python step inside `swift build` (build-tool plugins are
  sandboxed and fragile across toolchain versions), so generation would be a pre-step
  in the build script and CI — and a bare `swift build` would silently produce stale
  code.
- The contract's consumers are the *tests*, not the shipping binary: neither the CLI nor
  the app ever reads the JSON at runtime.
- What codegen would guarantee is compile-time safety of the vocabulary; the drift that
  matters — prompt order, which control answers which prompt, coverage of every input —
  lives in hand-written `build` closures no generator can derive without becoming the
  auto-generated UI already rejected.

If compile-time vocabulary safety is ever wanted, the middle path is hand-written Swift
enums for the command and flag vocabulary, kept honest by the same coverage tests — no
generator involved.
