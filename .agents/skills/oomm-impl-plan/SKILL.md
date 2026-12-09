---
name: oomm-impl-plan
description: Oomm implementation plan phase. Use when someone says "break it into tasks", "write the implementation plan", "what's the test plan?", or a work item's phase is impl-plan. Breaks an approved technical plan into ordered, file-level tasks - code, tests, migrations, observability, docs - each with its test, maps every acceptance criterion to tests, and checks the Definition of Ready. Then waits for approval.
---

# Implementation plan

**Drafting on the deep model** (*Models* in `.oomm/PROCESS.md`): ask your questions and record the answers
in *Context and decisions* first; then, where your tool has subagents, have `author` write the draft
(give it `docs/work/<id>/` and `impl-plan`), check it against this skill, put its open questions to the person
and carry on from the gate. Without subagents, write it yourself.

1. Read the approved `plan.md`, `spec.md` and the code they touch.
2. Copy `docs/work/_templates/implementation-plan.md` and fill it in:
   - **File changes:** every file to add, change or delete.
   - **Tasks:** small, ordered so the build passes after each, each naming its test. For a bug, task 1
     is a regression test that fails before the fix. Include the non-code tasks: migrations, flags,
     config, logs, metrics, alerts, runbooks, contract and **knowledge-base updates from the plan's
     *Knowledge base impact***, CHANGELOG.
   - **Test plan:** every acceptance criterion (or the bug) and non-functional target mapped to a test
     or check.
   - **Rollout order** if anything must happen in sequence.
3. If the breakdown shows the design is wrong: update `plan.md`, `oomm.sh reset <id> plan "<why>"`,
   explain, and ask for approval again.
4. **Definition of Ready** (`docs/engineering/standards.md`): record it; raise anything not ready.
5. **Gate.** Summarise task count, files, test coverage of the criteria, anything not ready.
   `oomm.sh wait <id> "<approver roles>: approve implementation plan"` and **stop**.
6. On approval: `oomm.sh approve <id> impl-plan --quote "<their words>"`; continue with the skill it prints.
