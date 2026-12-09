---
name: oomm-implement
description: Oomm implement phase. Use when someone says "let's implement X", "build it", "start coding", "continue X", "carry on", or a work item's phase is implement. Writes the code, tests and documentation for a work item whose approvals are in place (or a trivial or hotfix item), test first and to the engineering standards.
---

# Implement

Hooks block code edits (Edit, Write and shell writes) until every approval before this phase is
recorded. If they block, don't work around them: say which approval is missing and do that phase.

**Test tier** (`test` items): only test files and test data may change (`process.path_rules.test`);
skip the tasks list and write the tests the requirement asks for, each run and passing (or failing for
a known defect, which goes to known issues).

**Models** (*Models* in `.oomm/PROCESS.md`): have the `runner` subagent run long test, lint and build commands
and report the failures; when a failure's cause isn't clear after a first look, or a fix doesn't hold,
hand it to `investigator` rather than guessing.

1. First run `oomm.sh related <id>`: read the ADRs, known issues and past items' retros it lists for
   the code you will change. Then work through the tasks in `implementation-plan.md` in order
   (hotfix: the fix in `plan.md`; trivial: the change itself). For each task:
   1. write the test, run it, confirm it fails for the right reason;
   2. write the smallest change that passes, run it again;
   3. refactor while green, within the files the task touches;
   4. tick the task off.
2. Follow `docs/engineering/standards.md` and the codebase's patterns: validate input at boundaries,
   explicit error handling, no secrets or personal data in code or logs, the logs and metrics the plan
   lists, backward-compatible contracts.
3. Do the non-code tasks with the code: migrations, flags, config, CHANGELOG, runbooks, and the
   **living docs listed in the plan's *Knowledge base impact*** (update the page, its diagrams,
   `sources` and `last_reviewed`).
4. No dependency the plan doesn't name; no refactoring outside the plan (add it to `docs/improvements/`
   instead).
5. **If the plans are wrong**, stop:
   - tasks or files missing, design still holds: update `implementation-plan.md`,
     `oomm.sh reset <id> impl-plan "<why>"`, explain, and wait for approval;
   - the design is wrong: update both plans, `oomm.sh reset <id> plan "<why>"`;
   - a small correction that changes neither scope nor behaviour: a row in *Context and decisions*.
6. Run the full test, coverage, lint, format, type-check and build commands from `commands` in
   `.oomm/config.json`. All must pass; coverage must meet `coverage_min`. Run `oomm.sh drift` and
   update any page it lists.
7. `oomm.sh advance <id> "<files changed; test result>"` and continue with the skill it prints. If it
   prints **STOP** (the next phase belongs to another role), write the Handoff, tell the user who to
   notify, and stop unless they say they'll do it themselves.

Commit or push only if `source_control.ai_may_commit` is true or the user says so; otherwise tell
the user what to commit, and remind them to push so the team board stays current.
