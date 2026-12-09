#!/usr/bin/env bash
# Pull request check (run by .github/workflows/oomm.yml). Posts or updates one status comment and
# fails when code changed without the approvals the process needs, or the records are inconsistent.
# Env: PR_NUMBER PR_AUTHOR BASE_REF HEAD_REF GH_TOKEN GITHUB_REPOSITORY
#      OOMM_ROOT (pull request checkout)  OOMM_CONFIG and OOMM_BIN (default-branch copies)
set -uo pipefail
BIN=${OOMM_BIN:?}
# shellcheck source=../lib.sh
. "$(dirname "$BIN")/lib.sh"
export OOMM_IGNORE_FREEZE=1   # merging after release approval is the point, not a violation
cd "$ROOT" || exit 1
git switch -q -C "$HEAD_REF" 2>/dev/null || true   # work items are matched by branch name
git fetch -q origin "$BASE_REF" 2>/dev/null || true
MARK='<!-- oomm:pr-status -->'
fail=0
body="$MARK"$'\n'"### Oomm"$'\n\n'

# Only named dependency bots are skipped: AI coding agents also open pull requests as bots, and they're checked.
if in_list "${PR_AUTHOR:-}" "$(cfg '(.process.ci_skip_bots // ["dependabot[bot]", "renovate[bot]"]) | join(" ")')"; then
  echo "Pull request by $PR_AUTHOR (process.ci_skip_bots): process check skipped."; exit 0
fi

if ! changed=$(git diff --name-only "origin/$BASE_REF"...HEAD); then
  echo "Can't compare with origin/$BASE_REF (check out with fetch-depth: 0)."; exit 1
fi
code=$(printf '%s\n' "$changed" | grep -vE "$EXEMPT_REGEX" | sed '/^$/d')
items=$(work_items all)

rel=""
if [ -n "$items" ]; then
  body+="| Item | Tier | Phase | Approvals | Waiting on |"$'\n'"|------|------|-------|-----------|------------|"$'\n'
  while IFS= read -r f; do
    tier=$(fm "$f" tier); ap=""
    for g in $(gates_before "$tier" done); do
      v=$(fm "$f" "$g"); ap+="${g%_approved} $( [ "$v" = true ] && echo ✅ || echo ⏳ ) "
    done
    body+="| $(fm "$f" id): $(fm "$f" title) | $tier | $(fm "$f" phase) | ${ap:--} | $(fm "$f" waiting_on) |"$'\n'
    # The release gate is the approval to merge: code merges only once its release is approved, and
    # unchanged since (the code freeze, which hooks enforce locally, checked here for every commit).
    if gate_of release >/dev/null && in_list release "$(tier_phases "$tier")"; then
      if [ "$(fm "$f" release_approved)" != true ]; then
        if [ -n "$code" ]; then
          rel+="- $(fm "$f" id) is at '$(fm "$f" phase)': its release isn't approved yet, so its code can't merge. Finish the stages before release; then an approver approves it (\`/oomm approve release\`)."$'\n'
        else
          body+=$'\n'"Release of $(fm "$f" id) isn't approved yet. An approver can comment \`/oomm approve release\`."$'\n'
        fi
      elif [ -n "$code" ]; then
        ac=$(git log --format=%H -G '^release_approved:[[:space:]]*true' -- "$(relpath "$f")" 2>/dev/null | head -n 1)
        late=""
        [ -n "$ac" ] && late=$(git log --first-parent --no-merges --format= --name-only "$ac..HEAD" 2>/dev/null | sort -u | grep -xF -f <(printf '%s\n' "$code") | head -n 3)
        [ -z "$late" ] || rel+="- $(fm "$f" id): code changed after its release was approved ($(printf '%s' "$late" | tr '\n' ' ' | sed 's/ $//')). Reopen it (oomm.sh reset $(fm "$f" id) implement), go back through review, and approve the release again."$'\n'
      fi
    fi
  done <<<"$items"
  if [ -n "$rel" ]; then fail=1; body+=$'\n'"#### ❌ Not approved for release"$'\n'"$rel"; fi
else
  body+="No Oomm work item on branch \`$HEAD_REF\`."$'\n'
fi

# A branch whose items are all done needs no per-file check: each item's code is held to what it had when
# it was closed. With a release gate that is the release approval (checked above); without one, the commit
# that moved it to done (checked here), since review was its last gate. (edit_allowed only sees active
# items.) A tier limited to some paths (process.path_rules) is still held to them.
released_done=false
if [ -n "$items" ] && [ -z "$(work_items)" ]; then
  released_done=true
  while IFS= read -r f; do
    tier=$(fm "$f" tier); rule=$(path_rule "$tier")
    if [ -n "$rule" ] && [ -n "$code" ]; then
      bad=$(grep -vE "$rule" <<<"$code" | head -n 3)
      [ -z "$bad" ] || { fail=1; body+=$'\n'"#### ❌ Outside the item's paths"$'\n'"- $(fm "$f" id) is $(a_an "$tier") $tier item: it may only change files matching \`$rule\` ($(printf '%s' "$bad" | tr '\n' ' ' | sed 's/ $//'))."$'\n'; }
    fi
    if gate_of release >/dev/null && in_list release "$(tier_phases "$tier")"; then
      [ "$(fm "$f" release_approved)" = true ] || released_done=false
    elif [ -n "$code" ]; then
      dc=$(git log --format=%H -G '^phase:[[:space:]]*done' -- "$(relpath "$f")" 2>/dev/null | head -n 1)
      late=""
      [ -n "$dc" ] && late=$(git log --first-parent --no-merges --format= --name-only "$dc..HEAD" 2>/dev/null | sort -u | grep -xF -f <(printf '%s\n' "$code") | head -n 3)
      if [ -z "$dc" ]; then released_done=false
      elif [ -n "$late" ]; then
        fail=1; body+=$'\n'"#### ❌ Code changed after the item was closed"$'\n'"- $(fm "$f" id): $(printf '%s' "$late" | tr '\n' ' ' | sed 's/ $//') changed after it moved to done. Reopen it (oomm.sh reset $(fm "$f" id) implement) and go back through review."$'\n'
      fi
    fi
  done <<<"$items"
fi

if [ -n "$code" ] && ! $released_done; then
  problems=""; n=0
  while IFS= read -r c; do
    why=$(edit_allowed "$c") && continue
    n=$((n + 1)); [ "$n" -le 3 ] && problems+="- \`$c\`: $(printf '%s' "$why" | head -n 2 | tr '\n' ' ')"$'\n'
  done <<<"$code"
  if [ "$n" -gt 0 ]; then
    fail=1
    body+=$'\n'"#### ❌ Code changed without the approvals the process needs ($n file(s))"$'\n'"$problems"
  fi
fi

# Approvals added by this pull request. work.md is a text file, so check each new approval against the
# default branch's roster (the person named must hold a role that may approve that stage) and, when
# process.approvals_via_pr is on, that the person named commented "/oomm approve <phase>" on this pull
# request. Git authorship isn't used for that: anyone can commit as "oomm[bot]".
via_pr=$(cfg '.process.approvals_via_pr // false')
# "login<TAB>first line" of each collaborator comment. A comment someone else edited doesn't count: owners and
# maintainers can edit anyone's comment, so its text may not be its author's words (GraphQL's "editor" is
# who last edited it; null when nobody did). The author's own edits count.
pr_comments=""
if [ -n "${GH_TOKEN:-}" ] && [ -n "${PR_NUMBER:-}" ]; then
  pr_comments=$(gh api graphql --paginate -f owner="${GITHUB_REPOSITORY%%/*}" -f name="${GITHUB_REPOSITORY#*/}" -F number="$PR_NUMBER" -f query='
    query($owner: String!, $name: String!, $number: Int!, $endCursor: String) {
      repository(owner: $owner, name: $name) { pullRequest(number: $number) {
        comments(first: 100, after: $endCursor) { pageInfo { hasNextPage endCursor }
          nodes { author { login } authorAssociation editor { login } body } } } } }' --jq '.data.repository.pullRequest.comments.nodes[]
    | select(.authorAssociation == "OWNER" or .authorAssociation == "MEMBER" or .authorAssociation == "COLLABORATOR")
    | select(.author != null and (.editor == null or .editor.login == .author.login))
    | [.author.login, (.body | split("\n")[0] | gsub("\r"; ""))] | @tsv' 2>/dev/null)
fi
# commented WHO ID VERB [ARG]: did WHO comment "/oomm VERB [ARG] [ID]" on this pull request?
# (/oomm approve <phase>, /oomm retier <tier>, /oomm confirm-expedite)
commented() {
  local who=$1 id=$2 verb=$3 arg=${4:-} login line item
  while IFS=$'\t' read -r login line; do
    [ -n "$login" ] || continue
    # shellcheck disable=SC2086  # split into words on purpose
    set -f; set -- $line; set +f
    [ "${1:-}" = /oomm ] && [ "${2:-}" = "$verb" ] || continue
    if [ -n "$arg" ]; then [ "${3:-}" = "$arg" ] || continue; item=${4:-}; else item=${3:-}; fi
    [ -z "$item" ] || [ "$item" = "$id" ] || continue
    [ "$(gh_approver "$login")" = "$who" ] && return 0
  done <<<"$pr_comments"
  return 1
}
# Without approvals_via_pr an approval names a person, but anyone can type a name. relay_check compares the
# person named with whoever committed the record (git authorship isn't proof either, but it makes relaying
# visible):
#   - "via pull request <this one>": the person's /oomm comment must be on this pull request;
#   - committed by the person named: accepted;
#   - committed by someone else, saying where it was given (--via): accepted, and listed for the reviewers;
#   - committed by someone else, saying nothing: refused.
# relay_check LABEL WHO VIA KEY_REGEX VERB [ARG]   (needs $rel and $id)
relayed=""
relay_check() {
  local label=$1 who=$2 via=$3 key=$4 verb=$5 arg=${6:-} ae an
  [ "$via_pr" = true ] && return 0           # comments are required anyway
  [ "$(member_count)" -gt 0 ] || return 0    # solo: nobody else to approve
  if [ -n "${PR_NUMBER:-}" ] && [ "$via" = "pull request $PR_NUMBER" ]; then
    [ -n "${GH_TOKEN:-}" ] || return 0       # run without access to the comments
    commented "$who" "$id" "$verb" ${arg:+"$arg"} ||
      appr+="- $label: recorded as given by '$who' on this pull request, but they haven't commented \`/oomm $verb${arg:+ $arg}\` here."$'\n'
    return 0
  fi
  IFS=$'\t' read -r ae an < <(git log --format='%ae%x09%an' -G "$key" -- "$rel" 2>/dev/null | head -n 1)
  [ -n "$ae$an" ] || return 0
  same_person "$who" "$an <$ae>" && return 0
  if [ -n "$via" ]; then
    relayed+="| $label | $who | $an | $via |"$'\n'
  else
    appr+="- $label: names '$who' as the approver, but $an <$ae> recorded it without saying where $who gave it. Record an approval given elsewhere with oomm.sh approve --by \"<name>\" --via \"<where>\"."$'\n'
  fi
}
# process.require_signed_approvals: git authorship can be typed by anyone, a signature can't. Each new approval
# must then come from the approver themself: their /oomm comment on this pull request, or the commit that
# recorded it signed with their own key. On GitHub, GitHub checks the signature (verified, made by the
# committer's account, whose login is the approver's github handle in the roster); elsewhere, or when the
# default branch has one, .oomm/allowed_signers (SSH keys, git's format) decides. A relayed approval
# (--via Slack, a call) can't be signed by the approver, so it needs their comment here instead.
sign_req=$(cfg '.process.require_signed_approvals // false')
signers=""
if [ "$sign_req" = true ] && [ "$via_pr" != true ]; then
  signers=$(mktemp "${TMPDIR:-/tmp}/oomm-signers.XXXXXX")
  git show "origin/$BASE_REF:.oomm/allowed_signers" >"$signers" 2>/dev/null && [ -s "$signers" ] || { rm -f "$signers"; signers=""; }
fi
# signed_check LABEL WHO KEY_REGEX VERB [ARG]   (needs $rel and $id)
signed_check() {
  local label=$1 who=$2 key=$3 verb=$4 arg=${5:-} sha st signer v login
  [ "$sign_req" = true ] && [ "$via_pr" != true ] || return 0
  commented "$who" "$id" "$verb" ${arg:+"$arg"} && return 0
  sha=$(git log --format=%H -G "$key" -- "$rel" 2>/dev/null | head -n 1)
  [ -n "$sha" ] || return 0
  if [ -n "$signers" ]; then
    IFS=$'\t' read -r st signer < <(git -c gpg.ssh.allowedSignersFile="$signers" log -1 --format='%G?%x09%GS' "$sha" 2>/dev/null)
    [ "$st" = G ] && same_person "$who" "$signer" && return 0
  elif [ -n "${GH_TOKEN:-}" ] && [ -n "${GITHUB_REPOSITORY:-}" ]; then
    IFS=$'\t' read -r v login < <(gh api "repos/$GITHUB_REPOSITORY/commits/$sha" --jq '[.commit.verification.verified, (.committer.login // "")] | @tsv' 2>/dev/null)
    [ "$v" = true ] && [ -n "$login" ] && same_person "$who" "$(gh_approver "$login")" && return 0
  else
    appr+="- $label: signatures can't be checked here (no GitHub access, and no .oomm/allowed_signers on $BASE_REF), so this approval isn't accepted (process.require_signed_approvals)."$'\n'
    return 0
  fi
  appr+="- $label: commit ${sha:0:7} isn't signed by $who. With process.require_signed_approvals, $who records it in a commit signed with their own key, or comments \`/oomm $verb${arg:+ $arg}\` on this pull request."$'\n'
}
# by_who / by_via FIELD: "Name <email> via where on YYYY-MM-DD[, from tier]" -> the person / the where
by_who() { printf '%s' "$1" | sed -E 's/ on [0-9]{4}-[0-9]{2}-[0-9]{2}.*$//; s/ via .*$//'; }
by_via() { printf '%s' "$1" | sed -E 's/ on [0-9]{4}-[0-9]{2}-[0-9]{2}.*$//' | sed -n 's/^.* via //p'; }
expedite_tiers=$(cfg '(.process.expedite_tiers // ["hotfix"]) | join(" ")')
appr=""
if [ -n "$items" ]; then
  basef=$(mktemp "${TMPDIR:-/tmp}/oomm-base.XXXXXX")
  while IFS= read -r f; do
    rel=$(relpath "$f"); id=$(fm "$f" id); tier=$(fm "$f" tier)
    git show "origin/$BASE_REF:$rel" >"$basef" 2>/dev/null || : >"$basef"
    # The tier, against the default branch's copy or else the item's first commit: a retier that drops approval
    # gates must have been agreed by someone who may approve the first gate it drops (oomm.sh retier).
    orig=$(fm "$basef" tier)
    if [ -z "$orig" ]; then
      fc=$(git log --format=%H --diff-filter=A -- "$rel" 2>/dev/null | tail -n 1)
      [ -n "$fc" ] && orig=$(fm <(git show "$fc:$rel" 2>/dev/null) tier)
    fi
    dropped=""; [ -n "$orig" ] && [ "$orig" != "$tier" ] && dropped=$(dropped_gates "$orig" "$tier" | tr '\n' ' ' | sed 's/ $//')
    if [ -n "$dropped" ]; then
      rb=$(fm "$f" retiered_by)
      who=$(by_who "$rb")
      if [ -z "$who" ]; then
        appr+="- $id: changed from $orig to $tier, skipping the $dropped approvals, and nobody is recorded as agreeing (use oomm.sh retier)."$'\n'
      else
        p=$(approver_problem "$who" "${dropped%% *}"); [ -z "$p" ] || appr+="- $id, retier from $orig to $tier: $p"$'\n'
        relay_check "$id, retier to $tier" "$who" "$(by_via "$rb")" '^retiered_by:' retier "$tier"
        signed_check "$id, retier to $tier" "$who" '^retiered_by:' retier "$tier"
        if [ "$via_pr" = true ] && ! commented "$who" "$id" retier "$tier"; then
          appr+="- $id: '$who' hasn't commented \`/oomm retier $tier\` on this pull request (this project requires that to skip approvals)."$'\n'
        fi
      fi
    fi
    for ph in $(tier_phases "$tier"); do
      g=$(gate_of "$ph") || continue
      [ "$(fm "$f" "$g")" = true ] || continue
      [ "$(fm "$basef" "$g")" = true ] && continue   # approved before this pull request
      by=$(fm "$f" "${g}_by")
      case "$by" in
        EXPEDITED*)
          if [ "$(fm "$f" expedited)" != true ] || ! in_list "$tier" "$expedite_tiers"; then
            appr+="- $id, $ph: marked as expedited, but it isn't an expedited item of a tier that allows it ($expedite_tiers)."$'\n'
          fi
          continue ;;
      esac
      who=$(by_who "$by")
      if [ -z "$who" ]; then
        appr+="- $id, $ph: approved, but nobody is named (${g}_by is empty)."$'\n'
      else
        p=$(approver_problem "$who" "$ph"); [ -z "$p" ] || appr+="- $id, $ph: $p"$'\n'
        p=$(distinct_problem "$who" "$ph" "$f"); [ -z "$p" ] || appr+="- $id, $ph: $p"$'\n'
        relay_check "$id, $ph" "$who" "$(by_via "$by")" "^${g}:[[:space:]]*true" approve "$ph"
        signed_check "$id, $ph" "$who" "^${g}:[[:space:]]*true" approve "$ph"
      fi
      if [ "$via_pr" = true ] && [ -n "$who" ] && ! commented "$who" "$id" approve "$ph"; then
        appr+="- $id, $ph: '$who' hasn't commented \`/oomm approve $ph\` on this pull request (this project requires that)."$'\n'
      fi
    done
    c=$(fm "$f" expedite_confirmed_by)
    if [ -n "$c" ] && [ "$c" != "$(fm "$basef" expedite_confirmed_by)" ]; then
      first=""; for ph in $(tier_phases "$tier"); do [ "$ph" = implement ] && break; gate_of "$ph" >/dev/null && { first=$ph; break; }; done
      who=$(by_who "$c")
      if [ -n "$first" ]; then p=$(approver_problem "$who" "$first"); [ -z "$p" ] || appr+="- $id, expedite confirmation: $p"$'\n'; fi
      relay_check "$id, expedite confirmation" "$who" "$(by_via "$c")" '^expedite_confirmed_by:[[:space:]]*[^[:space:]]' confirm-expedite
      signed_check "$id, expedite confirmation" "$who" '^expedite_confirmed_by:[[:space:]]*[^[:space:]]' confirm-expedite
      if [ "$via_pr" = true ] && ! commented "$who" "$id" confirm-expedite; then
        appr+="- $id: '$who' hasn't commented \`/oomm confirm-expedite\` on this pull request (this project requires that)."$'\n'
      fi
    fi
    # With approvals_via_pr, an expedite (which anyone at a keyboard can start) merges only once an approver
    # has confirmed it here; otherwise it would skip every approval this setting exists for.
    if [ "$via_pr" = true ] && [ "$(fm "$f" expedited)" = true ] && [ -z "$c" ]; then
      appr+="- $id was expedited: before it merges, an approver comments \`/oomm confirm-expedite\` on this pull request (process.approvals_via_pr)."$'\n'
    fi
  done <<<"$items"
  rm -f "$basef"
fi
[ -z "$signers" ] || rm -f "$signers"
if [ -n "$appr" ]; then
  fail=1; body+=$'\n'"#### ❌ Approvals that can't be accepted"$'\n'"$appr"
fi
if [ -n "$relayed" ]; then
  body+=$'\n'"#### Approvals recorded by someone else"$'\n'"Given elsewhere and recorded by another person: check with the approver if in doubt."$'\n\n'"| Item, stage | Approver | Recorded by | Where |"$'\n'"|---|---|---|---|"$'\n'"$relayed"
fi

# A trivial item is for changes with no behaviour change; a large one is probably the wrong tier. A warning,
# not a failure: the line count is a hint, and a long copy change is still trivial.
max=$(cfg '.process.trivial_max_lines // 50')
if [ -n "$items" ] && [ -n "$code" ] && [ "${max:-0}" -gt 0 ] 2>/dev/null &&
   [ "$(while IFS= read -r f; do fm "$f" tier; done <<<"$items" | sort -u)" = trivial ]; then
  lines=0
  while IFS=$'\t' read -r a d p; do
    [ "$a" = - ] && continue   # binary file
    grep -qE "$EXEMPT_REGEX" <<<"$p" && continue
    lines=$((lines + a + d))
  done < <(git diff --numstat "origin/$BASE_REF"...HEAD)
  if [ "$lines" -gt "$max" ]; then
    body+=$'\n'"#### ⚠️ A trivial item that changes $lines lines of code"$'\n'"Trivial is for changes with no behaviour change (copy, formatting, a config value), and this project expects at most $max lines (\`process.trivial_max_lines\`). If behaviour changes, it needs a feature, bug or tech item, with their review and approvals."$'\n'
  fi
fi

stop=$(echo '{"stop_hook_active":false}' | bash "$(dirname "$BIN")/hooks/check-on-stop.sh" 2>&1 >/dev/null) || {
  fail=1; body+=$'\n'"#### ❌ Records are inconsistent"$'\n'"$(printf '%s\n' "$stop" | grep '^- ')"$'\n'
}

# Each AI tool's files are generated from AGENTS.md, .agents/skills/ and .oomm/agents/; they must match.
# (Uses the default branch's generator; skipped when this pull request changes the generator itself.)
if ! grep -qx '.oomm/tools.sh' <<<"$changed"; then
  tc=$(bash "$BIN" tools check 2>&1) || {
    fail=1; body+=$'\n'"#### ❌ AI tool files are out of date or were edited by hand"$'\n'"$(printf '%s\n' "$tc" | grep '^  ' | sed 's/^  /- /')"$'\n'"Edit the sources (\`AGENTS.md\`, \`.agents/skills/\`, \`.oomm/agents/\`), then run \`bash .oomm/oomm.sh tools sync\`."$'\n'
  }
fi

drift=$(bash "$BIN" drift "origin/$BASE_REF" 2>/dev/null)
case "$drift" in "No documentation drift"*) ;; "") ;; *) body+=$'\n'"#### Docs that may need updating"$'\n'"$drift"$'\n' ;; esac

[ "$fail" = 0 ] && body+=$'\n'"✅ Process check passed."$'\n'
body+=$'\n'"<sub>Approve from here: comment \`/oomm approve <phase> [<item>]\` (the rest of your comment is recorded as your words).</sub>"

printf '%s\n' "$body"
if [ -n "${GH_TOKEN:-}" ] && [ -n "${PR_NUMBER:-}" ]; then
  existing=$(gh api "repos/$GITHUB_REPOSITORY/issues/$PR_NUMBER/comments" --paginate \
    --jq "[.[] | select(.user.login == \"github-actions[bot]\" and (.body | startswith(\"$MARK\")))][0].id // empty" 2>/dev/null | head -n 1)
  if [ -n "$existing" ]; then
    gh api -X PATCH "repos/$GITHUB_REPOSITORY/issues/comments/$existing" -f body="$body" >/dev/null 2>&1 || echo "(couldn't update the comment)"
  else
    gh pr comment "$PR_NUMBER" --repo "$GITHUB_REPOSITORY" --body "$body" >/dev/null 2>&1 || echo "(couldn't comment; forks get a read-only token)"
  fi
fi
exit "$fail"
