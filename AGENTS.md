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

## In any AI tool
- **Each request:** if the message carries `[oomm]` lines (a prompt hook adds them in Claude Code, Codex,
  Gemini CLI, Antigravity, Devin and Kiro), use them. If it doesn't, run
  `bash .oomm/oomm.sh route "<the person's message>"` **before anything else** and use what it prints.
- **Skills** are in `.agents/skills/<name>/SKILL.md` (Claude Code reads the copy in `.claude/skills/`).
  "Run the skill X" means: use your tool's skill feature, or read that file and follow it exactly. If
  `.oomm/custom/<name>.md` exists, it holds this team's additions: read it too, and follow it where the two
  differ.
- **Subagents.** `reviewer`, `security-reviewer` and `qa` (defined in `.oomm/agents/`, like `author`,
  `investigator` and `runner` below) must judge work they didn't write. Run them as subagents where your tool has them (Claude Code, Copilot, Cursor, Codex,
  Gemini CLI, Antigravity, Devin), giving them only the work item path and the base branch, never your
  opinion. Without subagents: follow that file yourself as a separate pass, judging only from the files
  and the diff, and suggest the person repeats it in a new chat for real independence.
- **Asking:** when choices are involved, ask with options and your recommendation first (your tool's
  question UI if it has one, such as AskUserQuestion; otherwise a numbered list).
- **Before you finish** a turn that changed code or work item records: if your tool has no stop hook,
  run `bash .oomm/oomm.sh check` and fix what it reports.
- **Commands** are `bash .oomm/oomm.sh …` from the repository root (on Windows, in Git Bash or WSL).

## Models: the right model for each job
Oomm sorts work into three classes and runs each on a model that fits (`models` in `.oomm/config.json`;
`bash .oomm/oomm.sh models` shows the choice for each tool):

| Class | Work | Where it runs |
|-------|------|---------------|
| **deep** | discovery, spec, plan, implementation plan, breakdown, spike; hard debugging; review and security review | subagents `author`, `investigator`, `reviewer`, `security-reviewer` |
| **standard** | writing code and tests, requirements, QA, retro: most conversation | your session |
| **light** | running tests, lint and builds and reading the output; gathering facts; status, release, deploy and monitor records | subagent `runner`, or your session |

When `models.routing` is `auto` (the default) and your tool has subagents:
- **Deep documents:** do the conversational part yourself (ask the questions, record the answers in
  *Context and decisions*), then have `author` draft the document, giving it the work item path and the
  phase. Review its draft, put its open questions to the user, and present it for approval yourself.
- **Hard problems:** when the cause of a bug, failing or flaky test, incident or slowdown isn't clear
  after a first look, or a fix didn't hold, give `investigator` the symptom, the evidence and what was
  tried; then fix what it finds.
- **Mechanical runs:** have `runner` run the test, lint, build and coverage commands and report
  failures, instead of reading long output yourself.
- Never delegate what needs the person: questions, decisions and approvals stay in your conversation.

The `[oomm]` lines name the current phase's class. If your tool has no subagents (or `routing` is
`advise`) and the phase is deep while you run on a lighter model, say once, in one line, how to switch
(for example `/model opus` in Claude Code) and carry on; never refuse or stall over the model. Typing a
phase's command (`/oomm-spec`) in Claude Code runs that turn on the phase's model. `routing: off` turns
all of this off.

## Reserved commands
These words are **reserved**. At the start of a message they always mean only this, never a feature
request, and nothing else in this project may be named with them.

| Type | What happens |
|------|--------------|
| `oomm-init` | Set up the process, or change it at any time: project details, stages on or off, team and approvers, commands, release, knowledge base. Asks questions with recommendations, with a one-question fast path. `oomm-init team`, `oomm-init stages`, `oomm-init commands` or `oomm-init docs` jump to one part. |
| `oomm-status` | The team board: all work across every branch, who it's waiting on, what needs you, what's overdue. |
| `oomm-sync` | Check the knowledge base against the code and fix what's out of date. `oomm-sync bootstrap` documents an existing codebase. |

Nobody has to know anything else. People say what they want in their own words; you work out the rest.

| Role | Says things like |
|------|------------------|
| Product owner | "We want customers to be able to …" · "approve the spec for the export" · "what needs me?" · "did billing v2 hit its goals?" |
| Business analyst | "write the requirement for ABC-12" · "what does the refund flow do today?" · "add 'chargeback' to the glossary" |
| Developer | "let's implement the payment reminders" · "fix the login timeout" · "continue ABC-12" · "pick up ABC-9" · "we decided to use Redis, record it" |
| QA | "let's test the invoice export" · "write regression tests for login" · "log a known issue: export times out over 10k rows" |
| Tech lead | "approve the plan for ABC-12" · "review PR 42" · "oomm-sync" · "add an improvement: split the billing module" |
| DevOps | "ABC-12 is deployed to staging" · "how is the export doing in production?" · "prod is down" · "write a runbook for the queue-depth alert" |

## Understanding a request
The `[oomm]` lines (from the prompt hook or `oomm.sh route`) say who is at the keyboard, the work item the
prompt **may be about** (matched by id or title words, on any branch), what kind of request it **looks
like**, and the state of this branch's items. Use them, but confirm with the user when a match is
uncertain. Then:

| They want to… | Do this |
|---------------|---------|
| ask a question about the product or code | `oomm-knowledge`: answer from `docs/` and the code. No work item. |
| log a known issue, an improvement or a decision; add to the glossary; write a runbook | `oomm-knowledge`. No work item. |
| start new work (idea, feature, bug, incident, refactor, tests) | `oomm-intake`. It searches existing work first (`oomm.sh find`), so a known item is continued, not duplicated. |
| continue, build or implement something | Find the item (`oomm.sh find <words>`), switch to its branch if needed, and run the skill for its **current** phase. |
| test something | `oomm-qa`: phase mode if the item is in qa, ad-hoc mode otherwise (see out-of-phase below). |
| review something | `oomm-review`: phase mode if the item is in review, ad-hoc otherwise. |
| approve something | Find the item and gate; record it with `oomm.sh approve … --quote` (see *Approvals*). |
| ship or release something ("is it ready to ship?", "write the release notes") | `oomm-release` for the item; out-of-phase rule if it isn't at release yet. |
| report a deploy, an incident or production behaviour | `oomm-deploy` / `oomm-monitor` for the item; `oomm-intake` as a hotfix for an incident. |
| ask whether something can be done ("can we…?", "is it possible…", "how long would…") | `oomm-intake`, usually as a spike. |
| know where things stand | `oomm-status`. |

**The out-of-phase rule.** When someone asks for something the item's phase can't do yet ("test the
export" while it's in implement; "implement it" while the spec isn't approved), don't skip phases and
don't refuse. Say where it is and what's left before that step, then offer what *can* be done now:
- *test it* → test what exists now in ad-hoc mode (a report, no phase change), or a `test` item for new
  automated tests;
- *implement it* → do the current phase (write or finish the document), present it for approval, and
  start coding once it's approved; or, for a production emergency, ask an approver about *expedite*;
- *review it* → an informal ad-hoc review now; the formal one happens at review;
- *release or deploy it* → list what's missing from review, security, QA and release.

## The process
Any work request follows this process **whether or not the person mentions it**. Start it yourself;
don't wait to be asked.

- Each piece of work is a **work item**: `docs/work/<id>/`. `work.md` holds the tier, branch, phase,
  owner, who it's waiting on, approvals, decisions and handoff; `log.md` is its history. The other files
  are the outputs of each phase. A new session or another person continues from these files.
- The **tier** (kind of work) decides the **phases**: initiative, feature, bug, tech, hotfix, spike,
  test (automated tests only; may only change test files) and trivial. Tiers, phases and gates
  (⛔ = waits for an approval) are set in `config.json`. `.oomm/oomm.sh process` prints the whole process
  on one page: each tier's stages, who does and approves each stage, the team and their roles (a person
  can have several), and where each kind of document goes.
- Each phase has a skill and an output:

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
`.oomm/oomm.sh` (`help` lists everything):
- `find <words>`: find work items on any branch by id or title words. `status [<id>]`: board or one
  item; `status --due`: what's overdue.
- Before planning, coding or reviewing an item: `oomm.sh related <id>` lists the docs pages and past work
  items that share its code; read those instead of browsing `docs/`.
- Reports (read-only): `metrics` (cycle time, waiting for approval, time per stage, rework), `audit` (who
  approved what, when and in what words; `--csv` for auditors), `status --html <file>` (the board as a web
  page). `notify item <id>` posts an item to Slack or Teams when the person has a webhook set.
- `new <id> <tier> "<title>"`: create a work item (intake). `import <ticket>` creates one from a Jira,
  GitHub Issues or Azure Boards ticket (see *Tracker*).
- `advance <id> "<note>"`: finish the current phase. It refuses if the phase's document is missing or
  its approval isn't recorded, and prints the next skill. `advance <id> --to <phase>` catches up
  several phases (adopting existing work); each one still needs its document and approval.
- If `advance` or `approve` prints **STOP**, the next phase belongs to another role: write the
  Handoff, tell the user who to notify, and stop unless the user says they'll do it themselves.
- `reset <id> <phase> "<reason>"`: something approved has to change. It reopens the item at that phase
  and clears that approval and every later one. Use it when a document changes after approval, when
  code must change after the release was approved, or when a stage turns out to be wrong.
- `retier <id> <tier> --quote "<words>"`: the work is a different kind than first thought. The item
  restarts at the new tier's first phase with no approvals. A tier that skips approval gates the old one
  had needs someone who may approve them (`--by "Name <email>"`, their words), like an approval.
- `wait <id> "<who: what>"`, `take <id>`, `kb new`, `index`, `drift`, `stale`, `detect`: see below.

### Approvals
At a gate, present the document, run `wait <id> "<approver roles>: approve <phase>"`, and **stop**.
When an allowed person approves, run
`approve <id> <phase> --quote "<their exact words>"`, adding `--by "Name <email>" --via "<where>"` when
the approver isn't the person at the keyboard (they said it in Slack, a meeting or a call); the engine
refuses `--by` someone else without `--via`, and the pull request lists who relayed each such approval. The engine
checks the approver's role against the roster, records who, how and their words, and advances. If it
refuses, tell the user who can approve. **Never approve without a person's words saying so**, and never
put words in their mouth. On GitHub, approvers can also comment `/oomm approve <phase>` on the pull
request. If `approve` says this project records approvals only from pull request comments
(`process.approvals_via_pr`), tell the user to push the branch, open a pull request and have the approver
comment there.

### Expedite (production emergencies only)
For a hotfix when production is down and an approver says "fix it now, document after":
`expedite <id> "<reason>" --quote "<their words>"`. It defers the approvals before implement, so the
fix can start. Still write short `requirement.md` and `plan.md` as you go; review, security, QA and the
release approval still apply. The item can't be closed until an approver confirms after the fact
(`confirm-expedite`), which the retro asks for. With `process.approvals_via_pr`, the pull request can't
merge until an approver comments `/oomm confirm-expedite` on it.

### After merge
Deploy, monitor, outcome, delivery and retro happen after the item's branch is merged. Record them:
- if `source_control.records_direct_to_default` is true: on the default branch (pull first), and tell
  the user to commit and push;
- otherwise (the default, for protected branches): on a short branch from the default branch,
  `oomm/<id>-<phase>`, with a small pull request containing only `docs/work/<id>/` changes.
`log.md` merges without conflicts (`.gitattributes` uses git's union driver), so several such branches
are safe.

### Tracker
When `tracker.type` is set in `config.json`, each work item can be linked to a ticket (`ticket:` in
`work.md`; ids like `ABC-123`, `GH-12` or `AB-5` link themselves). `import <ticket>` creates an item from
a ticket and saves it as `ticket.md`; `tracker link <id> <ticket>` links an existing one. As the item
moves (new, advance, approve, reset, expedite), the engine comments on the ticket and, for phases mapped
in `tracker.statuses`, moves its status. This never blocks the process: a `tracker:` warning means the
ticket wasn't updated (`tracker sync <id>` retries). Tokens come only from each person's environment
(`tracker check` tests them); never write a token into a file. The work item, not the ticket, is the
record of phase and approvals: a ticket moved by hand doesn't change the item.

## Working as a team
- **The repository is the shared memory; the chat isn't.** Anything decided in conversation, a meeting
  or a message goes into the work item's *Context and decisions* table (what, who, when, source), or
  into an ADR if it's significant. If it isn't written down, the team doesn't know it.
- **Handoff.** Every time the engine changes an item it sets *Next step* to `<fill in before stopping>`.
  Before you stop (end of a session, waiting on someone, passing it on), rewrite *Handoff*: state, next
  step, open questions, what to watch out for. The stop hook (and `oomm.sh check`) won't accept the placeholder.
  Run `oomm.sh wait` when it's blocked on someone.
- **Visible work.** Remind the user to push the branch after intake and at each handoff, and suggest a
  draft PR early; `oomm-status` reads every pushed branch and the PR check shows the item's state.
- **Roles.** In team mode, the `[oomm]` lines say who is at the keyboard and their roles. Help everyone
  with anything, but only approvers can approve, and each phase has a usual owner
  (`team.phase_owners`). When the next phase belongs to someone else, write the handoff and say who to
  tell.
- **Picking up work:** `oomm.sh find` or `oomm.sh status <id>` finds it on any branch; switch to its
  branch, run `oomm.sh take <id>`, read *Handoff* and *Context and decisions* first. Change an item's
  records only on its own branch (the engine warns you otherwise), except after merge (above).

## Knowledge base (`docs/`, map in `docs/README.md`)
- **Read before you design or change anything:** the feature, flow, architecture, data-model and API
  pages for the area, the ADRs, and the open known issues. If a page disagrees with the code, trust the
  code and fix the page.
- **Update it in the same change as the code.** The plan lists the pages affected (*Knowledge base
  impact*), implement updates them, the reviewer and `oomm.sh drift` check them, and release confirms.
  Work items are history; anything that stays true is promoted into the living docs at release.
- **Registers:** one file per entry, created with `oomm.sh kb new <type> "<title>"`. The types and their
  folders (adr, known-issue, improvement, flow, feature, api, runbook, and any the team added) are in
  `knowledge.types` in `config.json`.
  Defects found but not fixed go to known issues; follow-ups and tech debt go to improvements;
  significant decisions get an ADR.
- Diagrams in Mermaid; cite code as `path:line`; every living page has `owner`, `sources` and
  `last_reviewed` front matter.

## Rules
- **Tier:** when unsure, pick the higher one. Say the tier and why in one line; the user can change it
  (`oomm.sh retier`).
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

## Enforcement (the same rules in every tool)
- **Code changes are blocked** (file edits, and shell commands that write files) unless the branch has a
  work item whose approvals before `implement` are all recorded. Spikes may change code (throwaway);
  `test` items may change only test files; initiatives never change code. After the release is
  approved, code is frozen until `oomm.sh reset`. Git-ignored and temporary files are never blocked.
- **Every prompt** gets the person's roles, the work item it may be about, what kind of request it looks
  like and this branch's items with their next skill, and the reserved commands are routed. On first
  use in a repository the project's commands are detected and recommended defaults saved.
- **The assistant can't finish** while a work item claims a phase whose earlier documents or approvals
  (including who approved) are missing, its Handoff still has the placeholder, an expedited item is
  closed unconfirmed, or `config.json` is invalid.
- **Where it's enforced:** the AI tools' hooks, all running `.oomm/hooks/run.sh` (Claude Code, Cursor,
  Devin and Copilot through `.claude/settings.json`; Copilot's cloud agent through `.github/hooks/`;
  Codex through `.codex/hooks.json`; Gemini through `.gemini/settings.json`; Antigravity through
  `.agents/hooks.json`; Kiro through `.kiro/hooks/`); the **git pre-commit hook** for every commit,
  whatever tool or person made it (`oomm.sh setup` installs it, once per clone); and the **pull request
  check**, which also fails while code waits for its release approval, when code changed after it, and
  when a generated tool file is out of date.
- Always editable: `docs/`, `.oomm/`, `.agents/`, each AI tool's folder (`.claude/`, `.codex/`, `.gemini/`,
  `.cursor/`, `.kiro/`, `.devin/`, `.github/` instructions, hooks, agents and skills), `.gitattributes`,
  `CODEOWNERS`, and the root `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `README.md` and `CHANGELOG.md`.
- **Change the process files at the source:** `AGENTS.md`, `.agents/skills/`, `.oomm/agents/`, then
  `bash .oomm/oomm.sh tools sync` regenerates every tool's copy.
- **On GitHub** (`.github/workflows/oomm.yml`): each pull request gets a status comment and a check
  that fails when code changed without the approvals; `/oomm approve` comments record approvals; a daily
  issue lists overdue follow-ups. GitLab, Azure DevOps and Bitbucket: `.oomm/ci/examples/`.
<!-- oomm:process:end -->
