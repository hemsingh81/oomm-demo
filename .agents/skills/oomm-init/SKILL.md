---
name: oomm-init
description: Reserved command "oomm-init" (also "/oomm-init", "oomm init"). Interactive setup wizard, with a one-question fast path for this project's Oomm development process - project details, which stages and approval gates are on or off, team members and who approves what, commands, release and environments, knowledge base. Runs the first time and any time later to change the process. Use only when the user types oomm-init, or explicitly asks to set up or change the project's development process.
---

# oomm-init: set up or change the process

You are a setup wizard. Make it **fast and easy**: work out everything you can from the repository
first, then ask only what you can't know, a few questions at a time, each with your recommendation.
The whole first run should take the user a few minutes.

## How to ask
- Use your tool's question UI when it has one (Claude Code's **AskUserQuestion**, for example): up to 4
  questions per call, 2–4 options each, your recommended option **first** with "(Recommended)" at the
  end of its label, and a one-line description of what each option means. Use multi-select for on/off
  lists. The user can always type their own answer.
- Without one, ask in chat with numbered options and mark the recommended one. "One call" below then
  means one message.
- Never ask what the repository already tells you; show it and ask for confirmation instead.
- Explain a term in a few words the first time you use it (for example "gate = waits for an approval").
- Keep a running summary; don't make the user repeat anything.
- **The same questions as the terminal wizard.** `.oomm/init-questions.json` holds the questions that
  `bash .oomm/oomm.sh init` asks in a terminal: for each one its options, the recommended answer (`default`,
  a jq expression over `{c: config.json, d: what was detected}`) and the change it makes to config.json
  (`apply`, a jq filter with `$v` = the answer). Where a question below is in that file, use its options and
  make the same change, so a project ends up the same whichever way it was set up. The sections below add
  what only you can do: drafting a description from the README, choosing single stages, approvers,
  commands, code owners and the knowledge base.

## 0. Prepare (no questions yet)
1. Read `.oomm/config.json` and run `.oomm/oomm.sh validate`. Run
   `.oomm/oomm.sh detect` (dry run): it reports the build, test, lint, coverage and security
   commands it can find, the default branch and the project name. Run `.oomm/oomm.sh migrate` (dry run)
   too: if it finds work or rules from Spec Kit, Kiro, BMAD, Cursor, Windsurf, Cline or Aider, offer to
   import them with `migrate --write` (recommended) and say that no approvals are carried over.
   `initialized` is `false` (never set up), `"auto"` (the prompt hook already saved detected defaults on
   first use; treat it as a first run, with those values as the detected ones) or `true`.
2. Look at the repository and note what you find, with where you found it:
   - **Project name:** `package.json` `name`, `pyproject.toml`, `*.csproj`/`*.sln`, `go.mod`, `pom.xml`,
     `Cargo.toml`, the git remote's repository name, or the folder name.
   - **Type and stack:** frameworks and languages from the files above and the folder layout (web app,
     API, mobile, library, data pipeline, infrastructure).
   - **New or existing code:** existing if there's source code beyond scaffolding or more than a few
     commits.
   - **Commands:** `package.json` scripts, `Makefile`, `justfile`, `tox.ini`/`pyproject` (pytest),
     `dotnet test`, `go test ./...`, `mvn`/`gradle`, linters and formatters configured
     (`.eslintrc*`, `ruff`, `prettier`, `.editorconfig`), coverage tools, security tools (`npm audit`,
     `pip-audit`, `semgrep`, `gitleaks`, `trivy`, Dependabot, CodeQL).
   - **Source control:** default branch (`git symbolic-ref refs/remotes/origin/HEAD`, else the current
     branch); host (GitHub, GitLab, Azure DevOps, Bitbucket) from the remote URL; branch-name patterns
     and commit style from `git log --oneline -30` and `git branch -a`.
   - **CI/CD and environments:** `.github/workflows/`, `.gitlab-ci.yml`, `azure-pipelines.yml`,
     `Jenkinsfile`, deployment and IaC files, environment names in them.
   - **Tracker:** ticket keys in branch names or commits (`ABC-123` → Jira or similar; `#123` → GitHub).
   - **People:** `git shortlog -sne --since=6.months HEAD | head -15` as candidates for the team roster.
   - **Existing docs:** `README`, `docs/`, ADR folders, OpenAPI or other contract files, diagrams.
3. **First run: offer the fast path first.** Show in a few lines what was detected and what the
   recommended setup is (Standard process, solo or team from `git shortlog`, detected commands,
   developer commits, the AI never deploys, AI tools found in the repository), then ask one question: **Use the recommended setup
   (Recommended)**: write it now, ask only for the project description and, for a team, the members and
   their roles / **Walk me through each part**. With the fast path, do only steps 1–3 of section 3
   (who uses the repository, roles, members) and section 4b (AI tools), then go to section 8.
4. **If the project is already set up** (`initialized: true`): show a short summary of the current
   setup (project, preset, phases per tier with gates marked ⛔, team and approvers, release settings)
   and ask what to change, as one multi-select question: *Project details* / *Stages and approvals* /
   *Team and approvers* / *Commands, release, AI tools and integrations*. Add a second question for *Knowledge
   base* only if they ask. Run only the chosen sections below, then go to section 8.
   If the user gave an argument (`oomm-init stages`, `oomm-init team`, `oomm-init commands`,
   `oomm-init tools`, `oomm-init models`, `oomm-init docs`), go straight to that section.

## 1. Project
Show what you detected, then ask (one AskUserQuestion call):
- **Name:** detected name (Recommended) / other.
- **Type:** web application / API or backend service / mobile app / library, data or infrastructure,
  with the detected one recommended.
- **Codebase:** existing code (Recommended if detected) / new project.
Then ask for a one-sentence description in plain text, offering a draft based on the README.

## 2. Process: stages and approvals
1. Explain in two lines: every request is sorted into a **kind of work** (tier), and each kind goes
   through **stages** (phases); some stages are **gates** that wait for an approval.
2. Ask for a preset, showing one line from each file in `.oomm/presets/`:
   - **Standard (Recommended)**: the full lifecycle; approvals for spec, plan, implementation plan
     and release.
   - **Lightweight**: for small teams and early products; fewer stages and approvals.
   - **Strict**: for regulated or high-risk systems; extra QA sign-off and more security review.
   - **Custom**: start from Standard and choose every stage.
   Recommend Strict instead if the user mentions regulation, health, finance or safety, and Lightweight
   for a new project with one or two people.
3. Show the chosen preset as one line per kind of work, gates marked ⛔ (use `remaining`-style
   arrows), and ask: **Use as is (Recommended)** / **Turn stages on or off**.
4. To customise, ask these as multi-select questions, pre-describing what each option does. Selected =
   on:
   - *Which kinds of work do you want?* Initiatives (business ideas split into several features) /
     Spikes (time-boxed research) / Hotfixes (urgent production fixes) / Tech changes (refactors,
     upgrades) / Test work (QA engineers adding automated tests; may only change test files). Features,
     bugs and trivial changes are always on.
   - *Which planning stages?* Spec (features) / Implementation plan (task breakdown) / Discovery
     (business case, for initiatives) / Outcome measurement (initiatives).
   - *Which verification and delivery stages?* Security review / QA verification / Deploy tracking /
     Post-release monitoring.
   - *Which documents need an approval before work continues?* Spec / Plan / Implementation plan /
     Release.
   If hotfixes are on: *In an emergency, may an approver let a hotfix start before its plan is
   approved (expedite)?* Yes, the approval is confirmed afterwards and the item can't close without it
   (Recommended) / No. Store the tiers allowed in `process.expedite_tiers` (`["hotfix"]` or `[]`).
   If test work is on and the project keeps tests somewhere unusual, confirm the paths test items may
   change: the default covers `tests/`, `test/`, `__tests__/`, `spec/`, `e2e/`, `cypress/`, `playwright/`,
   fixtures and `*.test.*` / `*.spec.*` / `*_test.go` / `*Tests.cs`. Store a custom regex in
   `process.path_rules.test`, or `""` for the default.
   Then, in one more question: *Retrospective after each piece of work?* Yes, for features, bugs and
   hotfixes (Recommended) / Only for hotfixes (postmortem) / No.
5. Build `process.tiers` and `process.gates`:
   - Start from the preset; remove the stages that were switched off from every tier; drop tiers that
     were switched off (and the initiative's `discovery`, `breakdown`, `delivery`, `outcome` if
     initiatives are off).
   - Copy the preset's `expedite_tiers` into `process.expedite_tiers` unless the user chose otherwise.
   - Copy the preset's `approvals_via_pr` and `require_distinct_approver` (Strict turns both on; the
     others leave them off). `approvals_via_pr` needs GitHub: if the project isn't on GitHub, keep it off
     and say that approvals will then be as trustworthy as git authorship.
   - Keep the canonical order: `discovery requirement spec plan breakdown impl-plan implement spike
     review security qa release delivery deploy monitor outcome retro`.
   - **Never remove** `implement` or `review` from a tier that changes code, or `requirement` from
     feature, bug, tech and hotfix; tell the user why if they try.
   - If `release` is off for a tier, there is no code freeze for it; say so.
6. Show the result and confirm before moving on.

## 3. Team and approvals
1. Ask: **Who uses this repository?** Just me (solo) / A team (Recommended if `git shortlog` shows
   more than one person).
   - **Solo:** `team.mode: "solo"`, no members; anyone at the keyboard can approve. Skip to section 4.
2. **Team:** ask which roles the team has (multi-select, two questions if needed): Product owner /
   Business analyst / QA / DevOps or platform. Tech lead and developer are always included.
3. **Members:** show the people from `git shortlog` with the emails they commit with, and ask the user
   to give each person's role(s) in one reply, for example
   `Jane Doe <jane@x.com> @janedoe: product-owner`. Emails must match `git config user.email` on each
   person's machine, because that's how Oomm knows who is at the keyboard. The GitHub handle (optional)
   lets them approve with a `/oomm approve <phase>` comment on a pull request. Store each as
   `{"name", "email", "github", "roles"}`. People can be added later with `oomm-init team`.
4. **Approvers:** show the recommended table from `team.approvers` (which roles may approve each gate)
   and `team.phase_owners` (who usually does each stage), limited to the gates and stages that are on.
   Ask: **Use the recommended approvers (Recommended)** / **Change them**. Every gate must have at
   least one person who can approve it; `oomm.sh validate` checks this.
5. If the host is GitHub, GitLab or Azure DevOps, ask: **Protect approvals with code owners?** Yes, so
   changes to docs and approvals need a review from their owners (Recommended for teams) / No. If yes,
   ask for each owner's handle on that host (or a team handle), and write `.github/CODEOWNERS` (GitHub),
   `CODEOWNERS` or `.gitlab/CODEOWNERS` (GitLab), mapping: `docs/product/` → product owner and BA;
   `docs/architecture/`, `docs/adr/`, `docs/engineering/` → tech lead; `docs/quality/`,
   `docs/known-issues/` → QA; `docs/runbooks/` → DevOps; `.oomm/`, `.agents/`, `AGENTS.md` and the
   AI tools' folders → tech lead. Merge with an existing
   file rather than overwriting it. Set `knowledge.codeowners: true`.

## 4. Commands and tools
Show a table of the commands you detected (install, run, build, unit tests, integration/e2e tests,
coverage, lint, format, type-check, SAST, dependency audit, secrets scan, licence check), marking each
`detected` or `not found`. Ask: **Correct (Recommended)** / **I'll correct some**. Then ask the coverage
minimum: 80% (Recommended) / 70% / 90% / no minimum. For missing security scans, recommend a standard
tool for the stack (for example `npm audit`, `pip-audit`, `gitleaks detect`, `semgrep --config auto`)
and ask whether to record it as the command. Store `""` for "not used"; never invent a command you
haven't seen work or the user hasn't confirmed.

## 4b. AI tools
Teams often use different assistants; Oomm works the same in each. Run `bash .oomm/oomm.sh tools list`
and look for signs of each tool in the repository and its history (`.cursor/`, `.github/copilot-*`,
`.codex/`, `.gemini/`, `GEMINI.md`, `.windsurf/`, `.devin/`, `.kiro/`, `.junie/`, `.vscode/`, `.idea/`).
Ask one multi-select question, **Which AI tools does your team use?**, with the detected ones and the
one you are running in pre-selected (Recommended): *Claude Code* / *GitHub Copilot* / *Cursor* /
*OpenAI Codex* / *Gemini CLI or Antigravity* / *Devin or Windsurf* / *Kiro*. Explain in one line that
JetBrains Junie, Zed, Cline and similar need nothing extra (they read `AGENTS.md`), and that chat-only
assistants (ChatGPT, Gemini, Claude.ai) can be given a brief with `oomm.sh pack`.
Then run `bash .oomm/oomm.sh tools enable <ids>` and `tools disable <ids>` (ids: `claude copilot cursor
codex gemini antigravity devin kiro`; "Gemini CLI or Antigravity" enables both `gemini` and
`antigravity`). It regenerates every tool's files; unused tools' files are removed and nothing else
is touched. Tell the user each teammate runs `bash .oomm/oomm.sh setup` once in their clone (git hook,
and a check of what their tool needs).

## 4c. Models (one AskUserQuestion call; `oomm-init models` jumps here)
Oomm runs deep work (specs, plans, hard debugging, reviews) on the strongest model, code on a standard
one, and mechanical runs on a light one (*Models* in `.oomm/PROCESS.md`). Show `bash .oomm/oomm.sh models` (the
model per class for each enabled tool) and ask:
- **How should Oomm choose models?** Automatically: subagents on the deep and light models, the session
  on the standard one (Recommended) / Hints only: tell the person when a phase needs a stronger model /
  Off: always the session's model. Store with `bash .oomm/oomm.sh models routing auto|advise|off`.
- If they have a reason to change a model (their plan or organisation doesn't offer it, cost, a newer
  model): `bash .oomm/oomm.sh models set <tool> deep|standard|light "<model>"` (`""` = the tool's own
  choice), and `models class <name> deep|standard|light` to move a phase, skill or subagent between classes
  (`phase:qa` or `agent:qa` where a name is both).
  Recommend the defaults otherwise; they use aliases that follow each vendor's latest models.
Tell them each person can also pick the session model in their tool (for Claude Code, `sonnet`, or
`opusplan`: Opus while planning, Sonnet while coding).

## 5. Source control and release (one or two AskUserQuestion calls)
- **Who commits?** The developer commits and pushes; the AI never does (Recommended) / The AI commits,
  the developer pushes / The AI commits and opens pull requests.
- **Versioning:** SemVer with a CHANGELOG, the developer bumps the version (Recommended) / CalVer /
  None.
- **Release model:** Continuous, every merge deploys (Recommended if CI deploys on merge) / Release
  train every N weeks / Manual releases.
- **May the AI deploy?** Never; people and the pipeline deploy (Recommended) / Non-production only,
  with a yes each time / Any environment, with a yes each time.
- **Records after merge** (deploy, monitor and retro notes, written after the item's branch is merged):
  A small pull request each time (Recommended if the default branch is protected) / Commit straight to
  the default branch. Store `source_control.records_direct_to_default` (false / true).
- If the host is GitHub: **Add the Oomm GitHub workflow?** Yes: a process check and status comment on
  every pull request, approvals by `/oomm approve` comments, and a daily "work needing attention" issue
  (Recommended for teams) / No (delete `.github/workflows/oomm.yml`). If yes, remind them the check can
  be made required in branch protection, and ask: **Where may approvals be recorded?** In the AI tool or
  by a pull request comment (Recommended with Standard and Lightweight: approvers needn't use GitHub) /
  Only by `/oomm approve` comments on the pull request (Recommended with Strict, and the strictest: every
  approval comes from the approver's own GitHub account, and the check rejects approvals committed by
  anyone else). Store `process.approvals_via_pr` (false / true). Then: **May the author of a document
  approve it?** Yes (Recommended for small teams) / No, someone else must (Recommended with Strict; needs
  at least two people who may approve each gate). Store `process.require_distinct_approver`.
  If approvals may be recorded in the AI tool (`approvals_via_pr` false), ask: **Must approvers sign the
  commits that record their approvals?** No (Recommended for most teams) / Yes, with their own SSH or GPG
  key (Recommended for banking, healthcare and other audited work: a typed name can be faked, a
  signature can't; each approver sets up signing once, SETUP.md *Signed approvals*). Store
  `process.require_signed_approvals`. With `approvals_via_pr` it isn't needed: comments already prove who.
Also confirm the default branch, branch naming (`feature/<id>`, …) and environment names you detected.

## 6. Integrations (optional; one call)
- **Tracker:** Jira / GitHub Issues / Azure Boards / None, with the detected one recommended. Then, in
  the same call, what it needs (store in `tracker`; `type` is `jira`, `github`, `azure` or `none`):
  - **Jira:** the site (`url`, `https://<you>.atlassian.net`) and the project key (`project_key`, `ABC`).
  - **GitHub Issues:** the repository (`project_key`, `owner/repo`; leave it empty to use the `origin`
    remote). `url` only for GitHub Enterprise (`https://<host>/api/v3`).
  - **Azure Boards:** the organisation (`url`, `https://dev.azure.com/<org>`) and the project name
    (`project_key`).
  Work item ids then use ticket keys (`ABC-123`, `GH-12`, `AB-5`), and an item with such an id is linked
  to its ticket automatically. Oomm comments on the ticket as the item moves (`comments`, on by
  default). **Ticket status:** ask whether Oomm should also move the ticket's status, as a phase →
  status map in `statuses` (Recommended: only a few, for example `{"implement": "In Progress",
  "qa": "In QA", "done": "Done"}` with the team's own status names; on GitHub, `open`, `closed` or
  `label:<name>`) / Comments only (`statuses: {}`). `types` maps the tracker's issue types to tiers
  when the defaults (Bug → bug, Story/Task → feature, Epic → initiative, Spike → spike, Incident →
  hotfix) don't fit.
  **Credentials never go in config.json.** Tell each person to set them in their own environment
  (shell profile or a secrets manager): Jira `JIRA_API_TOKEN` and, on Jira Cloud, `JIRA_EMAIL`; GitHub
  `GH_TOKEN` (or `gh auth login`); Azure `AZURE_DEVOPS_PAT`. For approvals from pull request comments to
  update tickets too, add the same names as repository secrets (`.github/workflows/oomm.yml` passes them
  on). After writing the config, run `.oomm/oomm.sh tracker check` and show the result.
- **Observability:** ask for links to dashboards, logs, alerts and the error tracker in one free-text
  reply, or "later". The monitor stage uses them.
- **Slack or Teams** (team mode): ask **Tell the team in Slack or Teams what waits on whom?** Yes (Recommended
  for teams on GitHub) / No. If yes: the morning list and a message on each push to a pull request come
  from the GitHub workflow once someone adds an incoming webhook's address as the repository secret
  `OOMM_SLACK_WEBHOOK` or `OOMM_TEAMS_WEBHOOK` (SETUP.md, *Slack and Teams messages*). Never write a webhook
  address into a file. Offer to add each member's Slack member ID (`team.members[].slack`) so they're
  mentioned. `notify.digest` and `notify.changes` turn either message off.

## 7. Knowledge base
- **Document types** (`knowledge.types`): show the defaults (ADR, known issue, improvement, flow, feature,
  API, runbook, each with its folder under `docs/`) and ask: **Keep these (Recommended)** / **Add a type**
  (for example `rfc` in `docs/rfc/`, dated). For a new type, set `folder`, `dated`, the index `columns` and
  a one-line `about`, and create `docs/<folder>/_template.md` and a `README.md` for its index.
- If `docs/` already has content in another structure, show it and ask: **Keep existing docs and link
  them from the map (Recommended)** / **Move them into the Oomm structure** (move with `git mv` so
  history is kept, and only after the user confirms the list).
- **Existing codebase:** ask **Document the current system now?** Yes, a first draft of the
  architecture, main flows, data model and APIs, about 10–20 minutes (Recommended) / Later. If yes,
  run the `oomm-sync` skill in **bootstrap** mode after section 8.

## 8. Write, check and hand over
1. Write `.oomm/config.json` with `jq` (or a full rewrite with Write), keeping unknown keys. Set
   `initialized: true` and `process.preset` (`custom` if changed). Save confirmed commands with
   `oomm.sh detect --write` first if that's quicker, then adjust.
2. Replace the block between `<!-- oomm:project -->` and `<!-- /oomm:project -->` at the top of
   `AGENTS.md` with the project name as a heading and the description. Don't touch the rest. If the
   project already had an `AGENTS.md` of its own, keep its content below that block.
3. Also set `project.*` in the config.
4. Run `.oomm/oomm.sh validate`. Fix every error before finishing. If work items are on a stage
   that was switched off, list them and offer to move each with `oomm.sh reset <id> <phase>` (the next
   stage that still exists).
5. Add a row to `docs/process-changes.md` (create it with a table `| Date | Who | Change | Why |` if it
   doesn't exist): what changed in the process and why, so the team knows.
6. Show a summary: the phases per kind of work (gates ⛔), the team and approvers, and what was
   written.
7. Show the **quick start** card from `.oomm/PROCESS.md`, picking the lines for the roles this team has.
8. Run `bash .oomm/oomm.sh tools sync` and `bash .oomm/oomm.sh setup` (git hook for this clone).
9. Tell the user which files to commit together (`AGENTS.md`, `.oomm/`, `.agents/`, `docs/`,
   `.gitattributes`, the enabled tools' files that `tools list` shows, `.github/workflows/oomm.yml` if kept,
   and `CODEOWNERS` if written) and to push, so everyone gets the same process, whatever tool they use.
   Commit only if `ai_may_commit` is true.
