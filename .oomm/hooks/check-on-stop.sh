#!/usr/bin/env bash
# Stop hook (also used by oomm.sh check, the git pre-commit hook and CI). Before the assistant finishes,
# checks that the process records are consistent:
#   - config.json is valid;
#   - every work item on this branch (and any in a follow-up phase elsewhere) has, for each phase
#     before its current one, the phase's document and, for gates, an approval with who approved;
#   - the Handoff of each active item on this branch has been filled in (no placeholder left);
#   - an expedited item isn't closed without an approver's after-the-fact confirmation.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "$0")/../lib.sh"

command -v jq >/dev/null || exit 0
input=$(cat)
# Already sent back once by this hook: let it stop rather than loop.
[ "$(jq -r '.stop_hook_active // false' <<<"$input")" = "true" ] && exit 0

problems=""
nl=$'\n'

if [ -f "$CONFIG" ] && ! $CONFIG_OK; then
  problems+="- .oomm/config.json isn't valid JSON. Fix it, then run .oomm/oomm.sh validate.$nl"
fi

while IFS= read -r f; do
  [ -n "$f" ] || continue
  dir=$(dirname "$f")
  name=$(relpath "$dir")
  tier=$(fm "$f" tier)
  phase=$(fm "$f" phase)
  phases=$(tier_phases "$tier")

  if [ -z "$phases" ]; then
    problems+="- $name: tier '$tier' isn't enabled (enabled: $TIERS).$nl"
    continue
  fi
  if ! in_list "$phase" "$phases"; then
    problems+="- $name: phase '$phase' isn't part of the $tier process ($phases). Use oomm.sh reset to put it on a valid phase.$nl"
    continue
  fi

  if [ "$phase" = done ] && [ "$(fm "$f" expedited)" = "true" ] && [ -z "$(fm "$f" expedite_confirmed_by)" ]; then
    problems+="- $name: it was expedited and is marked done, but no approver confirmed the expedite. Run oomm.sh reset to its last phase, then oomm.sh confirm-expedite once an approver agrees.$nl"
  fi
  if [ "${OOMM_SKIP_HANDOFF:-}" != 1 ] && [ "$phase" != done ] && [ "$(fm "$f" branch)" = "$(current_branch)" ] && grep -qF "$HANDOFF_TODO" "$f"; then
    problems+="- $name: its Handoff still says '$HANDOFF_TODO'. Rewrite State and Next step (and open questions, if any) so the next person or session can continue.$nl"
  fi

  for step in $phases; do
    [ "$step" = "$phase" ] && break
    out=$(output_of "$step")
    if [ -n "$out" ] && [ ! -f "$dir/$out" ]; then
      problems+="- $name: phase is '$phase' but $out (from '$step') is missing.$nl"
    fi
    if gate=$(gate_of "$step"); then
      if [ "$(fm "$f" "$gate")" != "true" ]; then
        problems+="- $name: phase is '$phase' but '$step' was never approved ($gate is not true).$nl"
      elif [ -z "$(fm "$f" "${gate}_by")" ]; then
        problems+="- $name: $gate is true but ${gate}_by is empty. Record approvals with oomm.sh approve, which checks the approver's role.$nl"
      fi
    fi
  done
done <<<"$(work_items all; follow_up_items)"

[ -z "$problems" ] || block "Oomm records are inconsistent:$nl$problems
Write the missing documents, or move the item back with .oomm/oomm.sh reset, before finishing."
exit 0
