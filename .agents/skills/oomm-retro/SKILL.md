---
name: oomm-retro
description: Oomm retro phase. Use when someone says "let's do the retro", "write the postmortem", "close X out", "what did we learn?", or a work item's phase is retro. Writes the retrospective for a finished work item (a blameless postmortem for a hotfix), promotes lasting knowledge into the knowledge base, proposes improvements to the process and standards, and closes the item.
---

# Retro

**Where to record:** after the merge the item's branch is gone, so follow *After merge* in `.oomm/PROCESS.md`
(a short `oomm/<id>-<phase>` branch from the default branch with a small PR, or straight to the default
branch if `source_control.records_direct_to_default` is true).

1. Read the whole work item folder, `log.md` and *Context and decisions* in particular.
2. Fill in `retro.md` from evidence: what shipped against what was asked, how the release went, what
   went well, what didn't (rework, late findings, wrong assumptions, waiting time, handoff delays).
   **Hotfix:** the blameless *Postmortem* (impact, timeline, detection, confirmed root cause, action
   items with owners; code action items become `bug` or `tech` work items).
3. **Promote knowledge:** anything in this work item that stays true goes to the living docs if it isn't
   there yet: decisions → ADRs, limitations → known issues, ideas and follow-ups → improvements, behaviour
   → feature and flow pages. Run `oomm.sh index`.
4. **Improve the process:** propose concrete changes to the stages (`oomm-init`), a skill, a template,
   `docs/engineering/standards.md`, a test, a lint rule or an alert. Apply only the accepted ones; record
   process changes in `docs/process-changes.md`.
5. Add a line to `docs/work/LEARNINGS.md`.
6. **Expedited items** (`expedited: true`): the engine won't close them until an approver confirms
   after the fact. Show the requirement, plan and postmortem to an approver of the first skipped gate,
   `oomm.sh wait <id> "<role>: confirm expedite"`, stop, and on their word run
   `oomm.sh confirm-expedite <id> --quote "<their words>"` (adding `--by "<name>" --via "<where>"` when they aren't at the keyboard) (they can also comment
   `/oomm confirm-expedite` on the PR).
7. Rewrite *Handoff* to "Done", then `oomm.sh advance <id> "Retro written"`.
8. Tell the user it's finished, which files to commit together, and any follow-up items to start.
