# Oomm in every AI tool

Oomm works the same whichever assistant each person uses: one process, one set of instructions, one
knowledge base, and the same rules enforced. A team can mix tools freely; work started in Cursor can
be reviewed in Claude Code and tested in Copilot, because everything lives in the repository.

## How it fits together

| What | Source of truth | How each tool gets it |
|------|-----------------|------------------------|
| Instructions | `AGENTS.md` | Read natively by almost every tool; `CLAUDE.md` imports it; Gemini is pointed at it by `.gemini/settings.json` |
| Skills (one per phase, plus `oomm-init`, `oomm-status`, `oomm-sync`) | `.agents/skills/` | The Agent Skills standard folder; Claude Code gets a generated copy in `.claude/skills/` |
| Subagents (`reviewer`, `security-reviewer`, `qa`, `author`, `investigator`, `runner`) | `.oomm/agents/` | Generated into each tool's subagent format, with the model for their class |
| Which model does which work | `models` in `.oomm/config.json` | `oomm.sh models`; written into skills and subagents where the tool's format allows (see *Models*) |
| Hooks (routing, edit guard, finish check) | `.oomm/hooks/run.sh` | One adapter; each tool's hook file calls it with its own input and output format |
| Rules for every commit | `.oomm/githooks/pre-commit` | Installed per clone by `bash .oomm/oomm.sh setup` |
| Rules for every pull request | `.oomm/ci/` | GitHub workflow, or the GitLab, Azure DevOps and Bitbucket examples in `.oomm/ci/examples/` |

Edit only the sources, then run `bash .oomm/oomm.sh tools sync`. Generated files are listed in
`.oomm/generated.txt`; `tools check` (also part of the pull request check) fails if one was edited by
hand or is out of date. `bash .oomm/oomm.sh tools list` shows which tools are on, and
`tools enable` / `tools disable` change it (`oomm-init tools` asks).

## What is tested

CI tests what Oomm controls: the files generated for every tool, the hook scripts fed each tool's documented
input format, the git hook and the pull request check. It can't run the AI tools themselves. Claude Code is
the reference: Oomm is built and used with it day to day. The other tools' hook formats follow each vendor's
documentation and can lag behind a vendor's change; `oomm.sh doctor` checks the files, and the git hook and
pull request check apply whatever the tool does. Please report a tool that misbehaves as an issue.

## What each tool gets

✅ native · 🔁 through the fallback (`oomm.sh route` for each request, `oomm.sh check` before finishing,
both required by `AGENTS.md`) · 🛡️ git hook and pull request check only

| Tool (where it runs) | Instructions | Skills and `/oomm-…` | Reviewer subagents | Context on each prompt | Blocks unapproved code edits | Checks records before finishing |
|---|---|---|---|---|---|---|
| **Claude Code** (terminal, VS Code, JetBrains, desktop, web) | ✅ `CLAUDE.md` → `AGENTS.md` | ✅ `.claude/skills/` | ✅ `.claude/agents/` | ✅ | ✅ | ✅ |
| **GitHub Copilot**, VS Code agent mode and Copilot CLI | ✅ `AGENTS.md` | ✅ `.agents/skills/` | ✅ `.claude/agents/` | 🔁 (session start adds state) | ✅ | ✅ |
| **GitHub Copilot** cloud agent (assigned issues, PRs) | ✅ `AGENTS.md` | ✅ | ✅ | 🔁 | ✅ `.github/hooks/oomm.json` | ✅ |
| **GitHub Copilot** in Visual Studio, JetBrains, Xcode, Eclipse | ✅ `.github/copilot-instructions.md` → `AGENTS.md` | ✅ VS and JetBrains | partly | 🔁 | JetBrains ✅, others 🛡️ | 🔁 |
| **Cursor** (editor and CLI) | ✅ `AGENTS.md` | ✅ | ✅ `.claude/agents/` | 🔁 (session start adds state) | ✅ via `.claude/settings.json` | ✅ |
| **OpenAI Codex** (CLI, IDE extension, ChatGPT/Codex app) | ✅ `AGENTS.md` | ✅ `$oomm-…` | ✅ `.codex/agents/` | ✅ | ✅ `.codex/hooks.json` | ✅ |
| **OpenAI Codex** cloud | ✅ `AGENTS.md` | ✅ | – | 🔁 | 🛡️ | 🔁 |
| **Gemini CLI** and Gemini Code Assist (VS Code) | ✅ via `.gemini/settings.json` | ✅ (`/oomm-init`, `/oomm-status`, `/oomm-sync` commands too) | ✅ `.gemini/agents/` | ✅ | ✅ | ✅ |
| Gemini Code Assist (IntelliJ) | ✅ `GEMINI.md` → `AGENTS.md` | – | – | 🔁 | 🛡️ | 🔁 |
| **Google Antigravity** (app, IDE, `agy` CLI, IDE extensions) | ✅ `AGENTS.md` | ✅ (each skill is a `/command`) | ✅ `.agents/agents/` | ✅ | ✅ `.agents/hooks.json` | ✅ |
| **Devin Desktop / Windsurf** | ✅ `AGENTS.md` | ✅ | ✅ `.devin/agents/` | ✅ | ✅ via `.claude/settings.json` | ✅ |
| **Kiro** | ✅ `AGENTS.md` | ✅ | – | ✅ | ✅ `.kiro/hooks/oomm.json` | ✅ |
| **JetBrains Junie**, JetBrains AI Assistant agents | ✅ `AGENTS.md` | ✅ | Junie: own format | 🔁 | 🛡️ | 🔁 |
| **Zed**, Cline, OpenCode, Amp, goose, Aider | ✅ `AGENTS.md` (Aider: `read: AGENTS.md`) | ✅ most | some | 🔁 | 🛡️ | 🔁 |
| **Chat-only**: ChatGPT, Gemini app, Claude.ai, Copilot Chat on github.com | `oomm.sh pack` brief | the brief includes the phase's skill | – | – | 🛡️ | – |

Hooks are a guard rail, not a sandbox: whatever the tool, the git pre-commit hook and the pull request
check apply the same rules, so nothing reaches the default branch without the recorded approvals.

## One-time steps for each person

1. `bash .oomm/oomm.sh setup` in their clone (installs the git hook; checks prerequisites and tool
   files). `bash .oomm/oomm.sh doctor` repeats the check at any time.
2. In their tool, the first time:

| Tool | Do this once |
|------|--------------|
| Claude Code | Nothing. |
| GitHub Copilot | Trust the folder when asked. In VS Code, agent hooks need `chat.useHooks` (on by default; a user setting). The cloud agent uses `.github/hooks/oomm.json` once it's on the default branch. |
| Cursor | Keep *Settings › Include third-party plugins, skills and other configs* on (the default): Cursor then uses the hooks in `.claude/settings.json`. |
| Codex | Trust the project when asked, then run `/hooks` and trust each Oomm hook (again whenever they change). |
| Gemini CLI | Trust the folder when asked; project hooks and commands load only in trusted folders. |
| Antigravity | Trust the workspace so `.agents/hooks.json` loads. |
| Devin Desktop / Windsurf | Keep reading Claude config on (`read_config_from.claude`, the default). Hooks don't run in Restricted Mode. |
| Kiro | Enable the Oomm hooks if Kiro asks. |

**Windows:** install [Git for Windows](https://git-scm.com/download/win) (it provides Git Bash, which the
hooks run in) and jq (`winget install jqlang.jq`), or work in WSL. `.gitattributes` keeps the scripts'
line endings correct; `oomm.sh doctor` checks.

## Chat assistants without the repository (ChatGPT, Gemini, Claude.ai)

Product owners and business analysts often work in a chat assistant. They can follow the same process:

1. Someone with the repository runs `bash .oomm/oomm.sh pack <id> > brief.md` (or `pack` alone for new
   work). The brief contains `AGENTS.md`, the current phase's skill and template, and the work item so far.
2. Paste it into the chat, or upload it to a ChatGPT Project, Claude.ai Project or Gemini Gem with the
   instruction "Follow this brief". ChatGPT's GitHub connector and Claude.ai's GitHub integration can also
   read `AGENTS.md` and `.agents/skills/` straight from the repository.
3. The finished document goes back into `docs/work/<id>/`, and a coding assistant (or
   `bash .oomm/oomm.sh advance <id>`) moves the item on. Approvals still happen in the repository or as a
   `/oomm approve` comment on the pull request (only the comment, if the project turned on
   `process.approvals_via_pr`), never in the chat.

## Models

Oomm sorts work into **deep** (discovery, spec, plan, implementation plan, breakdown, spike, hard
debugging, reviews), **standard** (writing code and tests, requirements, QA) and **light** (running tests
and builds, status, release and deploy records). Run your session on a standard model; Oomm hands deep
work to subagents on a strong model (`author` drafts documents, `investigator` finds root causes,
`reviewer` and `security-reviewer` judge) and mechanical work to `runner` on a light one. No tool lets a
hook change the main session's model reliably, so subagents are how the switch happens automatically.

`bash .oomm/oomm.sh models` shows the setup; `models routing auto|advise|off`, `models set <tool> <class>
<model>` and `models class [phase:|skill:|agent:]<name> <class>` change it (`oomm-init models` asks).

| Tool | Out of the box | To pin models yourself (names as of December 2026; check the tool's model list) |
|------|----------------|------|
| Claude Code | subagents and `/oomm-…` skills: `opus` / `sonnet` / `haiku` with effort high / medium / low (aliases follow new versions). `fable` is the strongest, for the hardest, longest tasks; it may bill differently. Session: `sonnet`, or `opusplan` (Opus while planning, Sonnet while coding) | `models set claude deep fable` |
| OpenAI Codex | subagents get reasoning effort high / medium / low on the session's model | `gpt-6.2-astra` / `gpt-6.2-sol` / `gpt-6-luna`. Codex has no alias that follows new models, and retired models stop working |
| GitHub Copilot | choose **Copilot Fusion** (or Auto) in the model picker; it routes each request | Copilot reads `.claude/agents/`, and ignores a Claude model name it doesn't offer |
| Cursor (Grok Build) | choose **Auto** in the model picker (main agent only). Subagents come from `.claude/agents/` with Claude's model names when Claude Code is enabled; if Cursor rejects them, use `models set claude …` with full model ids both tools accept | – |
| Antigravity | subagents: `pro` for deep, `flash` for light, the session's model for standard | tiers only: `pro`, `flash` |
| Devin | subagents in `.devin/agents/`: `opus` / `sonnet` / `swe` (aliases follow new versions); or choose **Adaptive** routing. With Antigravity also enabled, the two share `.agents/agents/` without a model (Devin reads both folders, and neither accepts the other's model names) | `codex`, `gemini`, `gpt` aliases also work |
| Gemini CLI | the session's model (Gemini CLI's own `auto` routing is the default) | `pro` / `flash` / `flash-lite` (whether agent files accept the aliases is unconfirmed; full ids work) |
| Kiro | choose **Auto** in the model picker | – (a pinned model that's unavailable fails instead of falling back) |
| JetBrains Junie, others | the model picked in the tool; `AGENTS.md` still sends deep work to subagents where they exist | – |

Where a model can't be switched automatically, the `[oomm]` line names the phase's class and the
assistant says once how to switch. Turn it all off with `models routing off`.

## Known differences

- Copilot and Cursor can't add context to each prompt from a hook, so `AGENTS.md` tells them to run
  `oomm.sh route` first; their session-start hook adds the branch's state.
- Tools that read both `.agents/skills/` and `.claude/skills/` (Copilot, Cursor, Devin) may list each Oomm
  skill twice when Claude Code is also enabled. The two copies are identical.
- Copilot CLI and VS Code read both `.claude/settings.json` and `.github/hooks/oomm.json`, so Oomm's hooks
  may run twice there. That's harmless: they give the same answer.
- Antigravity's and Kiro's hook formats are the newest; if a tool update changes them, the git hook and the
  pull request check still apply the rules. `oomm.sh doctor` lists what each tool needs.
