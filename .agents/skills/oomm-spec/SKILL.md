---
name: oomm-spec
description: Oomm spec phase. Use when someone says "write the spec", "what are the acceptance criteria?", "define the behaviour", "change the spec", or a work item's phase is spec. Writes the functional spec for a feature - scope, behaviour, testable acceptance criteria, non-functional requirements and success metric - then waits for approval.
---

# Spec (features)

The spec describes **what** will be true when the work is done, not how it's built.

**Drafting on the deep model** (*Models* in `.oomm/PROCESS.md`): ask your questions and record the answers
in *Context and decisions* first; then, where your tool has subagents, have `author` write the draft
(give it `docs/work/<id>/` and `spec`), check it against this skill, put its open questions to the person
and carry on from the gate. Without subagents, write it yourself.

1. Read `requirement.md` (with answers to its open questions), the parent initiative's `requirement.md`
   and `plan.md` if there is a `parent`, and the feature's current page in `docs/product/features/`.
   Ask any behaviour question that's still open.
2. Copy `docs/work/_templates/spec.md` and fill it in:
   - **Scope:** in and out.
   - **Behaviour:** user flows and every state (loading, empty, error, success), API contracts, data
     changes, permissions, error cases. Say what changes compared with today's behaviour.
   - **Acceptance criteria** `AC-1`, `AC-2`… in Given / When / Then, each testable.
   - **Non-functional requirements:** a measurable target for each row that applies; n/a for the rest.
   - **Success metric:** how we'll know after release that it worked.
3. **Gate.** Summarise scope, acceptance criteria, non-functional targets and any decision they might
   disagree with; point to the file. `oomm.sh wait <id> "<approver roles>: approve spec"` and **stop**.
4. On approval: `oomm.sh approve <id> spec --quote "<their words>"` (see *Approvals* in `AGENTS.md`); continue with the skill
   it prints. If changes are requested, revise and ask again.
