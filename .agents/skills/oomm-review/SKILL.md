---
name: oomm-review
description: Oomm code review. Use when someone says "review…", "review PR 42", "review my branch", "can you check this code?", "is this ready to merge?", or when a work item's phase is review. In phase mode, gets an independent review from the reviewer subagent against the spec, plans, standards and knowledge base, fixes the findings and re-reviews. Without a work item in review (a teammate's PR, another branch), does an ad-hoc review that changes nothing.
---

# Review

## Which mode?
- **The current branch's item is in `review`:** phase mode.
- **Anything else** (a PR number, another branch, an item not yet at review): ad-hoc mode. If it's an
  item that isn't at review yet, say so first; a review now is informal and doesn't move the item.

## Phase mode
1. Run the `reviewer` subagent (see *Subagents* in `AGENTS.md`), giving it only the work item folder
   path and the base branch (`source_control.default_branch`). Not your summary or opinion: its
   independence is the point. It checks the change against what `oomm.sh related <id>` lists (ADRs,
   known issues, past items on the same code).
2. Copy `docs/work/_templates/review.md` and record the verdict and findings.
3. Fix each `blocking` and `should-fix` finding (test first if it's a bug), or mark it `won't fix` with
   the reason and tell the user. Re-run the tests.
4. Re-launch the reviewer on the fixes; record under *Re-review*. Repeat until no `blocking` finding is
   open; after 3 rounds ask the user how to proceed.
5. Findings that aren't fixed now but matter later → `docs/improvements/` or `docs/known-issues/`.
6. `oomm.sh advance <id> "<verdict; findings fixed>"` and continue with the skill it prints.

## Ad-hoc mode (changes nothing)
1. Get the change: `gh pr diff <n>` / `gh pr view <n>` for a pull request, or `git diff <base>...<branch>`
   (fetch first). Find its work item (`oomm.sh find`, or the branch's `docs/work/*/work.md`) so the
   reviewer can check it against the spec and plans.
2. Launch the `reviewer` subagent with the work item folder (if any), the base and the branch or PR.
3. Give the user the verdict and findings. Don't edit the code and don't write to the item: it belongs to
   someone else's branch. If the user wants it recorded, write it to the item's folder on that branch
   as `review-YYYY-MM-DD.md` only after switching to it, or post it on the PR with `gh pr review`
   (`--comment`) if the user asks.
