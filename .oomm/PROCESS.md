# Oomm process reference

`AGENTS.md` holds the rules every request needs. This file holds the rest. Read the section a step
needs, when it needs it. The skills point here by section name.

## Models
Oomm sorts work into three classes and runs each class on a model that suits it. The choice is in
`models` in `.oomm/config.json`; `bash .oomm/oomm.sh models` shows it for each tool.

| Class | Work | Where it runs |
|-------|------|---------------|
| **deep** | discovery, spec, plan, implementation plan, breakdown, spike; hard debugging; review and security review | subagents `author`, `investigator`, `reviewer`, `security-reviewer` |
| **standard** | writing code and tests, requirements, QA, retro: most conversation | your session |
| **light** | running tests, lint and builds and reading the output; gathering facts; status, release, deploy and monitor records | subagent `runner`, or your session |

When `models.routing` is `auto` (the default) and your tool has subagents:
- **Deep documents:** do the conversational part yourself. Ask the questions and record the answers
  in *Context and decisions*. Then have `author` draft the document, giving it the work item path and
  the phase. Review its draft, put its open questions to the user, and present it for approval
  yourself.
- **Hard problems:** when the cause of a bug, a failing or flaky test, an incident or a slowdown isn't
  clear after a first look, or a fix didn't hold, give `investigator` the symptom, the evidence and
  what was tried. Then fix what it finds.
- **Mechanical runs:** have `runner` run the test, lint, build and coverage commands and report the
  failures, instead of reading long output yourself.
- Never delegate what needs the person: questions, decisions and approvals stay in your conversation.

The `[oomm]` lines name the current phase's class. The phase may be deep while you run on a lighter
model, and your tool may have no subagents (or `routing` is `advise`). Then say once, in one line, how
to switch (for example `/model opus` in Claude Code) and carry on. Never refuse or stall over the
model. In Claude Code, typing a phase's command (`/oomm-spec`) runs that turn on the phase's model.
`routing: off` turns all of this off.

## Quick start: what people say
Nobody has to learn commands. People say what they want in their own words, and the assistant works
out the rest.

| Role | Says things like |
|------|------------------|
| Product owner | "We want customers to be able to …" · "approve the spec for the export" · "what needs me?" · "did billing v2 hit its goals?" |
| Business analyst | "write the requirement for ABC-12" · "what does the refund flow do today?" · "add 'chargeback' to the glossary" |
| Developer | "let's implement the payment reminders" · "fix the login timeout" · "continue ABC-12" · "pick up ABC-9" · "we decided to use Redis, record it" |
| QA | "let's test the invoice export" · "write regression tests for login" · "log a known issue: export times out over 10k rows" |
| Tech lead | "approve the plan for ABC-12" · "review PR 42" · "oomm-sync" · "add an improvement: split the billing module" |
| DevOps | "ABC-12 is deployed to staging" · "how is the export doing in production?" · "prod is down" · "write a runbook for the queue-depth alert" |

## More commands
All are `bash .oomm/oomm.sh …`; `help` lists everything, and `<command> --help` shows one command.
- **Reports (read-only):**
  - `metrics`: cycle time, waiting for approval, time per stage, rework.
  - `audit`: who approved what, when, and in what words. Add `--csv` for auditors.
  - `status --html <file>`: the board as a web page.
  - `notify item <id>`: posts an item to Slack or Teams, when the person has a webhook set.
- `import <ticket>`: creates a work item from a Jira, GitHub Issues or Azure Boards ticket (see
  *Tracker*).
- `retier <id> <tier> --quote "<words>"`: the work turned out to be a different kind. The item
  restarts at the new tier's first phase with no approvals. Moving to a tier without approval gates the
  old one had needs someone who may approve those gates (`--by "Name <email>"`, with their words), like
  an approval.
- `wait <id> "<who: what>"`: the item is blocked on someone. `take <id>`: you are picking it up.
- `kb new <type> "<title>"`: a new register entry. `index`: regenerates the docs indexes.
- `drift` and `stale`: pages whose code changed. `detect`: finds the project's commands.

## Approvals: details
- **Relayed approvals.** When the approver isn't the person at the keyboard (they said it in Slack, a
  meeting or a call), add `--by "Name <email>" --via "<where>"`. The engine refuses `--by` someone else
  without `--via`. The pull request lists who relayed each such approval.
- **Roles.** The engine checks the approver's role against the roster. If it refuses, tell the user who
  can approve.
- **On GitHub:** approvers can also comment `/oomm approve <phase>` on the pull request.
  - If `approve` says the project records approvals only from pull request comments
    (`process.approvals_via_pr`), tell the user to push the branch, open a pull request and have the
    approver comment there.
- **Approving the release** needs the code committed first. The approval freezes the code as
  committed: the commit hook refuses code after it, and the PR check fails code changed after it.

## Expedite (production emergencies only)
This is for a hotfix when production is down and an approver says "fix it now, document after":
`expedite <id> "<reason>" --quote "<their words>"`.
- It defers the approvals before implement, so the fix can start.
- Still write a short `requirement.md` and `plan.md` as you go.
- Review, security, QA and the release approval still apply.
- The item can't be closed until an approver confirms after the fact (`confirm-expedite`). The retro
  asks for this.
- With `process.approvals_via_pr`, the pull request can't merge until an approver comments
  `/oomm confirm-expedite` on it.

## After merge
Deploy, monitor, outcome, delivery and retro happen after the item's branch is merged. Record them in
one of two ways:
- If `source_control.records_direct_to_default` is true: on the default branch (pull first). Tell the
  user to commit and push.
- Otherwise (the default, for protected branches): on a short branch from the default branch,
  `oomm/<id>-<phase>`, with a small pull request that contains only `docs/work/<id>/` changes.

`log.md` merges without conflicts, because `.gitattributes` uses git's union driver, so several such
branches are safe.

## Tracker
When `tracker.type` is set in `config.json`, each work item can be linked to a ticket:
- The link is `ticket:` in `work.md`. Ids like `ABC-123`, `GH-12` or `AB-5` link themselves.
- `import <ticket>` creates an item from a ticket and saves the ticket as `ticket.md`. `tracker link
  <id> <ticket>` links an existing item.
- As the item moves (new, advance, approve, reset, expedite), the engine comments on the ticket. For
  phases mapped in `tracker.statuses`, it also moves the ticket's status.
- The tracker never blocks the process. A `tracker:` warning means the ticket wasn't updated;
  `tracker sync <id>` retries.
- Tokens come only from each person's environment (`tracker check` tests them). Never write a token
  into a file.
- The work item, not the ticket, is the record of phase and approvals. A ticket moved by hand doesn't
  change the item.

## Where the rules are enforced
- **Every prompt** gets the person's roles, the work item it may be about, what kind of request it
  looks like, and this branch's items with their next skill. Reserved commands are routed. On first
  use in a repository, the project's commands are detected and recommended defaults are saved.
- **The assistant can't finish** while any of these is true:
  - a work item claims a phase whose earlier documents or approvals (including who approved) are
    missing;
  - its Handoff still has the placeholder;
  - an expedited item is closed unconfirmed;
  - `config.json` is invalid.
- **The AI tools' hooks** all run `.oomm/hooks/run.sh`:
  - Claude Code, Cursor, Devin and Copilot: through `.claude/settings.json`;
  - Copilot's cloud agent: through `.github/hooks/`;
  - Codex: through `.codex/hooks.json`;
  - Gemini: through `.gemini/settings.json`;
  - Antigravity: through `.agents/hooks.json`;
  - Kiro: through `.kiro/hooks/`.
- **The git pre-commit hook** runs on every commit, whatever tool or person made it. `oomm.sh setup`
  installs it, once per clone.
- **The pull request check** (`.github/workflows/oomm.yml`):
  - comments on each pull request with its status;
  - fails when code changed without the approvals, while code waits for its release approval, when
    code changed after that approval (or, for a tier without a release gate, after the item closed),
    and when a generated tool file is out of date;
  - records `/oomm approve` comments;
  - opens a daily issue listing overdue follow-ups.

  For GitLab, Azure DevOps and Bitbucket, see `.oomm/ci/examples/`.
- **Always editable:**
  - `docs/`, `.oomm/`, `.agents/`;
  - each AI tool's folder (`.claude/`, `.codex/`, `.gemini/`, `.cursor/`, `.kiro/`, `.devin/`, and in
    `.github/` the instructions, hooks, agents and skills);
  - `.gitattributes` and `CODEOWNERS`;
  - the root `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `README.md` and `CHANGELOG.md`.
- **Change the process files at the source:** edit `AGENTS.md`, `.agents/skills/` and
  `.oomm/agents/`, then run `bash .oomm/oomm.sh tools sync`, which regenerates every tool's copy.
