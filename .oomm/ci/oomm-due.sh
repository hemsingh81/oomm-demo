#!/usr/bin/env bash
# Daily follow-up report (run by .github/workflows/oomm.yml on a schedule).
# Keeps one open issue, "Oomm: work needing attention", in step with `oomm.sh status --due`;
# closes it when nothing is overdue. Env: GH_TOKEN GITHUB_REPOSITORY OOMM_ROOT OOMM_BIN
set -uo pipefail
BIN=${OOMM_BIN:?}
TITLE="Oomm: work needing attention"
out=$(bash "$BIN" status --fetch --due 2>&1)
printf '%s\n' "$out"
note=$(bash "$BIN" upgrade --check 2>/dev/null)   # a newer Oomm release, if any (shown only while the issue is open)
[ -n "$note" ] && echo "$note"
[ -n "${GH_TOKEN:-}" ] || exit 0

num=$(gh issue list --repo "$GITHUB_REPOSITORY" --state open --search "\"$TITLE\" in:title" --json number,title \
  --jq "[.[] | select(.title == \"$TITLE\")][0].number // empty" 2>/dev/null)

if grep -q '^Nothing needs attention' <<<"$out"; then
  [ -n "$num" ] && gh issue close "$num" --repo "$GITHUB_REPOSITORY" --comment "Nothing needs attention any more." >/dev/null
  exit 0
fi

[ -n "$note" ] && out=$(printf '%s\n\n%s' "$out" "$note")
body=$(printf '%s\n\n%s\n' "$out" "Updated $(date -u +%Y-%m-%d) by the Oomm workflow. In your AI assistant, say \"what needs attention?\" or type oomm-status.")
if [ -n "$num" ]; then
  gh issue edit "$num" --repo "$GITHUB_REPOSITORY" --body "$body" >/dev/null
else
  gh issue create --repo "$GITHUB_REPOSITORY" --title "$TITLE" --body "$body" >/dev/null
fi
