#!/usr/bin/env bash
# Runs evals/routing.tsv against the prompt hook in a throwaway repository with fixture work items.
# Checks the deterministic layer: reserved words, the intent hint and the work item recognised.
# (Which skill the assistant then loads is decided by the model from these hints, AGENTS.md and the skill
# descriptions; spot-check that by saying the same phrases in a real session.)
#   .oomm/evals/run-routing-evals.sh [-v]
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$(cd "$HERE/../.." && pwd)
VERBOSE=false; [ "${1:-}" = "-v" ] && VERBOSE=true
command -v jq >/dev/null || { echo "jq is required"; exit 1; }

T=$(mktemp -d "${TMPDIR:-/tmp}/oomm-evals.XXXXXX"); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/docs/work"
cp -R "$SRC/.oomm" "$T/"; cp -R "$SRC/docs/work/_templates" "$T/docs/work/"
cd "$T" || exit 1
# The fixtures need these tiers with Oomm's default phases, whatever the project turned off or trimmed:
# the evals test the router, not the project's process.
jq '.initialized = true
  | .process.tiers.feature = ["requirement","spec","plan","impl-plan","implement","review","security","qa","release","deploy","monitor","retro"]
  | .process.tiers.bug = ["requirement","plan","impl-plan","implement","review","security","qa","release","deploy","monitor","retro"]
  | .process.tiers.initiative = ["discovery","requirement","plan","breakdown","delivery","outcome","retro"]' .oomm/config.json >c && mv c .oomm/config.json
git init -q -b main; git config user.name "Eval"; git config user.email eval@example.com
git add -A; git commit -qm init
export OOMM_ROOT="$T"
O() { bash .oomm/oomm.sh "$@" >/dev/null 2>&1; }
mk() {   # ID TIER TITLE PHASE BRANCH
  git switch -q -c "$5" main
  O new "$1" "$2" "$3"
  sed -i.bak "s/^phase:.*/phase: $4/" "docs/work/$1/work.md" && rm -f "docs/work/$1/work.md.bak"
  git add -A; git commit -qm "$1"
}
mk F-20 feature "Payment reminders by SMS" spec feature/F-20
mk F-12 feature "Invoice export to CSV" qa feature/F-12
mk B-7 bug "Login timeout after 5 minutes" implement fix/B-7
mk I-3 initiative "Billing v2" discovery initiative/I-3
mk ABC-101 feature "Bulk discount codes" impl-plan feature/ABC-101
git switch -q main
git merge -q --no-edit fix/B-7 feature/F-12 initiative/I-3 >/dev/null 2>&1 || true   # F-20 and ABC-101 stay on their branches
bash .oomm/oomm.sh items --refresh --quiet >/dev/null 2>&1

intent_of() {
  case "$1" in
    *"RESERVED COMMAND"*) echo reserved ;;
    *"report from another agent"*) echo agent ;;
    *"Looks like a question"*) echo question ;;
    *"Looks like a status question"*) echo status ;;
    *"Looks like a knowledge-base update"*) echo knowledge ;;
    *"Looks like a release request"*) echo release ;;
    *"Looks like an approval"*) echo approve ;;
    *"request to test"*) echo test ;;
    *"review request"*) echo review ;;
    *"deployment update"*) echo deploy ;;
    *"request to build or continue"*) echo implement ;;
    *"production incident"*) echo incident ;;
    *"Looks like a defect"*) echo bug ;;
    *"Looks like a work request"*) echo work ;;
    *) echo none ;;
  esac
}

pass=0; fail=0
while IFS=$'\t' read -r prompt want_intent want_item; do
  case "$prompt" in "" | "#"*) continue ;; esac
  out=$(jq -n --arg p "$prompt" '{prompt: $p}' | bash .oomm/hooks/prompt-context.sh 2>&1)
  got_intent=$(intent_of "$out")
  got_item=$(printf '%s\n' "$out" | sed -n 's/.*may be about work item \([^ ]*\) .*/\1/p' | head -n 1); got_item=${got_item:--}
  ok=true
  [ "$got_intent" = "$want_intent" ] || ok=false
  if [ "$want_item" != "-" ] && [ "$got_item" != "$want_item" ]; then ok=false; fi
  if $ok; then
    pass=$((pass + 1)); $VERBOSE && printf 'ok    %-60s %s %s\n' "$prompt" "$got_intent" "$got_item"
  else
    fail=$((fail + 1)); printf 'FAIL  %-60s want %s %s, got %s %s\n' "$prompt" "$want_intent" "$want_item" "$got_intent" "$got_item"
  fi
done <"$HERE/routing.tsv"
echo "routing evals: $pass passed, $fail failed"
[ "$fail" = 0 ]
