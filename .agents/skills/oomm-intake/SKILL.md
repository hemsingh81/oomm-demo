---
name: oomm-intake
description: Entry point of the Oomm process. Use whenever someone asks for work in any words, even without mentioning a process - "we want customers to…", "add…", "build…", "let's implement…", "fix…", "it's broken", "prod is down", "refactor…", "upgrade…", "write tests for…", "can we…?", "is it possible to…", "spike on…" - and no active work item covers it, or when code is being changed on a branch that has no work item. Finds existing work first (on any branch), picks the kind of work (tier), creates or adopts the branch and the work item. Not for the reserved oomm-init, oomm-status or oomm-sync commands.
---

# Intake

## 1. Find existing work first (always)
Run `.oomm/oomm.sh find <the key words of the request>`. It matches ids and titles on every
branch. The `[oomm]` lines may already name a likely item.
- **One clear match:** say so in one line ("This is F-12, *Invoice export*, in qa on
  `feature/F-12`") and continue it: if it's on another branch, follow *Picking up* in `oomm-status`;
  then run the skill for its **current** phase. If the user asked for something its phase can't do yet
  (for example "test it" while it's at spec), follow the *out-of-phase* rule in `AGENTS.md`.
- **Several matches or unsure:** ask which one with options ( each match, and "new
  work").
- **No match:** carry on below. If the request belongs to an initiative's breakdown, create it as a
  child (`--parent`).

## 2. Is there already work in progress without a work item? (adopt)
If the current branch isn't the default branch and has commits or changes but no work item
(`git log <default>..HEAD`, `git status`), this is pre-existing work. Don't start over:
1. Create the work item on this branch (step 6), with the tier that fits the change.
2. Read the diff and write the documents for the phases already done, briefly and truthfully, from
   the code and the conversation (`requirement.md`, `plan.md`, …). Say they were written after the fact.
3. Present them for the approvals the tier needs before implement and **stop** for those approvals,
   like any gate. Once recorded, `oomm.sh advance <id> --to <phase that matches reality>` (usually
   `implement` or `review`). Record in *Context and decisions*: "Adopted existing branch; documents
   written after the fact."

## 3. Learn first
Skim `docs/work/LEARNINGS.md`, `docs/known-issues/` (is this already known?), `docs/improvements/`
(was it proposed?), related ADRs and the living docs for the area. Once the item exists (or for a
matched one), `oomm.sh related <id> --files <paths it will touch>` lists the pages and past items that
share its code: read those rather than browsing `docs/`.

## 4. Choose the tier
From those enabled in `.oomm/config.json` (`process.tiers`):
- several features, a new product area, or "we want to…" with a business goal → `initiative`;
- production is broken now → `hotfix`; other wrong behaviour → `bug`;
- refactor, upgrade, performance, infrastructure → `tech`;
- unsure whether or how → `spike`;
- only automated tests or test data, no product code ("write tests for…", "add regression tests") →
  `test` (it may only change test files);
- no behaviour change (typo, copy, formatting, a config value given by the user) → `trivial`;
- everything else → `feature`. When unsure between two, pick the higher one.
Tell the user in one line: the tier, why, and its stages (`oomm.sh validate` lists them). They can
change it.

"Test feature X" is usually **not** a new item: it is QA of X's item (step 1), or an ad-hoc test run
(`oomm-qa` ad-hoc mode). Only writing new automated tests is a `test` item.

## 5. Id and branch
- **Id:** the ticket key if there is one (`ABC-123`, from the request or the branch name), otherwise
  `YYYY-MM-DD-short-slug`. With a tracker configured (`tracker.type` in `config.json`), a GitHub issue
  is `GH-<number>` and an Azure Boards work item `AB-<number>`.
- **Branch:** if on the default branch, create one using `source_control.branch_names`
  (`git switch -c feature/<id>`). A hotfix branches from what is deployed in production if that
  differs.

## 6. Create the work item
- **From a ticket** (a tracker is configured and the request names one: "pick up ABC-123", "work on
  #12"): run `.oomm/oomm.sh tracker show <ticket>` first. It prints the ticket and the tier its type
  suggests; check that against step 4 and say which tier you chose and why. Then
  `.oomm/oomm.sh import <ticket> [--tier <tier>] [--parent <id>]`: it takes the title from the ticket,
  saves the ticket as `docs/work/<id>/ticket.md` (the requirement phase starts from it) and comments on
  the ticket. If the tracker can't be reached, use `new` with `--ticket <key>` and the user's title;
  the item is linked and `oomm.sh tracker link <id> <key>` fetches the ticket later.
- **Otherwise:** `.oomm/oomm.sh new <id> <tier> "<title>" [--parent <id>] [--ticket <key>]`.
It fills in the branch, owner, dates and first phase, and prints the stages and next skill.
`tracker:` warnings never block the process: mention them once (usually a missing token) and carry on.
- Record anything already decided in the conversation in *Context and decisions* in `work.md`.
- Write the *Handoff* (the engine leaves a placeholder; the stop hook and `oomm.sh check` insist).
- **Emergency:** if it's a hotfix and an approver says to fix now and document after, run
  `oomm.sh expedite <id> "<reason>" --quote "<their words>"` (see *Expedite* in `.oomm/PROCESS.md`).

## 7. Make it visible
Tell the user to push the branch now, and suggest a draft pull request: the team board and the PR
check pick it up, and approvers can approve from the PR. If `ai_may_open_pr` is true, push and
open it as a draft (`gh pr create --draft`), with the title and a link to `docs/work/<id>/`.
Then continue with the skill `new` printed.
