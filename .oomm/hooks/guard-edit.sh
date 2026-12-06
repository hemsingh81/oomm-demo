#!/usr/bin/env bash
# PreToolUse hook for file edits (called by run.sh with Claude-shaped input: tool_input.file_path plus the
# tool's own arguments). Two rules:
#   1. Code changes need a work item that allows them (edit_allowed in lib.sh, shared with guard-bash.sh):
#      approvals before implement recorded; spikes may change code; tiers like initiative never do;
#      a tier with a path rule (test) may only change matching files; after release approval, code is frozen.
#   2. A work item's phase, tier and approvals change only through oomm.sh, never by editing work.md: a line
#      like "plan_approved: true" that isn't already in the file is refused, and work.md is created only
#      by oomm.sh new.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "$0")/../lib.sh"

command -v jq >/dev/null || block "Oomm needs jq. Install it (brew install jq / apt install jq / winget install jqlang.jq)."

input=$(cat)
path=$(jq -r '.tool_input.file_path // .tool_input.notebook_path // empty' <<<"$input")
[ -n "$path" ] || exit 0
case "$path" in /*) ;; *) path="$ROOT/$path" ;; esac
path=$(normpath "$path")
case "$path" in "$ROOT"/*) ;; *) exit 0 ;; esac   # outside the project: not ours to police

rel=$(relpath "$path")

# ---- rule 2: records that only the engine writes
PROTECTED='^[[:space:]]*(phase|tier|retiered_by|[a-z_]+_approved|[a-z_]+_approved_by|expedited|expedite_confirmed_by)[[:space:]]*:'
if grep -Eq '^docs/work/[^/]+/work\.md$' <<<"$rel"; then
  if [ ! -f "$path" ]; then
    block "Blocked: work items are created with .oomm/oomm.sh new <id> <tier> \"<title>\" (oomm-intake), not by writing $rel."
  fi
  # Everything the edit would write: replacement text, whole-file content, multi-edits, added patch lines.
  new_text=$(jq -r '.tool_input | [
      .new_string, .new_str, .content, .file_text, .Content, .Replacement, .ReplacementContent, .CodeContent,
      ((.edits // [])[]? | .new_string? // empty)
    ] | map(select(type == "string")) | .[]' <<<"$input" 2>/dev/null)
  patch_lines=$(jq -r '.tool_input | .. | strings' <<<"$input" 2>/dev/null | grep -E '^\+[^+]' | sed 's/^+//')
  bad=""
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    trimmed=$(printf '%s' "$line" | sed -E 's/[[:space:]]+$//')
    grep -qxF -- "$trimmed" <(sed -E 's/[[:space:]]+$//' "$path") || bad+="  $trimmed"$'\n'
  done < <(printf '%s\n%s\n' "$new_text" "$patch_lines" | grep -E "$PROTECTED")
  if [ -n "$bad" ]; then
    block "Blocked: $rel would change a phase, tier, approval or expedite record by hand:
$bad
These change only through .oomm/oomm.sh (advance, approve --quote, reset, retier, expedite, confirm-expedite),
which check the order of phases and the approver's role. Edit the other parts of work.md freely."
  fi
fi

# ---- rule 1: code needs a work item that allows the change
why=$(edit_allowed "$rel") && exit 0
block "Blocked: $rel can't be changed yet on branch '$(current_branch)'.
$why"
