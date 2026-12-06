---
name: oomm-status
description: Reserved command "oomm-status" (also "/oomm-status", "oomm status"). The team board - every work item across all branches with its stage, owner and what it's waiting on, what needs the person at the keyboard, what is overdue, and the state of the knowledge base. Also use when someone asks "what's the team working on?", "what needs me?", "what's waiting for me?", "where is X?", "status of ABC-12", "what needs attention?", "anything overdue?", or wants to pick up or take over someone else's work.
---

# oomm-status: the team board

1. Run `.oomm/oomm.sh status --fetch` (fetching is read-only; if it fails, run without
   `--fetch` and say the board may be out of date). For one item: `oomm.sh status <id>`; if the user
   named it in words, `oomm.sh find <words>` first. For only what's overdue: `oomm.sh status --due`.
   For a page to share with people who don't use a terminal: `oomm.sh status --html <file>`.
2. Present it, most useful first:
   - **Needs you:** items waiting on the person at the keyboard or one of their roles
     (`oomm.sh whoami`), with the action needed ("approve the spec of ABC-12: docs/work/ABC-12/spec.md").
   - **Needs attention:** the overdue list (deployments not confirmed, watch windows over, items waiting
     or idle for days), with who should act.
   - **Waiting for approval** (stage marked ⛔) and **blocked** items (`waiting on` set), with who can
     unblock them.
   - **In progress,** grouped by stage.
   - **Knowledge base:** open known issues and improvements; run `oomm.sh stale` and report the count
     of stale pages, suggesting `oomm-sync`.
3. Explain that work appears on the board once its branch is pushed, so teammates should push their
   branch after intake and at each handoff.
4. Offer the obvious next actions in one line, for example "Say *approve the spec for ABC-12*, *pick up
   ABC-9*, or *oomm-sync*".

## Picking up someone else's work item
When the user wants to continue an item that lives on another branch:
1. `oomm.sh status <id>` to find its branch. Check the working tree is clean; if not, tell the user and
   stop. Then `git switch <branch>` (it tracks the remote branch if it isn't local yet) and `git pull`.
2. Read the whole work item folder: the **Handoff** section first, then *Context and decisions*, the
   documents so far and `log.md`.
3. Summarise for the user: what it is, where it is, what was decided, what's next and the open
   questions. Then run `oomm.sh take <id>` (makes them the owner and logs it), `oomm.sh wait <id> ""`
   if it was waiting on them, and continue with the skill for its phase.
