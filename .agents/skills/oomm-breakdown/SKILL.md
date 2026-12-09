---
name: oomm-breakdown
description: Oomm breakdown and delivery phases of an initiative. Use when someone asks to "split this into stories", "break the epic down", "plan the roadmap", "how far along is X?", or an initiative's phase is breakdown or delivery. Slices an approved initiative into small, independently deliverable child work items with order, dependencies and milestones, waits for approval, then tracks the children until they have all shipped.
---

# Breakdown and delivery (initiative)

## Breakdown
**Drafting on the deep model** (*Models* in `.oomm/PROCESS.md`): ask your questions and record the answers
in *Context and decisions* first; then, where your tool has subagents, have `author` write the draft
(give it `docs/work/<id>/` and `breakdown`), check it against this skill, put its open questions to the person
and carry on from the gate. Without subagents, write it yourself.

1. Read `discovery.md`, `requirement.md` (the PRD) and the approved `plan.md`.
2. Copy `docs/work/_templates/breakdown.md` and slice the work:
   - **vertical slices**, each usable or testable end to end, never a layer;
   - a **walking skeleton** first (the thinnest slice through every part, deployed), then the MVP, then
     later slices, each with its milestone;
   - each child: id (ticket key if there is one), tier, one-line goal, rough size, dependencies;
   - risky assumptions first, as `spike` children.
3. **Gate.** Show slices, order, milestones and dependencies. `oomm.sh wait <id> "<approver roles>: approve breakdown"`
   and **stop**. On approval: `oomm.sh approve <id> breakdown --quote "<their words>"`.
4. Children are created when someone starts each one: `oomm-intake` with `--parent <initiative id>`.
   Offer to start the first. Others can pick slices from the table on `oomm-status`.

## Delivery
**Where to record:** after the merge the item's branch is gone, so follow *After merge* in `.oomm/PROCESS.md`
(a short `oomm/<id>-<phase>` branch from the default branch with a small PR, or straight to the default
branch if `source_control.records_direct_to_default` is true).

Each time the initiative comes up (it shows as a follow-up on every branch):
1. `oomm.sh status --fetch`, then update the *Status* column in `breakdown.md` from each child's phase.
2. Report progress, blockers and scope changes. Adding or dropping MVP scope needs approval from the
   `breakdown` approvers; log it in *Scope changes*.
3. When every child is done (or dropped with approval): `oomm.sh advance <id> "All slices shipped"` and
   continue with `oomm-outcome` once the success metrics can be measured.
