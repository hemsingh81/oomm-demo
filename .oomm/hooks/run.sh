#!/usr/bin/env bash
# One entry point for every AI tool's hooks:   run.sh <flavour> <event>
#
#   flavour  claude       Claude Code, and the tools that read .claude/settings.json (Cursor, Devin/Windsurf,
#                         Copilot CLI and VS Code); JSON output in Claude's format, exit 2 blocks
#            codex        OpenAI Codex (.codex/hooks.json); like claude, but Stop always prints JSON
#            gemini       Gemini CLI and Gemini Code Assist agent mode (.gemini/settings.json)
#            copilot      GitHub Copilot native hooks (.github/hooks/oomm.json; the cloud agent reads only this)
#            cursor       Cursor native hooks (.cursor/hooks.json; session start only)
#            antigravity  Google Antigravity (.agents/hooks.json); JSON decisions, exit code is ignored
#            kiro         Kiro (.kiro/hooks/oomm.json)
#   event    prompt   a prompt was submitted: add the [oomm] context
#            session  a session started: add the branch state and how to route requests
#            pre-tool a tool is about to run: block code changes the process doesn't allow yet
#            stop     the agent wants to finish: check the process records
#
# It reads each tool's input shape, turns it into the shape the checks expect (prompt-context.sh,
# guard-edit.sh, guard-bash.sh, check-on-stop.sh) and turns their verdict into the tool's output format.
# Unknown tools and unparseable input are allowed: this is a guard rail; git hooks and CI are the backstop.
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
export OOMM_ROOT="${OOMM_ROOT:-$(cd "$HERE/../.." && pwd)}"
flavour=${1:-claude}; event=${2:-}
command -v jq >/dev/null 2>&1 || { echo "Oomm hooks need jq (brew install jq / apt install jq / winget install jqlang.jq)." >&2; exit 0; }
input=$(cat)
[ -n "$input" ] || input='{}'
jq -e . >/dev/null 2>&1 <<<"$input" || input='{}'

say_json() { jq -cn "$@"; }

# ---------- verdict output, per flavour
deny() {   # REASON
  local r=$1
  case "$flavour" in
    antigravity) say_json --arg r "$r" '{decision:"deny", reason:$r}'; exit 0 ;;
    copilot) say_json --arg r "$r" '{permissionDecision:"deny", permissionDecisionReason:$r}'; echo "$r" >&2; exit 2 ;;
    cursor) say_json --arg r "$r" '{permission:"deny", user_message:$r, agent_message:$r}'; exit 2 ;;
    *) echo "$r" >&2; exit 2 ;;
  esac
}
allow() {
  case "$flavour" in
    antigravity) echo '{"decision":"allow"}' ;;
    copilot | codex | kiro) echo '{}' ;;
    cursor) echo '{"permission":"allow"}' ;;
  esac
  exit 0
}
context() {   # EVENT_NAME TEXT
  local name=$1 text=$2
  [ -n "$text" ] || { allow; }
  case "$flavour" in
    claude) say_json --arg n "$name" --arg t "$text" '{hookSpecificOutput:{hookEventName:$n, additionalContext:$t}}' ;;
    gemini) say_json --arg t "$text" '{hookSpecificOutput:{hookEventName:"BeforeAgent", additionalContext:$t}}' ;;
    copilot) say_json --arg t "$text" '{additionalContext:$t}' ;;
    cursor) say_json --arg t "$text" '{additional_context:$t}' ;;
    antigravity) say_json --arg t "$text" '{injectSteps:[{systemMessage:{systemMessage:$t}}]}' ;;
    *) printf '%s\n' "$text" ;;   # codex, kiro: plain stdout becomes context
  esac
  exit 0
}
keep_going() {   # REASON: the records are inconsistent, make the agent continue and fix them
  local r=$1
  case "$flavour" in
    gemini) echo "$r" >&2; exit 2 ;;
    antigravity) say_json --arg r "$r" '{decision:"continue", reason:$r}'; exit 0 ;;
    cursor) say_json --arg r "$r" '{followup_message:$r}'; exit 0 ;;
    *) say_json --arg r "$r" '{decision:"block", reason:$r}'; exit 0 ;;
  esac
}

# ---------- input, whatever the tool
prompt=$(jq -r '.prompt // .lastUserInput // .userPrompt // empty' <<<"$input")
tool=$(jq -r '.tool_name // .toolName // .toolCall.name // empty' <<<"$input")
args=$(jq -c '
  (.tool_input // .toolArgs // .toolCall.args // {})
  | if type == "string" then (try fromjson catch {"__text": .}) else . end
  | if type == "object" then . else {} end' <<<"$input")
# Cursor's beforeShellExecution and similar put the command at the top level.
[ "$args" = "{}" ] && args=$(jq -c 'if .command then {command:.command} else {} end' <<<"$input")

stop_active() {
  jq -r 'if (.stop_hook_active == true) or (.continuationActive == true) or ((.loop_count // 0) > 0) then "true" else "false" end' <<<"$input"
}

# Paths a file tool is about to write: the usual argument names, and every file named in a patch.
edit_paths() {
  jq -r '[.file_path, .path, .filePath, .notebook_path, .Path, .TargetFile, .target_file, .AbsolutePath]
         | map(select(type == "string" and . != "")) | .[]' <<<"$args"
  jq -r '.. | strings' <<<"$args" | grep -E '^\*\*\* (Add|Update|Delete) File: |^\*\*\* Move to: |^\+\+\+ b/' |
    sed -E 's/^\*\*\* (Add|Update|Delete) File: //; s/^\*\*\* Move to: //; s/^\+\+\+ b\///'
}
shell_command() { jq -r '.command // .CommandLine // .cmd // .script // empty' <<<"$args"; }

kind_of() {
  case "$1" in
    Bash | Shell | shell | bash | powershell | exec | exec_command | run_shell_command | run_command | execute | execute_bash | terminal | local_shell) echo shell ;;
    Edit | MultiEdit | Write | NotebookEdit | edit | write | create | str_replace_editor | str_replace_based_edit_tool | apply_patch | replace | write_file | edit_file | fs_write | multi_edit | Delete | delete | delete_file) echo edit ;;
    "") # no tool name (some tools' shell events): decide from the arguments
      if [ -n "$(shell_command)" ]; then echo shell; elif [ -n "$(edit_paths | head -n 1)" ]; then echo edit; fi ;;
  esac
}

case "$event" in
  prompt)
    out=$(jq -cn --arg p "$prompt" '{prompt:$p}' | bash "$HERE/prompt-context.sh" 2>/dev/null)
    if [ "$flavour" = antigravity ]; then
      # Antigravity calls this before every model request; add the context once per user message.
      gd=$(git -C "$OOMM_ROOT" rev-parse --absolute-git-dir 2>/dev/null || echo "${TMPDIR:-/tmp}")
      conv=$(jq -r '.conversationId // "x"' <<<"$input" | tr -cd 'A-Za-z0-9_-' | cut -c1-64)
      mark="$gd/oomm-seen-${conv:-x}"
      sum=$(printf '%s' "$prompt" | cksum | cut -d' ' -f1)
      [ "$(cat "$mark" 2>/dev/null)" = "$sum" ] && { echo '{}'; exit 0; }
      echo "$sum" >"$mark" 2>/dev/null
    fi
    context UserPromptSubmit "$out"
    ;;
  session)
    out=$(jq -cn '{prompt:""}' | bash "$HERE/prompt-context.sh" 2>/dev/null | grep -v 'Work requests follow')
    out+=$'\n'"[oomm] This tool doesn't pass each prompt to Oomm. For every new request, first run: bash .oomm/oomm.sh route \"<the request>\" and follow what it prints (AGENTS.md explains)."
    context SessionStart "$out"
    ;;
  pre-tool)
    k=$(kind_of "$tool")
    case "$k" in
      edit)
        reasons=""
        while IFS= read -r p; do
          [ -n "$p" ] || continue
          r=$(jq -c --arg f "$p" '{tool_input: (. + {file_path:$f})}' <<<"$args" | bash "$HERE/guard-edit.sh" 2>&1 >/dev/null) || reasons+="$r"$'\n'
        done < <(edit_paths | sort -u)
        [ -z "$reasons" ] || deny "$reasons"
        ;;
      shell)
        c=$(shell_command)
        if [ -n "$c" ]; then
          r=$(jq -cn --arg c "$c" '{tool_input:{command:$c}}' | bash "$HERE/guard-bash.sh" 2>&1 >/dev/null) || deny "$r"
        fi
        ;;
    esac
    allow
    ;;
  stop)
    active=$(stop_active)
    r=$(jq -cn --argjson a "$active" '{stop_hook_active:$a}' | bash "$HERE/check-on-stop.sh" 2>&1 >/dev/null) || keep_going "$r"
    allow
    ;;
  *)
    echo "usage: run.sh <claude|codex|gemini|copilot|cursor|antigravity|kiro> <prompt|session|pre-tool|stop>" >&2
    exit 0
    ;;
esac
