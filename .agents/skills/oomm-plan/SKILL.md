---
name: oomm-plan
description: Oomm plan phase. Use when someone says "how should we build X?", "design X", "write the technical plan", "what's the root cause?", or a work item's phase is plan. Writes the technical design - architecture, decisions (ADRs), interfaces, data and migrations, security and threat model, observability, performance, rollout and rollback, and which knowledge-base pages change; for a bug or hotfix the proven root cause; for an initiative the target architecture. Then waits for approval.
---

# Plan (technical design)

The plan decides **how** at the design level. File-by-file tasks come in the implementation plan.

**Drafting on the deep model** (*Models* in `.oomm/PROCESS.md`): ask your questions and record the answers
in *Context and decisions* first; then, where your tool has subagents, have `author` write the draft
(give it `docs/work/<id>/` and `plan`), check it against this skill, put its open questions to the person
and carry on from the gate. Without subagents, write it yourself.

1. **Read before planning:** `requirement.md`, `spec.md`, the parent's `plan.md`, the living docs for
   the area (`docs/architecture/`, the flows, `docs/api/`, the data model), the ADRs, open known issues
   in the area, `docs/engineering/standards.md`, and the code itself. Start with what
   `oomm.sh related <id>` lists (pages and past items sharing the code named so far; add
   `--files <path>...` for code you expect to touch). Cite `path:line`. If a living page
   disagrees with the code, trust the code and note the page for update.
2. **Bug or hotfix: root cause.** Trace the reproduction or incident evidence to the line(s) causing it,
   with evidence. For a hotfix, if proving it would delay mitigation, mark the cause provisional, plan
   the smallest safe fix, and leave the full analysis to the postmortem.
3. Copy `docs/work/_templates/plan.md`; fill every section that applies, `n/a` with a reason otherwise,
   using the matching standards section as the checklist: approach and alternatives; ADRs (create with
   `oomm.sh kb new adr "<decision>"` for anything hard to reverse or affecting other teams); interfaces
   and contracts (§4); data and migrations (§5); security, privacy and threat model (§3); observability
   (§6); performance and reliability (§7); rollout and rollback; cost. **Initiative:** the target
   architecture the children will share.
4. **Knowledge base impact:** list every living page this work will create or change (features, flows,
   architecture, data model, API, glossary, runbooks, known issues it fixes). This is how the docs stay
   in sync; release checks it.
5. Design only what's asked; note the rest under *Follow-ups* (and as improvements if worth keeping).
6. **Gate.** Summarise the approach, ADRs, main risks and any contested choice; point to the file.
   `oomm.sh wait <id> "<approver roles>: approve plan"` and **stop**.
7. On approval: mark the ADRs `accepted`, then `oomm.sh approve <id> plan --quote "<their words>"`; continue with the skill it
   prints.
