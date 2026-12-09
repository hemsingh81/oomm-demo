#!/usr/bin/env bash
# oomm.sh - the Oomm process engine. AI assistants run it; people and CI can too.
# Every change to a work item's phase or approvals goes through here, so the rules
# (order of phases, documents present, approver roles) are applied the same way every time.
#
#   .oomm/oomm.sh help
set -uo pipefail
# The project is the repository this script belongs to (CI points OOMM_ROOT at the pull request checkout).
export OOMM_ROOT="${OOMM_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"

die() { echo "oomm: $*" >&2; exit 1; }
command -v jq >/dev/null || die "jq is required (brew install jq / apt install jq)."
command -v git >/dev/null || die "git is required."
# shellcheck source=tools.sh
. "$(dirname "$0")/tools.sh"
# shellcheck source=tracker.sh
. "$(dirname "$0")/tracker.sh"

clean() { printf '%s' "$1" | tr -d '\\#\r' | tr '\n|' ' /'; }   # safe inside front matter and tables
clean_cell() { printf '%s' "$1" | tr -d '\r' | tr '\n|' ' /'; }   # safe inside a table row; keeps "#12"
no_flag() { case "$1" in --*) die "'$1' looks like an option, not a value this command takes. Run: oomm.sh $2 --help" ;; esac; }
slugify() { lower "$1" | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//' | cut -c1-50; }
days_ago() { date -v-"$1"d +%Y-%m-%d 2>/dev/null || date -d "$1 days ago" +%Y-%m-%d 2>/dev/null; }

item_file() {
  local x=${1:-}
  [ -n "$x" ] || die "a work item id is required"
  if [ -f "$ROOT/docs/work/$x/work.md" ]; then echo "$ROOT/docs/work/$x/work.md"; return; fi
  if [ -f "$x/work.md" ]; then echo "$x/work.md"; return; fi
  if [ -f "$x" ]; then echo "$x"; return; fi
  die "no work item '$x' in docs/work/ on this branch. Find it with: oomm.sh find <words>  or  oomm.sh status $x"
}

# Changing an item's records away from its own branch causes merge conflicts; say so.
note_branch() {
  local br
  br=$(fm "$1" branch)
  [ "$br" = "$(current_branch)" ] && return 0
  in_list "$(fm "$1" phase)" "$FOLLOW_UP_PHASES" && return 0
  echo "note: $(fm "$1" id) belongs to branch '$br' but you are on '$(current_branch)'. Record changes on its branch to avoid merge conflicts." >&2
}

log_row() {   # WORKFILE PHASE NOTE
  local lf
  lf=$(log_file "$1")
  if [ ! -f "$lf" ]; then
    if [ -f "$ROOT/docs/work/_templates/log.md" ]; then sed "s/<id>/$(fm "$1" id)/" "$ROOT/docs/work/_templates/log.md" >"$lf"
    else printf '| When (UTC) | Phase | Note | Who |\n|------------|-------|------|-----|\n' >"$lf"; fi
  fi
  [ -n "$(tail -c 1 "$lf")" ] && echo >>"$lf"
  printf '| %s | %s | %s | %s |\n' "$(now_utc)" "$2" "$(clean_cell "$3")" "$(clean "$(me)")" >>"$lf"
}

set_heading() {   # FILE TEXT -> replaces "<title>" in the first "# " heading after the front matter
  local tmp="$1.oomm.$$"
  OOMM_T=$2 awk 'NR == 1 && /^---/ { fm = 1; print; next }
    fm && /^---/ { fm = 0; print; next }
    !fm && !done && /^# / && (i = index($0, "<title>")) {
      $0 = substr($0, 1, i - 1) ENVIRON["OOMM_T"] substr($0, i + 7); done = 1 }
    { print }' "$1" >"$tmp" && mv "$tmp" "$1"
}

# handoff_set FILE STATE NEXT -> rewrite the State and Next step lines of the Handoff section
handoff_set() {
  local tmp="$1.oomm.$$"
  awk -v st="$(clean "$2")" -v nx="$(clean "$3")" '
    /^## / { inh = ($0 ~ /^## Handoff/) }
    inh && /^- \*\*State:\*\*/ { print "- **State:** " st; next }
    inh && /^- \*\*Next step:\*\*/ { print "- **Next step:** " nx; next }
    { print }' "$1" >"$tmp" && mv "$tmp" "$1"
}
next_step_text() {   # PHASE -> what goes in "Next step" after a phase change
  if [ "$1" = done ]; then echo "None: done."
  elif [ "${CI:-}" = "true" ]; then echo "Start $1 with skill $(skill_of "$1")."
  else echo "$HANDOFF_TODO"; fi
}

# ---------------------------------------------------------------- work items
cmd_new() {
  local id=${1:-} tier=${2:-} title=${3:-} parent=none dir f first branch ticket=""
  [ $# -ge 3 ] || die "usage: new <id> <tier> \"<title>\" [--parent <id>] [--ticket <key>]"
  no_flag "$id" new; no_flag "$tier" new; no_flag "$title" new
  shift 3
  while [ $# -gt 0 ]; do
    case "$1" in
      --parent) no_flag "${2:-}" new; parent=${2:-none}; shift 2 || die "'$1' needs a value" ;;
      --ticket) no_flag "${2:-}" new; ticket=${2:-}; shift 2 || die "'$1' needs a value" ;;
      *) die "unknown option $1" ;;
    esac
  done
  echo "$id" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9._-]*$' || die "id '$id' may only contain letters, digits, '.', '_' and '-'"
  in_list "$tier" "$TIERS" || die "tier '$tier' isn't enabled. Enabled tiers: $TIERS"
  [ -n "$title" ] || die "a title is required"
  if [ -n "$ticket" ]; then
    tracker_configured || die "--ticket needs a tracker: set tracker.type in .oomm/config.json (oomm-init)"
    ticket=$(tracker_key "$ticket") || die "'$ticket' isn't a $(tracker_name) ticket key"
  elif tracker_configured; then
    ticket=$(tracker_ticket_of_id "$id") || ticket=""   # an id like ABC-123 names its ticket
  fi
  dir="$ROOT/docs/work/$id"
  [ -e "$dir" ] && die "docs/work/$id already exists"
  [ -f "$ROOT/docs/work/_templates/work.md" ] || die "docs/work/_templates/work.md is missing"
  mkdir -p "$dir"; f="$dir/work.md"
  cp "$ROOT/docs/work/_templates/work.md" "$f"
  first=$(tier_phases "$tier" | awk '{print $1}')
  branch=$(current_branch)
  fm_set "$f" id "$id"
  fm_set "$f" title "$(clean "$title")"
  fm_set "$f" tier "$tier"
  fm_set "$f" branch "${branch:-none}"
  fm_set "$f" phase "$first"
  fm_set "$f" parent "$parent"
  fm_set "$f" requested_by "$(me)"
  fm_set "$f" owner "$(me)"
  fm_set "$f" waiting_on "$(waiting_for "$first")"
  fm_set "$f" created "$(today)"
  fm_set "$f" ticket "${ticket:-none}"
  set_heading "$f" "$(clean_cell "$title")"
  handoff_set "$f" "Created as a $tier; phase $first." "$(next_step_text "$first")"
  log_row "$f" "$first" "Work item created ($tier)."
  bash "$OOMM_DIR/oomm.sh" items --refresh --quiet >/dev/null 2>&1 || true
  echo "Created docs/work/$id/work.md · tier: $tier · phases: $(remaining "$tier" "$first")"
  echo "Next: $first (skill $(skill_of "$first")). Fill in the Handoff section before you stop."
  if [ -n "$ticket" ]; then
    tracker_attach "$f" "$ticket"
    tracker_notify "$f" "work item created as a $tier."
  fi
}

# advance_once WORKFILE NOTE -> finish the current phase and move to the next
advance_once() {
  local f=$1 note=$2 id tier phase phases out g nxt skill wait owner myroles problem
  id=$(fm "$f" id); tier=$(fm "$f" tier); phase=$(fm "$f" phase); phases=$(tier_phases "$tier")
  [ -n "$phases" ] || die "$id: tier '$tier' isn't enabled ($TIERS)"
  [ "$phase" = done ] && die "$id is already done"
  in_list "$phase" "$phases" || die "$id: phase '$phase' isn't part of the $tier process. Use: oomm.sh reset $id <phase>"
  out=$(output_of "$phase")
  if [ -n "$out" ] && [ ! -f "$(dirname "$f")/$out" ]; then die "$id: write $out before leaving '$phase'"; fi
  if g=$(gate_of "$phase") && [ "$(fm "$f" "$g")" != "true" ]; then
    die "$id: '$phase' needs approval first. Present $out, then record it with: oomm.sh approve $id $phase --quote \"<the approver's words>\""
  fi
  nxt=$(next_phase "$tier" "$phase")
  if [ "$nxt" = done ] && [ "$(fm "$f" expedited)" = "true" ] && [ -z "$(fm "$f" expedite_confirmed_by)" ]; then
    die "$id was expedited. Before closing it, an approver must confirm after the fact: oomm.sh confirm-expedite $id --quote \"<their words>\" (and --by \"<name>\" --via \"<where>\" when the approver isn't at this keyboard)"
  fi
  if [ "$nxt" = done ] && [ "$(current_branch)" = "$(fm "$f" branch)" ]; then   # done freezes the code as committed
    problem=$(uncommitted_code)
    [ -z "$problem" ] || die "$id: $(uncommitted_message "$problem" "closing the item")"
  fi
  wait=$(waiting_for "$nxt")
  fm_set "$f" phase "$nxt"
  fm_set "$f" waiting_on "$wait"
  note=$(printf '%s' "${note:-Done}" | sed 's/[. ]*$//')
  log_row "$f" "$phase" "$note. Next: $nxt."
  handoff_set "$f" "Phase $nxt since $(today). Last: $note." "$(next_step_text "$nxt")"
  skill=$(skill_of "$nxt")
  if [ "$nxt" = done ]; then echo "$id is done."; return 0; fi
  echo "$id moved to '$nxt'. Remaining: $(remaining "$tier" "$nxt"). Next skill: $skill."
  if [ "$(member_count)" -gt 0 ]; then
    owner=$(phase_owner "$nxt"); myroles=$(member_roles "$(me)")
    if [ -n "$owner" ] && ! in_list "$owner" "$myroles"; then
      echo "STOP: '$nxt' is usually done by $owner ($(members_with_roles "$owner")). Update the Handoff, tell the user who to notify, and continue only if the user says they will do it themselves."
    fi
  fi
}

cmd_advance() {
  local id="" note="" to="" f a
  while [ $# -gt 0 ]; do
    case "$1" in
      --to) [ $# -ge 2 ] || die "--to needs a phase"; no_flag "$2" advance; to=$2; shift 2 || die "'$1' needs a value" ;;
      *) if [ -z "$id" ]; then id=$1; else no_flag "$1" advance; note=$1; fi; shift ;;
    esac
  done
  f=$(item_file "$id") || exit 1
  note_branch "$f"
  local from
  from=$(fm "$f" phase)
  if [ -z "$to" ]; then
    advance_once "$f" "$note"
    tracker_notify "$f" "finished $from${note:+ ($note)}."
    return
  fi
  in_list "$to" "$(tier_phases "$(fm "$f" tier)")" || die "'$to' isn't part of the $(fm "$f" tier) process"
  local cur ti ci
  cur=$(fm "$f" phase)
  [ "$cur" = "$to" ] && { echo "$(fm "$f" id) is already at '$to'."; return; }
  ti=$(index_of "$to" "$(tier_phases "$(fm "$f" tier)")"); ci=$(index_of "$cur" "$(tier_phases "$(fm "$f" tier)")")
  [ "$ti" -gt "$ci" ] || die "'$to' comes before the current phase '$cur'. To go back, use: oomm.sh reset $(fm "$f" id) $to \"<reason>\""
  while [ "$(fm "$f" phase)" != "$to" ]; do
    advance_once "$f" "${note:-Caught up}" | grep -v '^STOP:' || exit 1
  done
  echo "$(fm "$f" id) is at '$to'."
  tracker_notify "$f" "caught up from $from to $to${note:+ ($note)}."
}

# process.approvals_via_pr: approvals are recorded only by the GitHub workflow from /oomm comments.
require_pr_approval() {   # WHAT
  [ "$(cfg '.process.approvals_via_pr // false')" = true ] || return 0
  [ "${CI:-}" = true ] && return 0
  case "$1" in
    confirm-expedite) die "this project records approvals only from pull request comments: the approver comments '/oomm confirm-expedite' on the pull request." ;;
    retier:*) die "this project records approvals only from pull request comments, and a ${1#retier:} skips approval gates: someone who may approve them comments '/oomm retier ${1#retier:}' on the pull request." ;;
  esac
  die "this project records approvals only from pull request comments: the approver comments '/oomm approve $1' on the pull request (push the branch and open one first)."
}

cmd_approve() {
  local id=${1:-} phase=${2:-} by via="" quote="" f tier phases g out problem
  [ $# -ge 2 ] || die "usage: approve <id> <phase> --quote \"<approver's words>\" [--by \"Name <email>\"] [--via \"where\"]"
  shift 2
  by=$(me)
  while [ $# -gt 0 ]; do
    case "$1" in
      --by) by=${2:-}; shift 2 || die "'$1' needs a value" ;;
      --via) via=${2:-}; shift 2 || die "'$1' needs a value" ;;
      --quote) quote=${2:-}; shift 2 || die "'$1' needs a value" ;;
      *) die "unknown option $1" ;;
    esac
  done
  [ -n "$quote" ] || die "an approval needs the approver's own words: add --quote \"<what they said>\". Never approve without a person saying so."
  require_pr_approval "$phase"
  problem=$(relay_problem "$by" "$via"); [ -z "$problem" ] || die "$problem"
  f=$(item_file "$id") || exit 1
  note_branch "$f"
  id=$(fm "$f" id); tier=$(fm "$f" tier); phases=$(tier_phases "$tier")
  in_list "$phase" "$phases" || die "'$phase' isn't part of the $tier process ($phases)"
  g=$(gate_of "$phase") || die "'$phase' isn't an approval gate in this project (gates: $GATES)"
  out=$(output_of "$phase")
  [ -f "$(dirname "$f")/$out" ] || die "$out doesn't exist yet: nothing to approve"
  if [ "$phase" = release ]; then   # the release approval freezes the code as committed (the PR check holds it there)
    problem=$(uncommitted_code)
    [ -z "$problem" ] || die "$(uncommitted_message "$problem" "the release approval")"
  fi
  problem=$(approver_problem "$by" "$phase")
  [ -z "$problem" ] || die "$problem"
  problem=$(distinct_problem "$by" "$phase" "$f")
  [ -z "$problem" ] || die "$problem"
  fm_set "$f" "$g" true
  fm_set "$f" "${g}_by" "$(clean "$by")${via:+ via $(clean "$via")} on $(today)"
  fm_set "$f" waiting_on ""
  echo "Approved '$phase' for $id ($by)."
  if [ "$(fm "$f" phase)" = "$phase" ]; then
    advance_once "$f" "Approved by $by${via:+ via $via}: \"$quote\""
  else
    log_row "$f" "$phase" "Approved by $by${via:+ via $via}: \"$quote\"."
  fi
  tracker_notify "$f" "$phase approved by $(printf '%s' "$by" | sed 's/ *<.*//')${via:+ via $via}: \"$quote\""
}

cmd_reset() {
  local id=${1:-} phase=${2:-} reason=${3:-} f tier phases on=false p g
  [ $# -ge 2 ] || die "usage: reset <id> <phase> \"<reason>\""
  no_flag "$phase" reset; no_flag "$reason" reset
  f=$(item_file "$id") || exit 1
  note_branch "$f"
  id=$(fm "$f" id); tier=$(fm "$f" tier); phases=$(tier_phases "$tier")
  in_list "$phase" "$phases" || die "'$phase' isn't part of the $tier process ($phases)"
  for p in $phases; do
    [ "$p" = "$phase" ] && on=true
    $on || continue
    if g=$(gate_of "$p"); then fm_set "$f" "$g" false; fm_set "$f" "${g}_by" ""; fi
  done
  fm_set "$f" phase "$phase"
  fm_set "$f" waiting_on "$(waiting_for "$phase")"
  log_row "$f" "$phase" "Reopened at '$phase'${reason:+: $reason}. Approvals from here on were cleared."
  handoff_set "$f" "Reopened at $phase on $(today)${reason:+: $reason}." "$(next_step_text "$phase")"
  echo "$id reopened at '$phase'. Approvals from '$phase' onward were cleared. Remaining: $(remaining "$tier" "$phase")."
  tracker_notify "$f" "reopened at $phase${reason:+: $reason}."
}

# A different kind of work: the item starts again at the new tier's first phase, with no approvals. A retier
# that drops approval gates the old tier had is agreed like an approval: by someone who may approve the
# first gate it drops, in their words (and, with approvals_via_pr, only from a pull request comment).
cmd_retier() {
  local id=${1:-} new=${2:-} by via="" quote="" f old dropped gate first p g
  [ $# -ge 2 ] || die "usage: retier <id> <tier> --quote \"<who asked, in their words>\" [--by \"Name <email>\"] [--via \"where\"]"
  shift 2
  by=$(me)
  while [ $# -gt 0 ]; do
    case "$1" in
      --by) by=${2:-}; shift 2 || die "'$1' needs a value" ;;
      --via) via=${2:-}; shift 2 || die "'$1' needs a value" ;;
      --quote) quote=${2:-}; shift 2 || die "'$1' needs a value" ;;
      *) die "unknown option $1" ;;
    esac
  done
  [ -n "$quote" ] || die "a retier needs the words of the person who asked for it: add --quote \"<what they said>\""
  f=$(item_file "$id") || exit 1
  note_branch "$f"
  id=$(fm "$f" id); old=$(fm "$f" tier)
  in_list "$new" "$TIERS" || die "tier '$new' isn't enabled. Enabled tiers: $TIERS"
  [ "$new" != "$old" ] || die "$id is already a $old"
  dropped=$(dropped_gates "$old" "$new" | tr '\n' ' ' | sed 's/ $//')
  if [ -n "$dropped" ]; then
    require_pr_approval "retier:$new"
    gate=${dropped%% *}
    p=$(approver_problem "$by" "$gate")
    [ -z "$p" ] || die "a $new skips approvals a $old needs ($dropped), so someone who may approve '$gate' must agree. $p"
    p=$(relay_problem "$by" "$via"); [ -z "$p" ] || die "$p"
  fi
  first=$(tier_phases "$new" | awk '{print $1}')
  for p in $GATES; do g=$(gate_of "$p") || continue; fm_set "$f" "$g" false; fm_set "$f" "${g}_by" ""; done
  fm_set "$f" expedited false
  fm_set "$f" expedite_confirmed_by ""
  fm_set "$f" tier "$new"
  fm_set "$f" phase "$first"
  fm_set "$f" waiting_on "$(waiting_for "$first")"
  fm_set "$f" retiered_by "$(clean "$by")${via:+ via $(clean "$via")} on $(today), from $old"
  log_row "$f" "$first" "Retiered from $old to $new by $by${via:+ via $via}: \"$quote\". Every approval was cleared."
  handoff_set "$f" "Retiered from $old to $new on $(today); phase $first." "$(next_step_text "$first")"
  echo "$id is now a $new, at '$first'. Every approval was cleared. Phases: $(remaining "$new" "$first")."
  tracker_notify "$f" "retiered from $old to $new by $(printf '%s' "$by" | sed 's/ *<.*//')${via:+ via $via}: \"$quote\""
}

cmd_wait() {
  local f
  [ $# -ge 2 ] || die "usage: wait <id> \"<who: what>\"   (empty text clears it)"
  no_flag "$2" wait
  f=$(item_file "$1") || exit 1
  note_branch "$f"
  fm_set "$f" waiting_on "$(clean "$2")"
  if [ -n "$2" ]; then log_row "$f" "$(fm "$f" phase)" "Waiting on: $2"; else log_row "$f" "$(fm "$f" phase)" "No longer waiting."; fi
  echo "$(fm "$f" id): waiting on ${2:-nobody}."
}

cmd_take() {
  local f prev
  f=$(item_file "${1:-}") || exit 1
  note_branch "$f"
  prev=$(fm "$f" owner)
  fm_set "$f" owner "$(me)"
  log_row "$f" "$(fm "$f" phase)" "Picked up by $(me)${prev:+ from $prev}."
  echo "$(fm "$f" id) is now owned by $(me). Read its Handoff and Context and decisions first."
}

# Emergency: record the gates before implement as expedited, so a fix can start now.
cmd_expedite() {
  local id=${1:-} reason=${2:-} quote="" f tier allowed g n=0
  [ $# -ge 2 ] || die "usage: expedite <id> \"<reason>\" --quote \"<who asked, in their words>\""
  shift 2
  while [ $# -gt 0 ]; do case "$1" in --quote) quote=${2:-}; shift 2 || die "'$1' needs a value" ;; *) die "unknown option $1" ;; esac; done
  [ -n "$quote" ] || die "add --quote with the words of the person who asked to expedite"
  f=$(item_file "$id") || exit 1
  id=$(fm "$f" id); tier=$(fm "$f" tier)
  allowed=$(cfg '(.process.expedite_tiers // ["hotfix"]) | join(" ")'); [ -n "$allowed" ] || allowed=hotfix
  in_list "$tier" "$allowed" || die "only these tiers can be expedited: $allowed (this one is $tier)"
  for g in $(gates_before "$tier" implement); do
    if [ "$(fm "$f" "$g")" != "true" ]; then
      fm_set "$f" "$g" true
      fm_set "$f" "${g}_by" "EXPEDITED by $(clean "$(me)") on $(today), to be confirmed"
      n=$((n + 1))
    fi
  done
  fm_set "$f" expedited true
  fm_set "$f" expedite_confirmed_by ""
  log_row "$f" "$(fm "$f" phase)" "EXPEDITED ($reason): \"$quote\". $n approval(s) deferred; an approver must confirm before the item closes."
  echo "$id expedited: approvals before implement are deferred. Write short requirement.md and plan.md, then: oomm.sh advance $id --to implement"
  echo "Before it can close, an approver must run or authorise: oomm.sh confirm-expedite $id --quote \"<their words>\" (and --by \"<name>\" --via \"<where>\" when the approver isn't at this keyboard)"
  tracker_notify "$f" "EXPEDITED ($reason): approvals before implement are deferred and must be confirmed before it closes."
}

cmd_confirm_expedite() {
  local id=${1:-} by via="" quote="" f tier first problem g
  [ $# -ge 1 ] || die "usage: confirm-expedite <id> --by \"Name <email>\" --quote \"<their words>\" [--via \"where\"]"
  shift
  by=$(me)
  while [ $# -gt 0 ]; do case "$1" in --by) by=${2:-}; shift 2 || die "'$1' needs a value" ;; --via) via=${2:-}; shift 2 ;; --quote) quote=${2:-}; shift 2 ;; *) die "unknown option $1" ;; esac; done
  [ -n "$quote" ] || die "add --quote with the approver's words"
  require_pr_approval confirm-expedite
  problem=$(relay_problem "$by" "$via"); [ -z "$problem" ] || die "$problem"
  f=$(item_file "$id") || exit 1
  [ "$(fm "$f" expedited)" = "true" ] || die "$(fm "$f" id) wasn't expedited"
  tier=$(fm "$f" tier)
  first=""; for g in $(tier_phases "$tier"); do [ "$g" = implement ] && break; gate_of "$g" >/dev/null && { first=$g; break; }; done
  if [ -n "$first" ]; then problem=$(approver_problem "$by" "$first"); [ -z "$problem" ] || die "$problem"; fi
  fm_set "$f" expedite_confirmed_by "$(clean "$by")${via:+ via $(clean "$via")} on $(today)"
  log_row "$f" "$(fm "$f" phase)" "Expedite confirmed after the fact by $by${via:+ via $via}: \"$quote\"."
  echo "Expedite of $(fm "$f" id) confirmed by $by."
  tracker_notify "$f" "expedite confirmed after the fact by $(printf '%s' "$by" | sed 's/ *<.*//')."
}

# ---------------------------------------------------------------- migrating from other frameworks
# Spec Kit, Kiro and BMAD work becomes work items; Cursor, Windsurf, Cline, Kiro, Spec Kit and Aider rules
# are copied into docs/engineering/imported/. Approvals are never carried over: each item starts at its
# tier's first phase with the imported documents in place, and people approve them the usual way.
mig_title() {   # FILE FALLBACK -> the first heading, without a "Feature Specification:"-style prefix
  local t=""
  [ -f "$1" ] && t=$(awk '/^# /{sub(/^# +/, ""); print; exit}' "$1" | sed -E 's/^[^:]{1,40}: +//')
  case "$(lower "$t")" in "" | requirements | "requirements document" | "bugfix requirements"* | "feature specification" | prd | "product requirements document")
    t=$(tr '_-' '  ' <<<"$2") ;;
  esac
  clean "$t"
}
mig_id() {   # NAME -> a valid work item id
  if grep -Eq '^[A-Za-z0-9][A-Za-z0-9._-]*$' <<<"$1"; then printf '%s' "$1"; else slugify "$1"; fi
}
# Sources, one per line: item|<framework>|<tier>|<id>|<title>|<parent>|<file:phase>,…   rule|<src>|<dest name>
mig_scan() {
  local d f n prd="" tier
  for d in "$ROOT"/specs/*/; do
    [ -f "$d/spec.md" ] || continue
    n=$(basename "$d")
    printf 'item|Spec Kit|feature|%s|%s||%s\n' "$(mig_id "$n")" "$(mig_title "$d/spec.md" "$n")" \
      "$(for f in spec.md:spec plan.md:plan research.md:plan data-model.md:plan quickstart.md:plan tasks.md:impl-plan; do
           [ -f "$d/${f%%:*}" ] && printf '%s%s,' "$(relpath "$d")" "$f"; done)"
  done
  for d in "$ROOT"/.kiro/specs/*/; do
    [ -f "$d/requirements.md" ] || [ -f "$d/bugfix.md" ] || continue
    n=$(basename "$d"); tier=feature; [ -f "$d/bugfix.md" ] && tier=bug
    printf 'item|Kiro|%s|%s|%s||%s\n' "$tier" "$(mig_id "$n")" "$(mig_title "$d/requirements.md" "$n")" \
      "$(for f in requirements.md:requirement bugfix.md:requirement design.md:plan tasks.md:impl-plan; do
           [ -f "$d/${f%%:*}" ] && printf '%s%s,' "$(relpath "$d")" "$f"; done)"
  done
  if [ -f "$ROOT/docs/prd.md" ]; then
    prd=$(mig_id "$(slugify "$(mig_title "$ROOT/docs/prd.md" product)")"); [ -n "$prd" ] || prd=product
    printf 'item|BMAD|initiative|%s|%s||%s\n' "$prd" "$(mig_title "$ROOT/docs/prd.md" Product)" \
      "$(for f in brief.md:discovery project-brief.md:discovery prd.md:requirement architecture.md:plan; do
           [ -f "$ROOT/docs/${f%%:*}" ] && printf 'docs/%s,' "$f"; done)"
  fi
  for f in "$ROOT"/docs/stories/*.md; do
    [ -f "$f" ] || continue
    n=$(basename "$f" .md); n=${n%.story}
    printf 'item|BMAD|feature|story-%s|%s|%s|%s:requirement,\n' "$(mig_id "$n")" "$(mig_title "$f" "Story $n")" "$prd" "$(relpath "$f")"
  done
  for f in "$ROOT"/.cursorrules "$ROOT"/.windsurfrules "$ROOT"/CONVENTIONS.md "$ROOT"/.specify/memory/constitution.md; do
    [ -f "$f" ] || continue
    case "$f" in
      */.cursorrules) n=cursor-rules ;; */.windsurfrules) n=windsurf-rules ;;
      */CONVENTIONS.md) n=aider-conventions ;; *) n=speckit-constitution ;;
    esac
    printf 'rule|%s|%s\n' "$(relpath "$f")" "$n"
  done
  [ -f "$ROOT/.clinerules" ] && printf 'rule|.clinerules|cline-rules\n'
  for f in "$ROOT"/.cursor/rules/*.md* "$ROOT"/.windsurf/rules/*.md "$ROOT"/.clinerules/*.md "$ROOT"/.kiro/steering/*.md "$ROOT"/memory-bank/*.md; do
    [ -f "$f" ] || continue
    case "$f" in
      */.cursor/*) n=cursor ;; */.windsurf/*) n=windsurf ;; */.clinerules/*) n=cline ;;
      */.kiro/*) n=kiro ;; *) n=cline-memory ;;
    esac
    n="$n-$(basename "$f" | sed -E 's/\.mdc?$//')"
    printf 'rule|%s|%s\n' "$(relpath "$f")" "$(slugify "$n")"
  done
}

mig_doc() {   # SRC WORKDIR OUTFILE -> add SRC to OUTFILE with a note saying where it came from
  local d="$2/$3"
  [ -f "$d" ] && printf '\n---\n\n' >>"$d"
  printf '> Imported from `%s` by `oomm.sh migrate` on %s. Check it against `docs/work/_templates/%s` before it is approved.\n\n' \
    "$1" "$(today)" "$3" >>"$d"
  cat "$ROOT/$1" >>"$d"
}

cmd_migrate() {
  local write=false tier_opt="" plan line kind fw tier id title parent files src ph out phases rel dest
  local items=0 rules=0 skipped=0 dir f std
  while [ $# -gt 0 ]; do
    case "$1" in
      --write) write=true; shift ;;
      --tier) tier_opt=${2:-}; shift 2 || die "'$1' needs a value" ;;
      *) die "usage: migrate [--write] [--tier <tier>]" ;;
    esac
  done
  [ -z "$tier_opt" ] || in_list "$tier_opt" "$TIERS" || die "tier '$tier_opt' isn't enabled. Enabled tiers: $TIERS"
  plan=$(mig_scan)
  if [ -z "$plan" ]; then
    echo "Nothing to migrate: no Spec Kit, Kiro or BMAD work, and no Cursor, Windsurf, Cline, Kiro, Spec Kit or Aider rules found."
    return 0
  fi
  $write || echo "Found (nothing is changed without --write):"
  while IFS='|' read -r kind fw tier id title parent files; do
    if [ "$kind" = rule ]; then
      src=$fw; dest="docs/engineering/imported/$tier.md"
      if [ -e "$ROOT/$dest" ]; then echo "  = $src: already at $dest"; skipped=$((skipped + 1)); continue; fi
      echo "  rules  $src → $dest"
      if $write; then
        mkdir -p "$ROOT/docs/engineering/imported"
        { printf '> Imported from `%s` by `oomm.sh migrate` on %s. The original is unchanged.\n\n' "$src" "$(today)"; cat "$ROOT/$src"; } >"$ROOT/$dest"
        std="$ROOT/docs/engineering/standards.md"
        if [ -f "$std" ]; then
          grep -q '^## Imported rules' "$std" || printf '\n## Imported rules\nRules this project followed before Oomm (`oomm.sh migrate`). Fold what still applies into the sections above.\n' >>"$std"
          printf -- '- [%s](imported/%s.md) from `%s`\n' "$tier" "$tier" "$src" >>"$std"
        fi
      fi
      rules=$((rules + 1)); continue
    fi
    [ -n "$tier_opt" ] && [ "$tier" != initiative ] && tier=$tier_opt
    if ! in_list "$tier" "$TIERS"; then echo "  ✘ $id ($fw): tier '$tier' isn't enabled; use --tier"; skipped=$((skipped + 1)); continue; fi
    if [ -e "$ROOT/docs/work/$id" ]; then echo "  = $id: docs/work/$id already exists"; skipped=$((skipped + 1)); continue; fi
    phases=$(tier_phases "$tier")
    echo "  $tier  $id \"$title\" from $fw${parent:+ (part of $parent)}"
    for rel in $(tr ',' ' ' <<<"$files"); do
      src=${rel%:*}; ph=${rel##*:}
      in_list "$ph" "$phases" || ph=$(awk '{print $1}' <<<"$phases")
      out=$(output_of "$ph"); [ -n "$out" ] || out=requirement.md
      echo "           $src → docs/work/$id/$out"
    done
    items=$((items + 1))
    $write || continue
    if [ -n "$parent" ] && [ -e "$ROOT/docs/work/$parent" ]; then
      ( cmd_new "$id" "$tier" "$title" --parent "$parent" ) >/dev/null || { echo "  ✘ $id: couldn't create it"; continue; }
    else
      ( cmd_new "$id" "$tier" "$title" ) >/dev/null || { echo "  ✘ $id: couldn't create it"; continue; }
    fi
    dir="$ROOT/docs/work/$id"; f="$dir/work.md"
    for rel in $(tr ',' ' ' <<<"$files"); do
      src=${rel%:*}; ph=${rel##*:}
      in_list "$ph" "$phases" || ph=$(awk '{print $1}' <<<"$phases")
      out=$(output_of "$ph"); [ -n "$out" ] || out=requirement.md
      mig_doc "$src" "$dir" "$out"
    done
    log_row "$f" "$(fm "$f" phase)" "Imported from $fw ($(tr ',' ' ' <<<"${files%,}" | sed -E 's/:[a-z-]+//g')). No approvals carried over."
    handoff_set "$f" "Imported from $fw; phase $(fm "$f" phase), no approvals yet." \
      "Check the imported documents with skill $(skill_of "$(fm "$f" phase)"), then advance; each gate needs an approval (approve --by … --via \"migrated from $fw\" when given elsewhere)."
  done <<<"$plan"
  if ! $write; then
    echo "$items work item(s) and $rules rule file(s) to import, $skipped skipped. Run again with --write to do it; the originals are kept."
    return 0
  fi
  bash "$OOMM_DIR/oomm.sh" items --refresh --quiet >/dev/null 2>&1 || true
  echo "Imported $items work item(s) and $rules rule file(s); $skipped skipped. The originals are unchanged."
  [ "$items" -gt 0 ] && echo "Each item is at its first phase with no approvals: review its documents, then 'advance' and get each gate approved."
  return 0
}

# ---------------------------------------------------------------- finding work across branches
# collect_items [--fetch] [--all] -> $OOMM_TMP/items: "id|priority|source|base" (base.md = work.md, base.log = log.md)
collect_items() {
  local fetch=false all=false a n=0 f cur cutoff date full ref path br prio
  for a in "$@"; do case "$a" in --fetch) fetch=true ;; --all) all=true ;; esac; done
  if $fetch; then git -C "$ROOT" fetch --quiet --all --prune 2>/dev/null || echo "(git fetch failed; showing what is known locally)" >&2; fi
  OOMM_TMP=$(mktemp -d "${TMPDIR:-/tmp}/oomm.XXXXXX")
  trap 'rm -rf "${OOMM_TMP:-}"' EXIT
  : >"$OOMM_TMP/raw"
  cur=$(current_branch)
  for f in "$ROOT"/docs/work/[!_]*/work.md; do
    [ -f "$f" ] || continue
    n=$((n + 1)); cp "$f" "$OOMM_TMP/$n.md"
    if [ -f "$(log_file "$f")" ]; then cp "$(log_file "$f")" "$OOMM_TMP/$n.log"; else : >"$OOMM_TMP/$n.log"; fi
    prio=3; [ "$(fm "$f" branch)" = "$cur" ] && prio=0
    record_item "$OOMM_TMP/$n" "this checkout" "$prio"
  done
  cutoff=""; $all || cutoff=$(days_ago 180)
  while read -r date full; do
    [ -n "${full:-}" ] || continue
    [ -n "$cutoff" ] && [[ "$date" < "$cutoff" ]] && continue
    case "$full" in
      refs/heads/*) ref=${full#refs/heads/} ;;
      refs/remotes/*/HEAD) continue ;;
      refs/remotes/*) ref=${full#refs/remotes/} ;;
      *) continue ;;
    esac
    for path in $(git -C "$ROOT" ls-tree -r --name-only "$full" -- docs/work 2>/dev/null | grep -E '^docs/work/[^/_][^/]*/work\.md$'); do
      n=$((n + 1))
      git -C "$ROOT" show "$full:$path" >"$OOMM_TMP/$n.md" 2>/dev/null || continue
      git -C "$ROOT" show "$full:${path%work.md}log.md" >"$OOMM_TMP/$n.log" 2>/dev/null || : >"$OOMM_TMP/$n.log"
      br=$(fm "$OOMM_TMP/$n.md" branch)
      prio=4
      case "$full" in
        refs/heads/*) [ "$ref" = "$br" ] && prio=1 ;;
        refs/remotes/*) [ "${ref#*/}" = "$br" ] && prio=2 ;;
      esac
      record_item "$OOMM_TMP/$n" "$ref" "$prio"
    done
  done <<<"$(git -C "$ROOT" for-each-ref --format='%(committerdate:short) %(refname)' refs/heads refs/remotes 2>/dev/null)"
  sort -t'|' -k1,1 -k2,2n "$OOMM_TMP/raw" | awk -F'|' '!seen[$1]++' >"$OOMM_TMP/items"
}
record_item() {   # BASE SOURCE PRIORITY
  local id
  id=$(fm "$1.md" id); [ -n "$id" ] || return 0
  printf '%s|%s|%s|%s\n' "$id" "$3" "$2" "$1" >>"$OOMM_TMP/raw"
}
item_updated() { local d; d=$(last_activity "$1.log"); [ -n "$d" ] || d=$(fm "$1.md" created); echo "$d"; }

# due_reason BASE -> why this item needs attention now (empty if it doesn't)
due_reason() {
  local b=$1 phase wait upd age watch
  phase=$(fm "$b.md" phase); [ "$phase" = done ] && return 0
  wait=$(fm "$b.md" waiting_on); upd=$(item_updated "$b")
  case "$upd" in [0-9][0-9][0-9][0-9]-*) ;; *) return 0 ;; esac
  age=$(days_between "$upd" "$(today)") || return 0
  watch=$(cfg '.release.watch_window // "24h"'); watch=${watch:-24h}
  case "$watch" in *h) watch=$(( (${watch%h} + 23) / 24 )) ;; *d) watch=${watch%d} ;; *) watch=1 ;; esac
  case "$phase" in
    monitor) [ "$age" -ge "$watch" ] && { echo "watch window ($watch day(s)) is over: finish monitoring and decide keep or roll back"; return; } ;;
    deploy) [ "$age" -ge 2 ] && { echo "released $age days ago; deployment not confirmed yet"; return; } ;;
    delivery) [ "$age" -ge 14 ] && { echo "initiative progress not updated for $age days"; return; } ;;
    outcome) [ "$age" -ge 14 ] && { echo "success metrics not measured yet ($age days)"; return; } ;;
  esac
  [ -n "$wait" ] && [ "$age" -ge 3 ] && { echo "waiting on '$wait' for $age days"; return; }
  [ "$age" -ge 7 ] && echo "no activity for $age days"
}

cache_file() {
  local d
  d=$(git -C "$ROOT" rev-parse --git-common-dir 2>/dev/null) || return 1
  case "$d" in /*) ;; *) d="$ROOT/$d" ;; esac
  echo "$d/oomm-items.tsv"
}

# items --refresh -> cache of all work items (used by the prompt hook to recognise names)
cmd_items() {
  local c id prio src base
  c=$(cache_file) || die "not a git repository"
  collect_items
  : >"$c.tmp"
  while IFS='|' read -r id prio src base; do
    [ -n "$id" ] || continue
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$id" "$(fm "$base.md" phase)" "$(fm "$base.md" tier)" "$(fm "$base.md" branch)" \
      "$(fm "$base.md" owner | sed 's/ *<.*//')" "$(fm "$base.md" waiting_on)" "$(fm "$base.md" title)" >>"$c.tmp"
  done <"$OOMM_TMP/items"
  mv "$c.tmp" "$c"
  case " $* " in *" --quiet "*) ;; *) echo "Cached $(wc -l <"$c" | tr -d ' ') work item(s) in $c" ;; esac
}

cmd_find() {
  local q="$*" id prio src base title s out="" f
  [ -n "$q" ] || die "usage: find <words or id>"
  collect_items
  while IFS='|' read -r id prio src base; do
    [ -n "$id" ] || continue
    title=$(fm "$base.md" title)
    s=$(match_score "$q" "$id" "$title")
    [ "$s" -gt 0 ] || continue
    out+="$s|$id|$(fm "$base.md" tier)|$(fm "$base.md" phase)|$(fm "$base.md" branch)|$(fm "$base.md" owner | sed 's/ *<.*//')|$(fm "$base.md" waiting_on)|$title"$'\n'
  done <"$OOMM_TMP/items"
  if [ -n "$out" ]; then
    echo "| Match | ID | Tier | Phase | Branch | Owner | Waiting on | Title |"
    echo "|-------|----|------|-------|--------|-------|------------|-------|"
    printf '%s' "$out" | sort -t'|' -k1,1nr | head -10 | awk -F'|' '{ printf "| %s | %s | %s | %s | %s | %s | %s | %s |\n", ($1 == 100 ? "id" : $1 " word(s)"), $2, $3, $4, $5, $6, ($7 == "" ? "-" : $7), $8 }'
  else
    echo "No work item matches '$q'."
  fi
  out=""
  for f in "$ROOT"/docs/product/features/*.md "$ROOT"/docs/architecture/flows/*.md; do
    [ -f "$f" ] || continue
    case "$(basename "$f")" in README.md | _template.md) continue ;; esac
    s=$(match_score "$q" "$(basename "$f" .md)" "$(fm "$f" title)")
    [ "$s" -gt 0 ] && out+="- $(relpath "$f") ($(fm "$f" title))"$'\n'
  done
  [ -n "$out" ] && { echo; echo "Related pages:"; printf '%s' "$out"; }
  return 0
}

# ---------------------------------------------------------------- team board
# status_html FILE SOURCES -> the dashboard page (.oomm/dashboard.html) filled with the collected items
status_html() {
  local out=$1 tpl="$OOMM_DIR/dashboard.html" id prio src base tier phase phases g gates step
  [ -f "$tpl" ] || die ".oomm/dashboard.html is missing (oomm.sh upgrade restores it)"
  : >"$OOMM_TMP/json"
  while IFS='|' read -r id prio src base; do
    [ -n "$id" ] || continue
    tier=$(fm "$base.md" tier); phase=$(fm "$base.md" phase); phases=$(tier_phases "$tier")
    step=$(index_of "$phase" "$phases") || step=0
    gates=""
    for g in $(gates_before "$tier" done); do gates+="${g%_approved}|$(fm "$base.md" "$g")|$(fm "$base.md" "${g}_by")"$'\n'; done
    jq -cn --arg id "$id" --arg title "$(fm "$base.md" title)" --arg tier "$tier" --arg phase "$phase" \
      --arg phases "$phases" --argjson step "$step" --arg gate "$(in_list "$phase" "$GATES" && echo y)" \
      --arg waiting_on "$(fm "$base.md" waiting_on)" --arg owner "$(fm "$base.md" owner)" --arg branch "$(fm "$base.md" branch)" \
      --arg parent "$(fm "$base.md" parent)" --arg ticket "$(fm "$base.md" ticket)" --arg updated "$(item_updated "$base")" \
      --arg due "$(due_reason "$base")" --arg gates "$gates" '
      def noemail: gsub(" *<[^>]*>"; "");   # the page may be published: names only, never email addresses
      ($phases | split(" ") | map(select(. != "" and . != "done"))) as $p
      | {id: $id, title: $title, tier: $tier, phase: $phase, phases: $p, step: ($step + 1 | if . > ($p | length) then ($p | length) else . end),
         steps: ($p | length), gate: ($gate == "y"), waiting_on: ($waiting_on | noemail), owner: ($owner | noemail), branch: $branch,
         parent: $parent, ticket: $ticket, updated: $updated, due: $due,
         approvals: ($gates | split("\n") | map(select(. != "") | split("|")
           | {stage: (.[0] | gsub("_"; "-")), approved: (.[1] == "true"), by: (.[2] // "" | noemail)}))}' >>"$OOMM_TMP/json" ||
      die "couldn't read work item $id"
  done <"$OOMM_TMP/items"
  jq -s --arg project "$(cfg '.project.name // ""')" --arg generated "$(date '+%Y-%m-%d %H:%M %Z')" \
    --arg version "$(oomm_version)" --arg sources "$2" \
    --argjson ki "$(count_open known-issues 'fixed closed wont-fix')" --argjson im "$(count_open improvements 'done rejected')" \
    --argjson adr "$(count_open adr '')" \
    '{project: $project, generated: $generated, version: $version, sources: $sources,
      registers: {known_issues: $ki, improvements: $im, adrs: $adr},
      items: (sort_by(if .phase == "done" then 1 else 0 end, .id))}' "$OOMM_TMP/json" |
    sed 's/</\\u003c/g' >"$OOMM_TMP/data.json" || die "couldn't build the dashboard data"
  mkdir -p "$(dirname "$out")" || die "can't create the folder for $out"
  awk -v f="$OOMM_TMP/data.json" '$0 == "__OOMM_DATA__" { while ((getline l < f) > 0) print l; next } { print }' "$tpl" >"$out" ||
    die "couldn't write $out"
  echo "Wrote $out: $(jq '.items | length' "$OOMM_TMP/data.json") work item(s). Open it in a browser; it needs no network."
}

cmd_status() {
  local fetch="" all=false due=false one="" html="" id prio src base phase tier wait owner upd title br r who my_roles mine="" rows=0 reason dues=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --fetch) fetch=--fetch ;;
      --all) all=true ;;
      --due) due=true ;;
      --html) html=${2:-}; [ -n "$html" ] || die "usage: status --html <file>"; shift ;;
      -*) die "unknown option $1" ;;
      *) one=$1 ;;
    esac
    shift
  done
  if [ -n "$one" ] && [ -f "$ROOT/docs/work/$one/work.md" ] && [ -z "$fetch" ]; then
    show_item "$ROOT/docs/work/$one/work.md" "$(log_file "$ROOT/docs/work/$one/work.md")"; return
  fi
  if $all; then collect_items $fetch --all; else collect_items $fetch; fi
  ( cmd_items_from_collected ) 2>/dev/null || true
  if [ -n "$html" ]; then
    status_html "$html" "Sources: this checkout plus every local and remote branch$($all || echo ' active in the last 180 days'). Teammates' work shows up once they push their branch."
    return
  fi

  if [ -n "$one" ]; then
    base=$(awk -F'|' -v id="$one" '$1 == id { print $4; exit }' "$OOMM_TMP/items")
    [ -n "$base" ] || die "no work item '$one' on any branch (try --fetch or --all, or oomm.sh find <words>)"
    show_item "$base.md" "$base.log"; return
  fi

  if $due; then
    while IFS='|' read -r id prio src base; do
      [ -n "$id" ] || continue
      reason=$(due_reason "$base")
      [ -n "$reason" ] && dues+="- **$id** ($(fm "$base.md" phase), owner $(fm "$base.md" owner | sed 's/ *<.*//'), branch $(fm "$base.md" branch)): $reason"$'\n'
    done <"$OOMM_TMP/items"
    if [ -n "$dues" ]; then echo "## Needs attention"; echo; printf '%s' "$dues"; else echo "Nothing needs attention."; fi
    return 0
  fi

  who=$(me); my_roles=$(member_roles "$who")
  echo "## Work items"
  echo
  echo "| ID | Tier | Phase | Waiting on | Owner | Branch | Updated | Title |"
  echo "|----|------|-------|------------|-------|--------|---------|-------|"
  while IFS='|' read -r id prio src base; do
    [ -n "$id" ] || continue
    phase=$(fm "$base.md" phase)
    if [ "$phase" = done ] && ! $all; then continue; fi
    tier=$(fm "$base.md" tier); wait=$(fm "$base.md" waiting_on); owner=$(fm "$base.md" owner | sed 's/ *<.*//')
    upd=$(item_updated "$base"); title=$(fm "$base.md" title); br=$(fm "$base.md" branch)
    in_list "$phase" "$GATES" && phase="$phase ⛔"
    echo "| $id | $tier | $phase | ${wait:--} | ${owner:--} | $br | ${upd:--} | $title |"
    rows=$((rows + 1))
    if [ -n "$wait" ]; then
      for r in $my_roles; do case "$wait" in *"$r"*) mine+="- $id: $wait"$'\n'; break ;; esac; done
      case "$wait" in *"$(echo "$who" | sed 's/ *<.*//')"*) mine+="- $id: $wait"$'\n' ;; esac
    fi
    reason=$(due_reason "$base"); [ -n "$reason" ] && dues+="- $id: $reason"$'\n'
  done <"$OOMM_TMP/items"
  [ "$rows" -gt 0 ] || echo "| – | | | | | | | No active work items |"
  echo
  if [ -n "$mine" ]; then echo "## Needs you ($who)"; echo; printf '%s' "$mine" | sort -u; echo; fi
  if [ -n "$dues" ]; then echo "## Needs attention"; echo; printf '%s' "$dues"; echo; fi
  echo "## Registers"
  echo
  echo "- Open known issues: $(count_open known-issues 'fixed closed wont-fix')"
  echo "- Open improvements: $(count_open improvements 'done rejected')"
  echo "- ADRs: $(count_open adr '')"
  echo
  echo "(Sources: this checkout plus every local and remote branch$($all || echo ' active in the last 180 days'). Teammates' work shows up once they push their branch.)"
}
cmd_items_from_collected() {   # refresh the cache from an existing collection, without re-reading branches
  local c id prio src base
  c=$(cache_file) || return 0
  : >"$c.tmp"
  while IFS='|' read -r id prio src base; do
    [ -n "$id" ] || continue
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$id" "$(fm "$base.md" phase)" "$(fm "$base.md" tier)" "$(fm "$base.md" branch)" \
      "$(fm "$base.md" owner | sed 's/ *<.*//')" "$(fm "$base.md" waiting_on)" "$(fm "$base.md" title)" >>"$c.tmp"
  done <"$OOMM_TMP/items"
  mv "$c.tmp" "$c"
}

count_open() {   # DIR "CLOSED STATUSES"
  local n=0 f
  for f in "$ROOT/docs/$1"/*.md; do
    [ -f "$f" ] || continue
    case "$(basename "$f")" in README.md | _template.md) continue ;; esac
    in_list "$(fm "$f" status)" "$2" && continue
    n=$((n + 1))
  done
  echo "$n"
}

show_item() {   # WORKFILE LOGFILE
  local f=$1 lf=$2 tier phase g
  tier=$(fm "$f" tier); phase=$(fm "$f" phase)
  echo "## $(fm "$f" id): $(fm "$f" title)"
  echo
  echo "- Tier: $tier · branch: $(fm "$f" branch) · parent: $(fm "$f" parent)"
  echo "- Phase: $phase · remaining: $(remaining "$tier" "$phase")"
  echo "- Owner: $(fm "$f" owner) · waiting on: $(fm "$f" waiting_on) · last activity: $(last_activity "$lf")"
  local tk; tk=$(fm "$f" ticket)
  if [ -n "$tk" ] && [ "$tk" != none ] && tracker_configured; then echo "- Ticket: $(tracker_display "$tk") · $(tracker_link "$tk")"; fi
  for g in $(gates_before "$tier" done); do
    echo "- $g: $(fm "$f" "$g")$( [ -n "$(fm "$f" "${g}_by")" ] && echo " — $(fm "$f" "${g}_by")")"
  done
  [ "$(fm "$f" expedited)" = "true" ] && echo "- EXPEDITED; confirmed by: $(fm "$f" expedite_confirmed_by)"
  echo
  awk '/^## Handoff/ { on = 1 } /^## / && !/^## Handoff/ { on = 0 } on' "$f"
  if [ -s "$lf" ]; then echo "### Recent log"; tail -n 5 "$lf"; fi
}

# ---------------------------------------------------------------- zero-config setup
cmd_detect() {
  local write=false found="" pm pyfiles k v s
  [ "${1:-}" = "--write" ] && write=true
  $CONFIG_OK || die ".oomm/config.json is missing or invalid"
  cd "$ROOT" || die "can't enter $ROOT"
  add() {   # KEY VALUE SOURCE: keep the first finding per key, and never overwrite a configured command
    local cur
    cur=$(cfg --arg k "$1" '.commands[$k] // ""')
    [ -z "$cur" ] || return 0
    grep -q "^$1|" <<<"$found" && return 0
    found+="$1|$2|$3"$'\n'
  }
  if [ -f Makefile ]; then
    for k in install:install run:run build:build test:test lint:lint format:format typecheck:typecheck coverage:coverage; do
      grep -qE "^${k#*:}:" Makefile && add "${k%%:*}" "make ${k#*:}" "Makefile target ${k#*:}"
    done
  fi
  if [ -f package.json ]; then
    pm=npm; [ -f pnpm-lock.yaml ] && pm=pnpm; [ -f yarn.lock ] && pm=yarn; { [ -f bun.lockb ] || [ -f bun.lock ]; } && pm=bun
    add install "$pm install" "package.json"
    for k in run:dev run:start build:build test:test test_integration:test:e2e test_integration:e2e test_integration:test:integration \
             coverage:coverage coverage:test:coverage coverage:test:cov lint:lint format:format:check format:format \
             typecheck:typecheck typecheck:type-check typecheck:tsc; do
      s=${k#*:}
      v=$(jq -r --arg s "$s" '.scripts[$s] // empty' package.json 2>/dev/null)
      [ -n "$v" ] || continue
      case "$s:$v" in test:*"no test specified"*) continue ;; esac
      add "${k%%:*}" "$pm run $s" "package.json script \"$s\""
    done
    [ -f tsconfig.json ] && add typecheck "npx tsc --noEmit" "tsconfig.json"
    case $pm in npm) add dependency_audit "npm audit --audit-level=high" "npm" ;; pnpm) add dependency_audit "pnpm audit --audit-level high" "pnpm" ;; esac
  fi
  pyfiles=$(ls pyproject.toml setup.cfg setup.py requirements*.txt tox.ini 2>/dev/null | tr '\n' ' ')
  if [ -n "$pyfiles" ]; then
    [ -f uv.lock ] && add install "uv sync" "uv.lock"
    [ -f poetry.lock ] && add install "poetry install" "poetry.lock"
    [ -f requirements.txt ] && add install "pip install -r requirements.txt" "requirements.txt"
    { grep -qsi pytest $pyfiles || [ -d tests ]; } && add test "pytest" "pytest / tests/"
    grep -qsi pytest-cov $pyfiles && add coverage "pytest --cov" "pytest-cov"
    if grep -qsi ruff $pyfiles || [ -f ruff.toml ] || [ -f .ruff.toml ]; then add lint "ruff check ." "ruff"; add format "ruff format --check ." "ruff"; fi
    grep -qsi black $pyfiles && add format "black --check ." "black"
    grep -qsi mypy $pyfiles && add typecheck "mypy ." "mypy"
    grep -qsi pip-audit $pyfiles && add dependency_audit "pip-audit" "pip-audit"
  fi
  if [ -f go.mod ]; then
    add build "go build ./..." "go.mod"; add test "go test ./..." "go.mod"; add coverage "go test -cover ./..." "go.mod"
    if [ -f .golangci.yml ] || [ -f .golangci.yaml ]; then add lint "golangci-lint run" ".golangci.yml"; else add lint "go vet ./..." "go.mod"; fi
    add format "test -z \"\$(gofmt -l .)\"" "go.mod"
  fi
  if [ -f Cargo.toml ]; then
    add build "cargo build" "Cargo.toml"; add test "cargo test" "Cargo.toml"
    add lint "cargo clippy -- -D warnings" "Cargo.toml"; add format "cargo fmt --check" "Cargo.toml"
  fi
  s=""; for v in ./*.sln ./*.csproj ./*/*.csproj; do [ -e "$v" ] && { s=1; break; }; done
  if [ -n "$s" ]; then
    add build "dotnet build" ".sln/.csproj"; add test "dotnet test" ".sln/.csproj"
    add format "dotnet format --verify-no-changes" ".sln/.csproj"
    add coverage "dotnet test --collect:\"XPlat Code Coverage\"" ".sln/.csproj"
    add dependency_audit "dotnet list package --vulnerable" ".sln/.csproj"
  fi
  if [ -f pom.xml ]; then add build "mvn -q -DskipTests package" "pom.xml"; add test "mvn -q test" "pom.xml"; fi
  if [ -f gradlew ]; then add build "./gradlew build -x test" "gradlew"; add test "./gradlew test" "gradlew"; fi
  if [ -f pubspec.yaml ]; then   # Flutter or Dart
    if grep -qE '^[[:space:]]+sdk:[[:space:]]*flutter' pubspec.yaml; then s=flutter; else s=dart; fi
    add install "$s pub get" "pubspec.yaml"; add test "$s test" "pubspec.yaml"; add lint "$s analyze" "pubspec.yaml"
    add format "dart format --output=none --set-exit-if-changed ." "pubspec.yaml"
  fi
  if [ -f Package.swift ]; then add build "swift build" "Package.swift"; add test "swift test" "Package.swift"; fi
  s=$(ls -d ./*.xcworkspace ./*.xcodeproj 2>/dev/null | head -1)
  if [ -n "$s" ]; then   # the scheme is a guess from the project's name; iOS apps also need -destination
    v=$(basename "$s"); v=${v%.*}
    case $s in *.xcworkspace) k="-workspace $(basename "$s")" ;; *) k="-project $(basename "$s")" ;; esac
    add build "xcodebuild $k -scheme $v build" "$(basename "$s") (check the scheme; iOS needs -destination)"
    add test "xcodebuild $k -scheme $v test" "$(basename "$s") (check the scheme; iOS needs -destination)"
  fi
  if [ -f CMakeLists.txt ]; then
    add build "cmake -S . -B build && cmake --build build" "CMakeLists.txt"
    add test "ctest --test-dir build --output-on-failure" "CMakeLists.txt"
  fi
  { [ -f .gitleaks.toml ] || [ -f gitleaks.toml ]; } && add secrets_scan "gitleaks detect --no-banner" ".gitleaks.toml"
  { [ -f .semgrep.yml ] || [ -f .semgrep.yaml ]; } && add sast "semgrep --config .semgrep.yml --error" ".semgrep.yml"

  local db name
  db=$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##')
  if [ -z "$db" ]; then
    if git show-ref --verify -q refs/heads/main; then db=main; elif git show-ref --verify -q refs/heads/master; then db=master; fi
  fi
  # A default branch someone configured is kept; it's only filled in on first use or when empty.
  if [ "$(cfg '.initialized // false')" != false ] && [ -n "$(cfg '.source_control.default_branch // empty')" ]; then db=""; fi
  name=$(cfg '.project.name // ""')
  if [ -z "$name" ]; then name=$( [ -f package.json ] && jq -r '.name // empty' package.json 2>/dev/null ); [ -n "$name" ] || name=$(basename "$ROOT"); else name=""; fi

  echo "Detected:"
  [ -n "$found" ] && printf '%s' "$found" | awk -F'|' '{ printf "- commands.%s = %s   (from %s)\n", $1, $2, $3 }'
  [ -z "$found" ] && echo "- no new commands (configured ones are kept)"
  [ -n "$db" ] && echo "- default branch: $db"
  [ -n "$name" ] && echo "- project name: $name"
  $write || { echo "(dry run: add --write to save)"; return 0; }

  local tmp="$CONFIG.tmp.$$"
  cp "$CONFIG" "$tmp"
  while IFS='|' read -r k v s; do
    [ -n "$k" ] || continue
    jq --arg k "$k" --arg v "$v" '.commands[$k] = $v' "$tmp" >"$tmp.2" && mv "$tmp.2" "$tmp"
  done <<<"$found"
  [ -n "$db" ] && { jq --arg v "$db" '.source_control.default_branch = $v' "$tmp" >"$tmp.2" && mv "$tmp.2" "$tmp"; }
  [ -n "$name" ] && { jq --arg v "$name" '.project.name = $v' "$tmp" >"$tmp.2" && mv "$tmp.2" "$tmp"; }
  jq 'if .initialized == true then . else .initialized = "auto" end' "$tmp" >"$tmp.2" && mv "$tmp.2" "$tmp"
  mv "$tmp" "$CONFIG"
  echo "Saved to .oomm/config.json (recommended defaults; oomm-init customises anything)."
}

# ---------------------------------------------------------------- knowledge base
# kb_types -> one line per knowledge-base document type (knowledge.types in config.json):
# "type|folder under docs/|index columns|dated (yes/no)"
kb_types() {
  cfg '(.knowledge.types // {}) | to_entries[] | "\(.key)|\(.value.folder // "")|\((.value.columns // ["owner", "last_reviewed"]) | join(" "))|\(if .value.dated then "yes" else "no" end)"'
}

cmd_index() {
  local d cols rev dir readme table tmp f t c row hdr sep
  while IFS='|' read -r _ d cols rev; do
    [ -n "$d" ] || continue
    dir="$ROOT/docs/$d"; readme="$dir/README.md"
    [ -d "$dir" ] || continue
    table="$dir/.index.$$"
    hdr="| Title |"; sep="|-------|"
    for c in $cols; do hdr="$hdr $c |"; sep="$sep----|"; done
    { echo "$hdr"; echo "$sep"; } >"$table"
    # shellcheck disable=SC2010  # register files are dated slugs (YYYY-MM-DD-slug.md), no spaces
    for f in $(ls "$dir" | grep -E '\.md$' | grep -vE '^(README|_template)\.md$' | { [ "$rev" = yes ] && sort -r || sort; }); do
      t=$(fm "$dir/$f" title); [ -n "$t" ] || t=$(grep -m1 '^# ' "$dir/$f" | sed 's/^# //'); [ -n "$t" ] || t=$f
      row="| [$(clean "$t")]($f) |"
      for c in $cols; do row="$row $(clean "$(fm "$dir/$f" "$c")") |"; done
      echo "$row" >>"$table"
    done
    [ -f "$readme" ] || printf '# %s\n\n' "$d" >"$readme"
    if ! grep -q '<!-- oomm:index -->' "$readme"; then printf '\n<!-- oomm:index -->\n<!-- /oomm:index -->\n' >>"$readme"; fi
    tmp="$readme.oomm.$$"
    awk -v tf="$table" '
      /<!-- oomm:index -->/ { print; print "<!-- Generated by oomm.sh index. Do not edit; on a merge conflict, take either side and run oomm.sh index. -->"; while ((getline l < tf) > 0) print l; skip = 1; next }
      /<!-- \/oomm:index -->/ { skip = 0 }
      !skip { print }' "$readme" >"$tmp" && mv "$tmp" "$readme"
    rm -f "$table"
    echo "indexed docs/$d"
  done <<<"$(kb_types)"
}

kb_pages() { find "$ROOT/docs" -name '*.md' -not -path "$ROOT/docs/work/*" -not -name '_template.md' -not -name 'README.md' 2>/dev/null | sort; }

cmd_drift() {
  local base="" changed f src s c hits found=0 strict="" a
  for a in "$@"; do case "$a" in --strict) strict=--strict ;; *) base=$a ;; esac; done
  [ -n "$base" ] || base=$(default_branch)
  git -C "$ROOT" rev-parse --verify -q "$base" >/dev/null || base="origin/$base"
  git -C "$ROOT" rev-parse --verify -q "$base" >/dev/null || die "base branch not found (pass one: oomm.sh drift <base>)"
  changed=$( { git -C "$ROOT" diff --name-only "$base"...HEAD; git -C "$ROOT" diff --name-only HEAD; git -C "$ROOT" ls-files -o --exclude-standard; } 2>/dev/null | sort -u)
  for f in $(kb_pages); do
    src=$(fm "$f" sources); [ -n "$src" ] || continue
    grep -qx "$(relpath "$f")" <<<"$changed" && continue
    hits=""
    for s in $(echo "$src" | tr ',' ' '); do
      for c in $changed; do case "$c" in "$s"*) hits="$hits $c" ;; esac; done
    done
    if [ -n "$hits" ]; then
      found=1
      echo "- $(relpath "$f") (owner: $(fm "$f" owner)) describes code changed here:$(echo "$hits" | tr ' ' '\n' | sort -u | head -5 | tr '\n' ' ')"
    fi
  done
  if [ "$found" = 0 ]; then echo "No documentation drift against $base."; else echo "Update these pages in the same change (or say why not), then set last_reviewed."; fi
  [ "$strict" = "--strict" ] && [ "$found" = 1 ] && exit 3
  return 0
}

cmd_stale() {
  local days cutoff f src rev last found=0
  days=$(cfg '.knowledge.stale_after_days // 90'); [ -n "$days" ] || days=90
  cutoff=$(days_ago "$days")
  for f in $(kb_pages); do
    rev=$(fm "$f" last_reviewed); src=$(fm "$f" sources)
    [ -n "$rev" ] || continue
    case "$rev" in YYYY*) continue ;; esac
    if [ -n "$src" ]; then
      # shellcheck disable=SC2046  # sources is a comma-separated list of paths without spaces
      last=$(cd "$ROOT" && git log -1 --format=%cs -- $(echo "$src" | tr ',' ' ') 2>/dev/null)
      if [ -n "$last" ] && [[ "$last" > "$rev" ]]; then
        found=1; echo "- $(relpath "$f"): its code changed on $last, after the last review ($rev). Owner: $(fm "$f" owner)."; continue
      fi
    fi
    if [ -n "$cutoff" ] && [[ "$rev" < "$cutoff" ]]; then
      found=1; echo "- $(relpath "$f"): not reviewed for over $days days (last $rev). Owner: $(fm "$f" owner)."
    fi
  done
  [ "$found" = 0 ] && echo "No stale pages."
  return 0
}

cmd_kb() {
  local sub=${1:-} type=${2:-} title=${3:-} types line dir dated name f
  types=$(kb_types | cut -d'|' -f1 | paste -sd, - | sed 's/,/, /g')
  [ "$sub" = new ] && [ -n "$type" ] && [ -n "$title" ] || die "usage: kb new <type> \"<title>\"   (types: $types)"
  line=$(kb_types | awk -F'|' -v t="$type" '$1 == t' | head -1)
  [ -n "$line" ] || die "unknown type '$type' (types: $types; add more in knowledge.types in .oomm/config.json)"
  dir=$(printf '%s' "$line" | cut -d'|' -f2); dated=$(printf '%s' "$line" | cut -d'|' -f4)
  name=$(slugify "$title"); [ -n "$name" ] || die "title has no usable characters"
  [ "$dated" = yes ] && name="$(today)-$name"
  f="$ROOT/docs/$dir/$name.md"
  [ -e "$f" ] && die "docs/$dir/$name.md already exists"
  [ -f "$ROOT/docs/$dir/_template.md" ] || die "docs/$dir/_template.md is missing: create the template for '$type' documents there first"
  cp "$ROOT/docs/$dir/_template.md" "$f"
  fm_set "$f" id "$name"
  fm_set "$f" title "$(clean "$title")"
  fm_set "$f" owner "$(me)"
  grep -q '^created:' "$f" && fm_set "$f" created "$(today)"
  grep -q '^date:' "$f" && fm_set "$f" date "$(today)"
  grep -q '^last_reviewed:' "$f" && fm_set "$f" last_reviewed "$(today)"
  set_heading "$f" "$(clean_cell "$title")"
  cmd_index >/dev/null
  echo "Created docs/$dir/$name.md"
}

# ---------------------------------------------------------------- configuration
cmd_validate() {
  local errs="" warns="" t phases prev i p g m f tier phase roles r rx
  $CONFIG_OK || die ".oomm/config.json is missing or isn't valid JSON"
  [ -n "$TIERS" ] || errs+="- no tiers are enabled (process.tiers is empty)"$'\n'
  for t in $TIERS; do
    phases=$(cfg --arg t "$t" '.process.tiers[$t] | join(" ")')
    [ -n "$phases" ] || { errs+="- tier '$t' has no phases"$'\n'; continue; }
    prev=-1
    for p in $phases; do
      if ! i=$(index_of "$p" "$ALL_PHASES"); then errs+="- tier '$t': unknown phase '$p' (known: $ALL_PHASES)"$'\n'; continue; fi
      [ "$i" -gt "$prev" ] || errs+="- tier '$t': '$p' is out of order or repeated (order: $ALL_PHASES)"$'\n'
      prev=$i
    done
    in_list implement "$phases" && in_list spike "$phases" && errs+="- tier '$t' can't have both implement and spike"$'\n'
    in_list implement "$phases" && in_list delivery "$phases" && errs+="- tier '$t' can't have both implement and delivery"$'\n'
    if in_list implement "$phases" && ! in_list review "$phases"; then warns+="- tier '$t' changes code without a review phase"$'\n'; fi
  done
  for g in $GATES; do
    in_list "$g" "$ALL_PHASES" || errs+="- gate '$g' isn't a known phase"$'\n'
    [ -n "$(output_of "$g")" ] || errs+="- gate '$g' has no document to approve"$'\n'
  done
  for t in $(cfg '(.process.path_rules // {}) | keys_unsorted | join(" ")'); do
    in_list "$t" "$TIERS" || warns+="- path_rules has a rule for '$t', which isn't an enabled tier"$'\n'
    rx=$(path_rule "$t"); printf 'x' | grep -Eq "$rx" 2>/dev/null; [ $? -le 1 ] || errs+="- path_rules.$t isn't a valid regular expression"$'\n'
  done
  for t in $(cfg '(.process.expedite_tiers // []) | join(" ")'); do
    in_list "$t" "$TIERS" || warns+="- expedite_tiers lists '$t', which isn't an enabled tier"$'\n'
  done
  if [ "$(cfg '.process.approvals_via_pr // false')" = true ] && [ ! -f "$ROOT/.github/workflows/oomm.yml" ]; then
    errs+="- process.approvals_via_pr is on, but .github/workflows/oomm.yml (which records /oomm approve comments) is missing"$'\n'
  fi
  case "$(cfg '.models.routing // "auto"')" in auto | advise | off) ;; *) errs+="- models.routing must be auto, advise or off"$'\n' ;; esac
  for k in $(cfg '[(.models.phases // {}), (.models.skills // {}), (.models.agents // {})] | map(to_entries[] | select(.value | IN("deep", "standard", "light") | not) | .key) | join(" ")'); do
    errs+="- models: '$k' has a class other than deep, standard or light"$'\n'
  done
  for t in $(cfg '(.models.tools // {}) | keys | join(" ")'); do
    in_list "$t" "$ALL_TOOLS" || errs+="- models.tools has unknown tool '$t' (known: $ALL_TOOLS)"$'\n'
  done
  for k in $(cfg '(.models.tools // {}) | to_entries[] | .key as $t | (.value | if type == "object" then to_entries[] else {key: "?", value: 0} end) | select((.key | IN("deep", "standard", "light") | not) or (.value | type != "string") or (.value | test("^[][A-Za-z0-9._:/@-]*$") | not)) | "\($t).\(.key)"'); do
    errs+="- models.tools.$k: each tool maps deep, standard and light to a model name (\"\" = the tool's choice)"$'\n'
  done
  for k in $(cfg '(.models.effort // {}) | to_entries[] | select((.key | IN("deep", "standard", "light") | not) or (.value | IN("", "minimal", "low", "medium", "high", "xhigh", "max") | not)) | .key'); do
    errs+="- models.effort.$k: classes are deep, standard and light; efforts are minimal, low, medium, high, xhigh or max"$'\n'
  done
  for t in $(cfg '(.tools.enabled // []) | join(" ")'); do
    in_list "$t" "$ALL_TOOLS" || errs+="- tools.enabled has unknown tool '$t' (known: $ALL_TOOLS)"$'\n'
  done
  roles=$(cfg '(.team.roles // []) | join(" ")')
  m=$(member_count)
  i=0
  while [ "$i" -lt "$m" ]; do
    [ -n "$(cfg --argjson i "$i" '.team.members[$i].name // empty')" ] || errs+="- team member #$((i + 1)) has no name"$'\n'
    [ -n "$(cfg --argjson i "$i" '.team.members[$i].email // empty')" ] || warns+="- team member #$((i + 1)) has no email (approvals match on email first)"$'\n'
    for r in $(cfg --argjson i "$i" '(.team.members[$i].roles // []) | join(" ")'); do
      in_list "$r" "$roles" || errs+="- team member '$(cfg --argjson i "$i" '.team.members[$i].name')' has unknown role '$r' (team.roles: $roles)"$'\n'
    done
    i=$((i + 1))
  done
  if [ "$m" -gt 0 ]; then
    for g in $GATES; do
      r=$(cfg --arg p "$g" '(.team.approvers[$p] // []) | join(" ")')
      [ -n "$r" ] && [ -z "$(members_with_roles "$r")" ] && errs+="- nobody in the roster can approve '$g' (needs one of: $r)"$'\n'
    done
  fi
  while IFS= read -r m; do
    case "$m" in E:*) errs+="- ${m#E:}"$'\n' ;; W:*) warns+="- ${m#W:}"$'\n' ;; esac
  done <<<"$(tracker_validate)"
  if [ "$(cfg '.process.require_distinct_approver // false')" = true ] && [ "$(member_count)" -lt 2 ]; then
    warns+="- process.require_distinct_approver is on, but the roster has fewer than two people: nobody else can approve"$'\n'
  fi
  [ -n "$(kb_types)" ] || warns+="- knowledge.types is empty: 'kb new' has no document types"$'\n'
  for t in $(cfg '(.knowledge.types // {}) | to_entries[] | select((.value | type) != "object" or ((.value.folder // "") | test("^[a-z0-9][a-z0-9_-]*(/[a-z0-9][a-z0-9_-]*)*$") | not) or ((.value.columns // []) | type) != "array") | .key'); do
    errs+="- knowledge.types.$t: needs a folder under docs/ (lower-case words separated by /) and columns as a list"$'\n'
  done
  while IFS='|' read -r t f _ _; do
    [ -n "$f" ] && [ ! -f "$ROOT/docs/$f/_template.md" ] && warns+="- knowledge.types.$t: docs/$f/_template.md is missing, so 'kb new $t' can't create one"$'\n'
  done <<<"$(kb_types)"
  for f in "$ROOT"/docs/work/[!_]*/work.md; do
    [ -f "$f" ] || continue
    tier=$(fm "$f" tier); phase=$(fm "$f" phase)
    [ "$phase" = done ] && continue
    if ! in_list "$tier" "$TIERS"; then warns+="- work item $(fm "$f" id): tier '$tier' is no longer enabled"$'\n'
    elif ! in_list "$phase" "$(tier_phases "$tier")"; then warns+="- work item $(fm "$f" id): phase '$phase' is no longer in the $tier process; move it with oomm.sh reset $(fm "$f" id) <phase>"$'\n'; fi
  done
  [ -n "$warns" ] && printf 'Warnings:\n%s' "$warns"
  if [ -n "$errs" ]; then printf 'Errors:\n%s' "$errs"; exit 1; fi
  echo "Configuration is valid."
  for t in $TIERS; do echo "  $t: $(remaining "$t" "$(tier_phases "$t" | awk '{print $1}')")"; done
}

cmd_whoami() {
  local who roles
  who=$(me); roles=$(member_roles "$who")
  echo "$who"
  if [ "$(member_count)" -gt 0 ]; then echo "roles: ${roles:-not in the team roster}"; else echo "solo mode: no roster"; fi
}

# roles_people "ROLE ..." -> "role (Name, Name), role (nobody yet)"; just the roles in solo mode; "anyone" if none
roles_people() {
  local r n out=""
  [ -n "$1" ] || { echo anyone; return; }
  for r in $1; do
    if [ "$(member_count)" -gt 0 ]; then n=$(members_with_roles "$r"); out="${out:+$out, }$r (${n:-nobody yet})"; else out="${out:+$out, }$r"; fi
  done
  echo "$out"
}

# process: the whole configured lifecycle on one page, generated from config.json
cmd_process() {
  local t p n f e used line
  $CONFIG_OK || die ".oomm/config.json is missing or invalid"
  n=$(cfg '.project.name // empty'); echo "Oomm process for ${n:-this project}"
  echo "Preset: $(cfg '.process.preset // "custom"') · team mode: $(cfg '.team.mode // "solo"') · Oomm v$(oomm_version) · settings: .oomm/config.json (change them with oomm-init)"
  echo
  echo "Kinds of work and their stages (⛔ = waits for an approval)"
  for t in $TIERS; do printf '  %-11s %s\n' "$t" "$(remaining "$t" "$(tier_phases "$t" | awk '{print $1}')")"; done
  e=$(cfg '(.process.expedite_tiers // []) | join(", ")'); [ -n "$e" ] && echo "  Emergencies: $e may be expedited (approvals before implement deferred, confirmed afterwards)."
  [ "$(cfg '.process.approvals_via_pr // false')" = true ] && echo "  Approvals are recorded only from /oomm approve comments on pull requests."
  echo
  echo "Stages: what each writes, who usually does it, and who approves (⛔)"
  used=$(for t in $TIERS; do tier_phases "$t"; done | tr '\n' ' ')
  for p in $ALL_PHASES; do
    in_list "$p" "$used" || continue
    case "$p" in implement) f="code, tests, docs" ;; delivery) f="breakdown.md" ;; *) f=$(output_of "$p") ;; esac
    line=$(printf '  %-12s %-23s done by %s' "$p" "$f" "$(roles_people "$(phase_owner "$p")")")
    in_list "$p" "$GATES" && line="$line · ⛔ approved by $(roles_people "$(cfg --arg p "$p" '(.team.approvers[$p] // []) | join(" ")')")"
    echo "$line"
  done
  echo
  echo "Team"
  n=$(member_count)
  if [ "$n" -eq 0 ]; then echo "  Solo mode: no roster, so anyone may do or approve anything (oomm-init team adds people)."
  else cfg '.team.members[] | "  \(.name) <\(.email // "")>\(if .github then " @\(.github)" else "" end): \((.roles // []) | join(", "))"'; fi
  echo
  echo "Where things are written"
  printf '  %-12s %-40s %s\n' "work item" "docs/work/<id>/" "work.md (state, approvals, handoff), log.md (history), a document per stage"
  while IFS='|' read -r t f c d; do
    [ -n "$t" ] || continue
    printf '  %-12s %-40s %s\n' "$t" "docs/$f/$( [ "$d" = yes ] && echo "YYYY-MM-DD-<slug>.md" || echo "<slug>.md")" "$(cfg --arg t "$t" '.knowledge.types[$t].about // empty')"
  done <<<"$(kb_types)"
  echo "  Map of the knowledge base: docs/README.md · lessons: docs/work/LEARNINGS.md · process changes: docs/process-changes.md"
  echo
  echo "Branches and release"
  cfg '.source_control.branch_names // {} | to_entries | map("\(.key): \(.value)") | "  Branches: " + join(" · ")'
  echo "  Default branch: $(cfg '.source_control.default_branch // "main"') · AI may commit: $(cfg '.source_control.ai_may_commit // false') · AI may open PRs: $(cfg '.source_control.ai_may_open_pr // false')"
  echo "  Environments: $(cfg '(.release.environments // []) | join(" → ")') · deployed by: $(cfg '.release.deployed_by // ""') · watch window: $(cfg '.release.watch_window // "24h"')"
  echo "  Tracker: $(tracker_configured && tracker_name || echo none) · AI tools: $(tools_enabled | sed 's/ /, /g')"
}

# upgrade [<version>|--check]: download a release of Oomm and run its installer with --upgrade (it keeps the
# project's config, docs and instructions). exec, because the upgrade replaces this very file.
cmd_upgrade() {
  local v=latest
  case "${1:-}" in
    --check) update_notice; return 0 ;;
    -*) die "usage: upgrade [<version>|--check]" ;;
    ?*) v=$1 ;;
  esac
  [ -f "$OOMM_DIR/install.sh" ] || die "this project's Oomm predates 'upgrade': run install.sh --upgrade from a clone of Oomm once"
  command -v curl >/dev/null || die "curl is required to download Oomm"
  OOMM_REPO=$(oomm_source); export OOMM_VERSION=$v OOMM_REPO
  exec bash "$OOMM_DIR/install.sh" "$ROOT" --upgrade
}

usage() {
  cat <<'EOF'
oomm.sh <command>      (oomm.sh <command> --help, or oomm.sh help <command>: just that command)

Finding work
  find <words or id>                           match work items on every branch by id or title words
  status [--fetch] [--all] [--due] [<id>]      team board; one item's details; or what needs attention
  status --html <file> [--fetch] [--all]       the board as one web page for people without a terminal
  metrics [--days N|--since <date>] [--json]   delivery metrics: cycle time, waiting for approval, time per
                                               stage, reopened work (from every item's log, on every branch)
  audit [<id>…] [--since <date>] [--until <date>] [--md|--csv|--json]
                                               every approval, expedite, reopen and kind change: who, when,
                                               their words, who recorded it (for compliance)
  notify digest|changed <ref>|item <id>|test [--dry-run]
                                               post what waits on whom to Slack / Teams (OOMM_SLACK_WEBHOOK,
                                               OOMM_TEAMS_WEBHOOK); GitHub runs it daily and on each push
  related <id> [--files <path>…] [--limit N] [--json]
                                               docs pages (ADRs, known issues…) and past work items that
                                               share code with this item: read these first
  items --refresh                              rebuild the cache the prompt hook uses to recognise names
  whoami                                       who git says you are, and your roles

Moving work along
  new <id> <tier> "<title>" [--parent <id>] [--ticket <key>]
                                               create docs/work/<id>/ on the current branch
  migrate [--write] [--tier <t>]               bring in work and rules from Spec Kit, Kiro, BMAD, Cursor,
                                               Windsurf, Cline and Aider (no approvals carried over)
  import <ticket> [--tier <t>] [--id <id>] [--parent <id>]
                                               create a work item from a Jira, GitHub or Azure Boards ticket
  advance <id> ["<note>"] [--to <phase>]       finish the current phase (or catch up to <phase>)
  approve <id> <phase> --quote "<words>" [--by "Name <email>"] [--via "where"]
                                               record an approval (checks the approver's role)
  reset <id> <phase> ["<reason>"]              reopen at <phase>; clears approvals from there on
  retier <id> <tier> --quote "<words>" [--by "Name <email>"] [--via "where"]
                                               change the kind of work: restarts at its first phase with no
                                               approvals; dropping gates needs someone who may approve them
  wait <id> "<who: what>"                      record who the item is waiting on ("" clears)
  take <id>                                    make yourself the owner
  expedite <id> "<reason>" --quote "<words>"   emergency: defer approvals before implement (hotfix)
  confirm-expedite <id> --by "<name>" --quote "<words>" [--via "where"]
                                               after-the-fact approval of an expedite

Tracker (Jira, GitHub Issues, Azure Boards: tracker in config.json; tokens from the environment)
  tracker check                                configuration, credentials and a test connection
  tracker show <ticket>                        a ticket, and the id and tier Oomm would give it
  tracker link <id> <ticket>                   connect an existing work item to a ticket
  tracker sync <id>                            post the item's state to its ticket again (after a failure)

Knowledge base
  kb new <type> "<title>"                      a knowledge-base document from its template (types and folders:
                                               knowledge.types in config.json)
  index | drift [<base>] [--strict] | stale

For any AI tool (and people)
  route "<request>"                            what a request is about and which skill handles it (the
                                               same lines the prompt hook adds; for tools without one)
  check                                        are the process records consistent? (run before finishing)
  pack [<id>] [--phase <phase>]                a self-contained brief for chat assistants with no repo access

Setup
  init [--defaults] [--section <id>]…          set up or change the process in the terminal: asks the
       [--set <question>=<answer>]…            questions oomm-init asks (.oomm/init-questions.json)
  setup [--tools <list>|all]                   per clone: git hooks, AI tool files, then doctor
  doctor                                       check prerequisites, git hooks and tool files
  version                                      the installed version of Oomm
  upgrade [<version>|--check]                  download a newer Oomm and install it (review, then commit);
                                               --check only says whether a newer one exists
  tools [list|enable <t>…|disable <t>…|sync|check]   which AI tools get their files; regenerate; verify
  models [routing auto|advise|off | set <tool> <class> <model> | class [phase:|skill:|agent:]<name> <class>]
                                               which model each kind of work uses, per AI tool
  detect [--write]                             find build/test/lint/security commands; --write saves them
  validate                                     check config.json and work items against it
  process                                      the whole configured process on one page: stages, who does
                                               and approves each, team, where documents go, release
EOF
}

# help_for CMD -> that command's lines from the usage (all of it if none match)
help_for() {
  local out
  out=$(usage | awk -v c="$1" '/^  [^ ]/ { on = ($0 ~ "^  ([^ ]+ [|] )*" c "( |$)") }
    /^[^ ]/ { on = 0 } on')
  if [ -n "$out" ]; then echo "oomm.sh $1"; echo "$out"; else usage; [ -z "$1" ]; fi
}

cmd=${1:-help}; shift || true
case "$cmd" in help | -h | --help | route) ;; *)   # route takes the person's words as they are
  for a in "$@"; do case "$a" in -h | --help) help_for "$cmd"; exit ;; esac; done ;;
esac
case "$cmd" in
  new) cmd_new "$@" ;;
  import) cmd_import "$@" ;;
  migrate) cmd_migrate "$@" ;;
  tracker) cmd_tracker "$@" ;;
  advance) cmd_advance "$@" ;;
  approve) cmd_approve "$@" ;;
  reset) cmd_reset "$@" ;;
  retier) cmd_retier "$@" ;;
  wait) cmd_wait "$@" ;;
  take) cmd_take "$@" ;;
  expedite) cmd_expedite "$@" ;;
  confirm-expedite) cmd_confirm_expedite "$@" ;;
  find) cmd_find "$@" ;;
  status) cmd_status "$@" ;;
  items) cmd_items "$@" ;;
  whoami) cmd_whoami ;;
  detect) cmd_detect "$@" ;;
  kb) cmd_kb "$@" ;;
  index) cmd_index ;;
  drift) cmd_drift "$@" ;;
  stale) cmd_stale ;;
  validate) cmd_validate ;;
  route) cmd_route "$@" ;;
  check) cmd_check ;;
  pack) cmd_pack "$@" ;;
  setup) cmd_setup "$@" ;;
  metrics | audit) # shellcheck source=reports.sh
    . "$(dirname "$0")/reports.sh"; "cmd_$cmd" "$@" ;;
  related) # shellcheck source=related.sh
    . "$(dirname "$0")/related.sh"; cmd_related "$@" ;;
  notify) # shellcheck source=notify.sh
    . "$(dirname "$0")/notify.sh"; cmd_notify "$@" ;;
  init) # shellcheck source=init.sh
    . "$(dirname "$0")/init.sh"; cmd_init "$@" ;;
  doctor) cmd_doctor ;;
  version) echo "Oomm v$(oomm_version)" ;;
  process) cmd_process ;;
  upgrade) cmd_upgrade "$@" ;;
  tools) cmd_tools "$@" ;;
  models) cmd_models "$@" ;;
  help | -h | --help) if [ -n "${1:-}" ]; then help_for "$1"; else usage; fi ;;
  *) usage; exit 1 ;;
esac
