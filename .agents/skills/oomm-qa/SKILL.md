---
name: oomm-qa
description: Oomm QA - testing and verification. Use when someone says "test…", "let's test X", "QA X", "verify…", "check X works", "run the regression", "is X ready?", or when a work item's phase is qa. With a work item in qa, verifies every acceptance criterion and non-functional target with real evidence using the qa subagent. Without one (or before the item reaches qa), runs an ad-hoc test of what exists and writes a test report, changing no product code. For writing new automated tests, use oomm-intake (test tier).
---

# QA

## Which mode?
- **The item is in `qa`:** phase mode, below.
- **The item exists but isn't at `qa` yet** (for example "test the invoice export" while it's in
  implement): tell the user where it is and what's left before QA, then offer, as a question with options:
  *Test what exists now (ad-hoc, nothing recorded as a phase) (Recommended)* / *Wait until it reaches
  QA* / *Write automated tests for it (a `test` work item)*. Never skip its phases.
- **No item** (a feature already shipped, a branch, a PR, "run the regression"): ad-hoc mode.

## Phase mode
1. Run the `qa` subagent (see *Subagents* in `AGENTS.md`) with the work item folder path. It checks every acceptance criterion (bug:
   the reproduction and regression test; hotfix: the incident symptom), the non-functional targets, the
   full suite including integration and end-to-end, and nearby features for regressions, using
   `docs/quality/test-strategy.md`.
2. Copy `docs/work/_templates/test-cases.md` to the item folder: one row per case, each acceptance
   criterion covered at least once, with the build tested and the environment.
3. Copy `docs/work/_templates/qa.md` and record the results with pasted evidence.
4. **Failures:** log them, `oomm.sh reset <id> implement "<defect>"`, fix test first, and go through
   review (and security if relevant) again.
5. Defects found that are out of scope and not fixed now → `oomm.sh kb new known-issue "<title>"`
   (severity and workaround), and tell the user.
6. **All pass:** `oomm.sh advance <id> "<summary>"`. If QA is a gate in this project, `advance` says
   so: present `qa.md` for sign-off, `oomm.sh wait <id> "qa: sign off"`, stop, and on sign-off
   `oomm.sh approve <id> qa --quote "<their words>"`. Continue with the skill printed.

## Ad-hoc mode (no phase change, no product code changes)
1. Work out the scope: the feature page in `docs/product/features/`, its acceptance criteria (from the
   item's `spec.md` if there is one, even on another branch: `oomm.sh status <id>`), the flows in
   `docs/architecture/flows/`, and the known issues for the area.
2. Launch the `qa` subagent with that scope (the item folder if there is one, otherwise the feature page
   and branch). It runs the existing tests and exploratory checks; it doesn't change product code.
3. Write the report with the `test-cases.md` layout: in the item folder as `test-report-YYYY-MM-DD.md` if
   there is an item, otherwise `docs/quality/reports/YYYY-MM-DD-<slug>.md`. Both are editable without a
   work item.
4. Defects: `oomm.sh kb new known-issue "<title>"` for each, or, if the item is still in progress, a row
   in its *Context and decisions* and a note in its Handoff for the developer. Tell the user what you
   found and suggest the next step (fix in the item, a bug item, or nothing).
5. If good automated tests are missing, offer a `test` work item (oomm-intake) to add them.
