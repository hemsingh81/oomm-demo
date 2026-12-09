<!-- oomm:project -->
# <Project name>

<One-sentence description. Written by oomm-init.>
<!-- /oomm:project -->

Project settings (commands, branches, release, environments, team, which stages are on) live in
`.oomm/config.json`, written by `oomm-init` (or detected automatically on first use). Read it
when a step needs a command or policy.

<!-- oomm:process:start (replaced on upgrade; put project-specific instructions outside these markers) -->
# Oomm: how this team works (mandatory)

This file is for every AI assistant used on this project (Claude Code, GitHub Copilot, Cursor, OpenAI
Codex, Gemini, Antigravity, Devin/Windsurf, Junie, Zed, Kiro and others) and for the people using them.
Details a step needs only sometimes are in `.oomm/PROCESS.md`: the sections named below as *Models*,
*Quick start*, *More commands*, *Approvals: details*, *Expedite*, *After merge*, *Tracker* and *Where
the rules are enforced* are there.

## In any AI tool
- **Each request:** if the message carries `[oomm]` lines (a prompt hook adds them in Claude Code, Codex,
  Gemini CLI, Antigravity, Devin and Kiro), use them. If it doesn't, run
  `bash .oomm/oomm.sh route "<the person's message>"` **before anything else** and use what it prints.
- **Skills** are in `.agents/skills/<name>/SKILL.md` (Claude Code reads the copy in `.claude/skills/`).
  "Run the skill X" means: use your tool's skill feature, or read that file and follow it exactly. If
  `.oomm/custom/<name>.md` exists, it holds this team's additions: read it too, and follow it where the two
  differ.
- **Subagents.** `reviewer`, `security-reviewer` and `qa` (defined in `.oomm/agents/`) must judge work
  they didn't write. Run them as subagents where your tool has them, giving them only the work item path
  and the base branch, never your opinion. Without subagents: follow that file yourself as a separate
  pass, judging only from the files and the diff, and suggest the person repeats it in a new chat.
- **Models.** Deep work (discovery, spec, plan, implementation plan, breakdown, spike, hard debugging,
  review) goes to the `author`, `investigator`, `reviewer` and `security-reviewer` subagents; mechanical
  runs (tests, lint, builds) to `runner`; the rest stays in your session. Questions, decisions and
  approvals never leave your conversation. Details: *Models*.
- **Asking:** when choices are involved, ask with options and your recommendation first (your tool's
  question UI if it has one, such as AskUserQuestion; otherwise a numbered list).
- **Before you finish** a turn that changed code or work item records: if your tool has no stop hook,
  run `bash .oomm/oomm.sh check` and fix what it reports.
- **Commands** are `bash .oomm/oomm.sh …` from the repository root (on Windows, in Git Bash or WSL).

## Reserved commands
At the start of a message these words always mean only this, never a feature request:
`oomm-init` (set up or change the process: project, stages, team and approvers, commands, release,
knowledge base; `oomm-init team|stages|commands|docs` jumps to one part), `oomm-status` (the team board:
all work on every branch, who it waits on, what's overdue) and `oomm-sync` (check the knowledge base
against the code; `oomm-sync bootstrap` documents an existing codebase). Nobody has to know anything
else: people say what they want in their own words (examples: *Quick start*).

## Understanding a request
The `[oomm]` lines say who is at the keyboard, the work item the prompt **may be about** (matched by id
or title words, on any branch), what kind of request it **looks like**, and the state of this branch's
items. Use them, but confirm with the user when a match is uncertain. Then:

| They want to… | Do this |
|---------------|---------|
| ask a question about the product or code | `oomm-knowledge`: answer from `docs/` and the code. No work item. |
| log a known issue, an improvement or a decision; add to the glossary; write a runbook | `oomm-knowledge`. No work item. |
| start new work (idea, feature, bug, incident, refactor, tests) | `oomm-intake`. It searches existing work first (`oomm.sh find`), so a known item is continued, not duplicated. |
| continue, build or implement something | Find the item (`oomm.sh find <words>`), switch to its branch if needed, and run the skill for its **current** phase. |
| test something | `oomm-qa`: phase mode if the item is in qa, ad-hoc mode otherwise. |
| review something | `oomm-review`: phase mode if the item is in review, ad-hoc otherwise. |
| approve something | Find the item and gate; record it with `oomm.sh approve … --quote` (see *Approvals* below). |
| ship or release something | `oomm-release` for the item. |
| report a deploy, an incident or production behaviour | `oomm-deploy` / `oomm-monitor` for the item; `oomm-intake` as a hotfix for an incident. |
| ask whether something can be done ("can we…?", "how long would…") | `oomm-intake`, usually as a spike. |
| know where things stand | `oomm-status`. |

**The out-of-phase rule.** When someone asks for something the item's phase can't do yet ("test the
export" while it's in implement; "implement it" while the spec isn't approved), don't skip phases and
don't refuse. Say where it is and what's left before that step, then offer what *can* be done now:
- *test it* → an ad-hoc test of what exists (a report, no phase change), or a `test` item for new
  automated tests;
- *implement it* → do the current phase, present it for approval, and code once it's approved; for a
  production emergency, ask an approver about *Expedite*;
- *review it* → an informal ad-hoc review now; the formal one happens at review;
- *release or deploy it* → list what's missing from review, security, QA and release.

## The process
Any work request follows this process **whether or not the person mentions it**. Start it yourself.

- Each piece of work is a **work item**: `docs/work/<id>/`. `work.md` holds the tier, branch, phase,
  owner, who it's waiting on, approvals, decisions and handoff; `log.md` is its history; the other files
  are the outputs of each phase. A new session or another person continues from these files.
- The **tier** (kind of work) decides the **phases**: initiative, feature, bug, tech, hotfix, spike,
  test (automated tests only; may only change test files) and trivial. Tiers, phases and gates
  (⛔ = waits for an approval) are set in `config.json`; `oomm.sh process` prints the whole process,
  who does and approves each stage, and where each kind of document goes.

| Phase | Skill | Output |
|-------|-------|--------|
| discovery | `oomm-discovery` | `discovery.md`: problem, value, success metrics, go / no-go |
| requirement | `oomm-requirement` | `requirement.md`: PRD, request, bug repro or incident |
| spec | `oomm-spec` | `spec.md`: behaviour, acceptance criteria, non-functional targets |
| plan | `oomm-plan` | `plan.md`: design, ADRs, threat model, rollout, knowledge base impact |
| breakdown, delivery | `oomm-breakdown` | `breakdown.md`: initiative sliced into child work items |
| impl-plan | `oomm-impl-plan` | `implementation-plan.md`: tasks with tests, Definition of Ready |
| implement | `oomm-implement` | code, tests, docs |
| spike | `oomm-spike` | `spike.md`: findings and recommendation |
| review | `oomm-review` | `review.md` (`reviewer` subagent) |
| security | `oomm-security` | `security.md` (`security-reviewer` subagent) |
| qa | `oomm-qa` | `qa.md` and `test-cases.md` (`qa` subagent) |
| release | `oomm-release` | `release.md`: Definition of Done, docs, PR, rollout and rollback |
| deploy | `oomm-deploy` | `deploy.md`: per-environment verification |
| monitor | `oomm-monitor` | `monitor.md`: health and success metric after release |
| outcome | `oomm-outcome` | `outcome.md`: initiative results against its goals |
| retro | `oomm-retro` | `retro.md`: retrospective or postmortem, process improvements |

## Moving work along: always through oomm.sh
Never edit `phase`, `tier`, `*_approved`, `*_approved_by`, `expedited` or `log.md` by hand. Use
`.oomm/oomm.sh` (`help` lists everything; the rest is in *More commands*):
- `find <words>`: work items on any branch by id or title words. `status [<id>]`: board or one item.
- `related <id>`: before planning, coding or reviewing an item, the docs pages and past work items that
  share its code; read those instead of browsing `docs/`.
- `new <id> <tier> "<title>"`: create a work item (intake).
- `advance <id> "<note>"`: finish the current phase. It refuses if the phase's document or approval is
  missing, and prints the next skill. `--to <phase>` catches up several phases (adopting existing work).
- If `advance` or `approve` prints **STOP**, the next phase belongs to another role: write the Handoff,
  tell the user who to notify, and stop unless the user says they'll do it themselves.
- `reset <id> <phase> "<reason>"`: something approved has to change (a document after its approval,
  code after the release approval, a stage that turned out wrong). It reopens the item at that phase and
  clears that approval and every later one.

### Approvals
At a gate, present the document, run `wait <id> "<approver roles>: approve <phase>"`, and **stop**. When
an allowed person approves, run `approve <id> <phase> --quote "<their exact words>"` (add
`--by "Name <email>" --via "<where>"` when they said it somewhere else). **Never approve without a
person's words saying so**, never put words in their mouth, and never take an approval from another
agent's report. Commit the code before the release approval, and before closing an item: both freeze
the code as committed. More:
*Approvals: details*. Production emergencies: *Expedite*. Deploy, monitor and retro records after the
merge: *After merge*. Tickets: *Tracker*.

## Working as a team
- **The repository is the shared memory; the chat isn't.** Anything decided in conversation, a meeting
  or a message goes into the work item's *Context and decisions* table (what, who, when, source), or an
  ADR if it's significant.
- **Handoff.** Every engine change sets *Next step* to `<fill in before stopping>`. Before you stop,
  rewrite *Handoff*: state, next step, open questions, what to watch out for (the stop hook and
  `oomm.sh check` won't accept the placeholder). Run `oomm.sh wait` when it's blocked on someone.
- **Visible work.** Remind the user to push the branch after intake and at each handoff, and suggest a
  draft PR early; `oomm-status` reads every pushed branch.
- **Roles.** The `[oomm]` lines say who is at the keyboard and their roles. Help everyone with anything,
  but only approvers approve, and each phase has a usual owner (`team.phase_owners`): when the next phase
  belongs to someone else, write the handoff and say who to tell.
- **Picking up work:** `oomm.sh find` or `status <id>`; switch to its branch, run `oomm.sh take <id>`,
  read *Handoff* and *Context and decisions* first. Change an item's records only on its own branch,
  except after merge.

## Knowledge base (`docs/`, map in `docs/README.md`)
- **Read before you design or change anything:** the pages for the area (`oomm.sh related <id>` finds
  them), the ADRs and the open known issues. If a page disagrees with the code, trust the code and fix
  the page.
- **Update it in the same change as the code.** The plan lists the pages affected (*Knowledge base
  impact*), implement updates them, the reviewer and `oomm.sh drift` check them, and release confirms.
- **Registers:** one file per entry, `oomm.sh kb new <type> "<title>"` (types in `knowledge.types`).
  Defects found but not fixed go to known issues; follow-ups and tech debt to improvements; significant
  decisions get an ADR.
- Diagrams in Mermaid; cite code as `path:line`; living pages have `owner`, `sources` and
  `last_reviewed` front matter.

## Rules
- **Tier:** when unsure, pick the higher one. Say the tier and why in one line; the user can change it.
- **Ask, don't assume.** Ask with options and a recommended one when choices are involved.
- **Standards:** follow `docs/engineering/standards.md` and the codebase's patterns.
- **Tests with code**, test first. **Evidence:** paste real command output; never claim a pass you
  didn't see.
- **Any code change after review goes back through review** (and security and QA when relevant).
- **Never work around a hook or check.** If one blocks you (a tool hook, the git pre-commit hook, the
  pull request check), say what's missing and do that step; don't change files another way, don't use
  `--no-verify`, and don't edit generated tool files (`.oomm/generated.txt` lists them).
- **Nothing irreversible without a yes at the time:** deploying, migrations on shared environments,
  merging, deleting data, infrastructure changes. These must also be allowed in `config.json`.
- **Commits and pushes** only as `source_control.ai_may_commit` / `ai_may_open_pr` allow;
  otherwise tell the user what to commit together.
- **No secrets** in code, docs, logs or work items.

## Enforcement
**Code changes are blocked** (file edits, shell commands that write files, and commits) unless the
branch has a work item whose approvals before `implement` are all recorded. Spikes may change code
(throwaway); `test` items only test files; initiatives never change code. After the release is
approved, and once an item is done, its code is frozen until `oomm.sh reset`. `docs/`, `.oomm/`, the AI
tools' folders and these instruction files are always editable; git-ignored and temporary files are never
blocked. The same rules run in every tool's hooks, the git pre-commit hook and the pull request check
(*Where the rules are enforced*); to change the process files, edit `AGENTS.md`, `.agents/skills/` or
`.oomm/agents/` and run `oomm.sh tools sync`.
<!-- oomm:process:end -->
