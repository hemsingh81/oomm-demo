#!/usr/bin/env bash
# "/oomm ..." comments on a pull request (run by .github/workflows/oomm.yml).
#   /oomm approve <phase> [<item>]      the rest of the comment is recorded as the approver's words
#   /oomm retier <tier> [<item>]        agree to a change of tier (needed when it skips approval gates)
#   /oomm confirm-expedite [<item>]
#   /oomm status [<item>]
# Env: COMMENT_BODY COMMENTER ASSOCIATION PR_NUMBER HEAD_REF GH_TOKEN GITHUB_REPOSITORY
#      OOMM_ROOT (pull request checkout)  OOMM_CONFIG and OOMM_BIN (default-branch copies)
# COMMENT_BODY is untrusted: it is only ever split into words and passed as arguments.
set -uo pipefail
BIN=${OOMM_BIN:?}
# shellcheck source=../lib.sh
. "$(dirname "$BIN")/lib.sh"
cd "$ROOT" || exit 1

reply() {
  if [ -n "${GH_TOKEN:-}" ] && [ -n "${PR_NUMBER:-}" ]; then
    gh pr comment "$PR_NUMBER" --repo "$GITHUB_REPOSITORY" --body "$1" >/dev/null 2>&1 || printf '%s\n' "$1"
  else printf '%s\n' "$1"; fi
}

case "${ASSOCIATION:-}" in
  OWNER | MEMBER | COLLABORATOR) ;;
  *) reply "Oomm: only collaborators on this repository can run \`/oomm\` commands."; exit 0 ;;
esac

first=$(printf '%s\n' "${COMMENT_BODY:-}" | head -n 1 | tr -d '\r')
words=$(printf '%s\n' "${COMMENT_BODY:-}" | tail -n +2 | tr -d '\r' | sed '/^[[:space:]]*$/d' | head -c 500)
set -f; set -- $first; set +f
[ "${1:-}" = "/oomm" ] || exit 0
verb=${2:-}; a1=${3:-}; a2=${4:-}
for w in "$verb" "$a1" "$a2"; do
  [ -z "$w" ] && continue
  printf '%s\n' "$w" | grep -Eq '^[A-Za-z0-9._-]*$' || { reply "Oomm: I didn't understand \`$(printf '%s' "$first" | tr -d '`')\`."; exit 0; }
done

# who: the roster member with this GitHub login; in solo mode any collaborator
who=$(gh_approver "${COMMENTER:-unknown}")
if [ -z "$who" ]; then
  if [ "$verb" != status ]; then
    reply "Oomm: GitHub user \`${COMMENTER:-?}\` isn't in the team roster. Add their \`github\` handle with \`oomm-init team\` on the default branch."; exit 0
  fi
  who="${COMMENTER:-unknown} (GitHub)"
fi

# which item: named, or the only active one on this branch
pick_item() {
  local named=$1 list n
  if [ -n "$named" ]; then echo "$named"; return; fi
  list=$(work_items | while IFS= read -r f; do fm "$f" id; done)
  n=$(printf '%s' "$list" | grep -c . || true)
  if [ "$n" = 1 ]; then echo "$list"; return; fi
  reply "Oomm: this branch has $n active work items$( [ "$n" -gt 1 ] && echo " ($(echo $list))"). Name one: \`/oomm $verb ${a1:+$a1 }<item>\`."
  return 1
}

git config user.name "oomm[bot]"; git config user.email "oomm-bot@users.noreply.github.com"
pushed=false
save() {   # MESSAGE
  git add -A docs/work
  git diff --cached --quiet && return 0
  git commit -qm "$1" && git push -q origin "HEAD:$HEAD_REF" || { reply "Oomm: recorded, but pushing to \`$HEAD_REF\` failed. Push protection may block the bot."; return 1; }
  pushed=true
}
# A push made with the workflow's token doesn't start workflows, so start the pull request check again.
recheck() {
  $pushed || return 0
  gh workflow run oomm.yml --repo "$GITHUB_REPOSITORY" --ref "$HEAD_REF" -f pr_number="$PR_NUMBER" >/dev/null 2>&1 ||
    reply "Oomm: recorded. Re-run the Oomm check on this pull request to update it (starting it automatically failed)."
}

quote=${words:-$first}
case "$verb" in
  approve)
    [ -n "$a1" ] || { reply "Oomm: say which phase: \`/oomm approve <phase> [<item>]\`."; exit 0; }
    id=$(pick_item "$a2") || exit 0
    if out=$(bash "$BIN" approve "$id" "$a1" --by "$who" --via "pull request $PR_NUMBER" --quote "$quote" 2>&1); then
      save "chore(oomm): approve $a1 for $id (by ${COMMENTER:-?} on PR #$PR_NUMBER)" && reply "Oomm ✅ $(printf '%s' "$out" | grep -v '^note:' | head -n 3)"
    else
      reply "Oomm ❌ $(printf '%s' "$out" | sed 's/^oomm: //')"
    fi ;;
  retier)
    [ -n "$a1" ] || { reply "Oomm: say which tier: \`/oomm retier <tier> [<item>]\`."; exit 0; }
    id=$(pick_item "$a2") || exit 0
    if out=$(bash "$BIN" retier "$id" "$a1" --by "$who" --via "pull request $PR_NUMBER" --quote "$quote" 2>&1); then
      save "chore(oomm): retier $id to $a1 (by ${COMMENTER:-?} on PR #$PR_NUMBER)" && reply "Oomm ✅ $out"
    else reply "Oomm ❌ $(printf '%s' "$out" | sed 's/^oomm: //')"; fi ;;
  confirm-expedite)
    id=$(pick_item "$a1") || exit 0
    if out=$(bash "$BIN" confirm-expedite "$id" --by "$who" --via "pull request $PR_NUMBER" --quote "$quote" 2>&1); then
      save "chore(oomm): confirm expedite of $id (by ${COMMENTER:-?})" && reply "Oomm ✅ $out"
    else reply "Oomm ❌ $(printf '%s' "$out" | sed 's/^oomm: //')"; fi ;;
  status)
    id=$(pick_item "$a1") || exit 0
    reply "$(printf 'Oomm status\n\n%s' "$(bash "$BIN" status "$id" 2>&1)")" ;;
  *)
    reply "Oomm: commands are \`/oomm approve <phase> [<item>]\`, \`/oomm retier <tier> [<item>]\`, \`/oomm confirm-expedite [<item>]\` and \`/oomm status [<item>]\`." ;;
esac
recheck
exit 0
