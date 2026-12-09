---
name: oomm-discovery
description: Oomm discovery phase for an initiative. Use when someone brings a business or product idea - "we want to…", "what if customers could…", "is it worth building…", "should we…?" - or an initiative's phase is discovery. Turns a business idea into a problem statement, users, business value, measurable success metrics, options and a go / no-go recommendation, then waits for approval.
---

# Discovery (initiative)

Discovery decides **whether** to do this and what success looks like, before anyone designs anything.

**Drafting on the deep model** (*Models* in `.oomm/PROCESS.md`): ask your questions and record the answers
in *Context and decisions* first; then, where your tool has subagents, have `author` write the draft
(give it `docs/work/<id>/` and `discovery`), check it against this skill, put its open questions to the person
and carry on from the gate. Without subagents, write it yourself.

1. Interview the requester, a few questions at a time (with options, your
   recommendation first), until you can fill the template without guessing:
   - What problem, for whom, and how do they cope today? What evidence shows it's real?
   - What business outcome do we want, and how will we measure it (baseline and target)?
   - Constraints: deadline, budget, compliance or regulation, platforms, teams.
   - Who decides, who is affected, who must be consulted?
2. Research what you can yourself: `docs/product/`, existing features and code, `docs/improvements/`
   (has this been proposed?), and data the user points you to.
3. Copy `docs/work/_templates/discovery.md` into the work item and fill it in:
   - **Success metrics** measurable, with baseline, target, source and date. `outcome` checks them.
   - **Options** include *do nothing* and *buy or reuse* as well as *build*.
   - **Assumptions and risks**, each with a cheap way to test it (often a `spike`).
   - **Sizing**: a rough T-shirt size with its basis. Not a commitment.
4. **Gate.** Summarise the problem, recommended option, success metrics, biggest risks and your
   go / no-go recommendation; point to the file. Run `oomm.sh wait <id> "<approver roles>: decide go / no-go"`
   and **stop**.
5. **Go:** `oomm.sh approve <id> discovery --quote "<their words>"` (see *Approvals* in `AGENTS.md`), then continue with the
   skill it prints. **No-go:** record the reason in the *Decision* line and *Context and decisions*,
   add an entry to `docs/improvements/` (`status: rejected`) so the idea and the reason aren't lost, add
   a line to `docs/work/LEARNINGS.md`, then `oomm.sh reset <id> retro "no-go"` and
   `oomm.sh advance <id> "Closed: no-go"` after writing a short `retro.md`.
   **Test first:** propose spike work items and wait.
