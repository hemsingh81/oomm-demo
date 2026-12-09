#!/usr/bin/env bash
# Oomm shared helpers. Sourced by the hooks and by oomm.sh; not run directly.
# Needs bash 3.2+ (macOS default), git, jq and awk. No associative arrays.

# File names from git as they are, not quoted ("docs/caf\303\251.md"), for every git call below (git 2.31+;
# added to any GIT_CONFIG_* settings already passed in, once).
case " ${GIT_CONFIG_KEY_0:-} ${GIT_CONFIG_KEY_1:-} ${GIT_CONFIG_KEY_2:-} " in *" core.quotePath "*) ;; *)
  _n=${GIT_CONFIG_COUNT:-0}
  export "GIT_CONFIG_KEY_$_n=core.quotePath" "GIT_CONFIG_VALUE_$_n=false" GIT_CONFIG_COUNT=$((_n + 1)) ;;
esac

# Project root. OOMM_ROOT (set by the hook adapter and CI) wins; then the agent's project dir (Claude Code
# sets CLAUDE_PROJECT_DIR; some tools set it to the working directory, so resolve it to the git top level).
ROOT="${OOMM_ROOT:-}"
if [ -z "$ROOT" ]; then
  _start="${CLAUDE_PROJECT_DIR:-$PWD}"
  ROOT=$(git -C "$_start" rev-parse --show-toplevel 2>/dev/null || echo "$_start")
fi
OOMM_DIR="$ROOT/.oomm"
CONFIG="${OOMM_CONFIG:-$OOMM_DIR/config.json}"   # CI points this at the base branch's copy

# Paths (relative to the project root) that can be edited without a work item: the knowledge base, the
# process files and every AI tool's configuration folder (the instructions, skills and hooks of each tool).
EXEMPT_REGEX='^(docs/|\.oomm/|\.agents/|\.claude/|\.codex/|\.gemini/|\.cursor/|\.kiro/|\.devin/|\.windsurf/|\.junie/|\.github/(CODEOWNERS|copilot-instructions\.md|workflows/oomm\.yml|hooks/|instructions/|agents/|skills/|prompts/)|\.gitattributes$|CLAUDE\.md$|AGENTS\.md$|GEMINI\.md$|README\.md$|CHANGELOG\.md$)'

# Every phase Oomm knows, in the only order they may appear in a tier.
# shellcheck disable=SC2034  # used by the scripts that source lib.sh
ALL_PHASES="discovery requirement spec plan breakdown impl-plan implement spike review security qa release delivery deploy monitor outcome retro"

# Phases that happen after the branch is merged, or that aren't tied to one branch.
FOLLOW_UP_PHASES="delivery deploy monitor outcome retro"

# Files a "test" tier item may change, unless config process.path_rules.test says otherwise.
DEFAULT_TEST_PATHS='(^|/)(tests?|__tests__|specs?|e2e|cypress|playwright|testdata|fixtures)/|[._-](test|spec)\.[A-Za-z0-9]+$|_test\.go$|Tests?\.cs$'

# shellcheck disable=SC2034  # used by the scripts that source lib.sh
HANDOFF_TODO='<fill in before stopping>'

# Used only when config.json is missing or unreadable (same as the "standard" preset).
DEFAULT_TIERS="initiative feature bug tech hotfix spike test trivial"
DEFAULT_GATES="discovery spec plan breakdown impl-plan release"
default_tier_phases() {
  case "$1" in
    initiative) echo "discovery requirement plan breakdown delivery outcome retro" ;;
    feature)    echo "requirement spec plan impl-plan implement review security qa release deploy monitor retro" ;;
    bug | tech) echo "requirement plan impl-plan implement review security qa release deploy monitor retro" ;;
    hotfix)     echo "requirement plan implement review security qa release deploy monitor retro" ;;
    spike)      echo "requirement spike" ;;
    test)       echo "requirement implement review qa" ;;
    trivial)    echo "implement review release" ;;
  esac
}

# ---------- small utilities ----------
block() { echo "$1" >&2; exit 2; }                       # exit 2 = hook blocks and shows the message
in_list() { case " $2 " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }
lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
relpath() { echo "${1#"$ROOT"/}"; }
# normpath PATH -> PATH with //, . and .. collapsed, without touching the disk ("docs/../src/a" -> "src/a").
normpath() {
  printf '%s\n' "$1" | awk -F/ '{
    abs = ($0 ~ /^\//); n = 0
    for (i = 1; i <= NF; i++) {
      s = $i
      if (s == "" || s == ".") continue
      if (s == "..") { if (n > 0 && p[n] != "..") n--; else if (!abs) p[++n] = ".."; continue }
      p[++n] = s
    }
    out = ""; for (i = 1; i <= n; i++) out = out (i > 1 ? "/" : "") p[i]
    print (abs ? "/" : "") out }'
}
current_branch() { git -C "$ROOT" branch --show-current 2>/dev/null; }
default_branch() { local b; b=$(cfg '.source_control.default_branch // empty'); echo "${b:-main}"; }
me() {
  local n e
  n=$(git -C "$ROOT" config user.name 2>/dev/null); e=$(git -C "$ROOT" config user.email 2>/dev/null)
  echo "${n:-unknown}${e:+ <$e>}"
}
today() { date +%Y-%m-%d; }
# now_utc -> the time for a log.md row: ISO 8601 in UTC, to the minute (older rows have only a date)
now_utc() { date -u +%Y-%m-%dT%H:%MZ; }
a_an() { case $1 in [aeiouAEIOU]*) echo an ;; *) echo a ;; esac; }   # a_an WORD -> the article for WORD
# epoch_of YYYY-MM-DD (BSD or GNU date); days_between A B
epoch_of() { date -j -f %Y-%m-%d "$1" +%s 2>/dev/null || date -d "$1" +%s 2>/dev/null; }
days_between() {
  local a b
  a=$(epoch_of "$1") || return 1; b=$(epoch_of "$2") || return 1
  [ -n "$a" ] && [ -n "$b" ] || return 1
  echo $(( (b - a) / 86400 ))
}

# ---------- configuration ----------
CONFIG_OK=false
if command -v jq >/dev/null 2>&1 && [ -f "$CONFIG" ] && jq -e 'type == "object"' "$CONFIG" >/dev/null 2>&1; then
  CONFIG_OK=true
fi
cfg() { $CONFIG_OK && jq -r "$@" "$CONFIG" 2>/dev/null; }   # cfg [jq args] FILTER

if $CONFIG_OK; then
  TIERS=$(cfg '(.process.tiers // {}) | keys_unsorted | join(" ")')
  GATES=$(cfg '(.process.gates // []) | join(" ")')
else
  TIERS=$DEFAULT_TIERS
  GATES=$DEFAULT_GATES
fi

# tier_phases TIER -> the tier's phases followed by "done" (empty if the tier isn't enabled)
tier_phases() {
  local p=""
  in_list "$1" "$TIERS" || return 0
  if $CONFIG_OK; then p=$(cfg --arg t "$1" '.process.tiers[$t] | join(" ")'); else p=$(default_tier_phases "$1"); fi
  [ -n "$p" ] && echo "$p done"
}

# path_rule TIER -> regex of the only paths that tier may change (empty = no restriction)
path_rule() {
  local r=""
  if $CONFIG_OK; then r=$(cfg --arg t "$1" '.process.path_rules[$t] // empty'); fi
  if [ -z "$r" ] && [ "$1" = test ]; then r=$DEFAULT_TEST_PATHS; fi
  echo "$r"
}

# output_of PHASE -> the document that phase writes in the work item folder (empty if none)
output_of() {
  case "$1" in
    impl-plan) echo implementation-plan.md ;;
    implement | delivery | done) echo "" ;;
    *) echo "$1.md" ;;
  esac
}

gate_flag() { echo "$(echo "$1" | tr '-' '_')_approved"; }
# gate_of PHASE -> its approval flag if PHASE is a gate (fails otherwise)
gate_of() { in_list "$1" "$GATES" && gate_flag "$1"; }

# skill_of PHASE -> the skill that runs it
skill_of() {
  case "$1" in
    done) echo "" ;;
    delivery) echo oomm-breakdown ;;
    *) echo "oomm-$1" ;;
  esac
}

# ---------- models ----------
# Work is sorted into three classes: deep (specs, architecture, hard debugging, reviews), standard (writing
# code), light (running things, status, records). config.json "models" maps phases, skills and subagents
# to a class, and each class to a model per AI tool ("" = the tool's own choice).
# Read from this checkout's config (in CI, the pull request's), like the tool list: they shape generated files.
mcfg() { local c="$ROOT/.oomm/config.json"; [ -f "$c" ] || c=$CONFIG; jq -r "$@" "$c" 2>/dev/null; }
model_routing() { local r; r=$(mcfg '.models.routing // "auto"'); echo "${r:-auto}"; }
class_of_phase() { local c; c=$(mcfg --arg p "$1" '.models.phases[$p] // "standard"'); echo "${c:-standard}"; }
class_of_skill() {   # SKILL -> its own class, else its phase's
  local c; c=$(mcfg --arg s "$1" '.models.skills[$s] // empty')
  [ -n "$c" ] && { echo "$c"; return; }
  class_of_phase "${1#oomm-}"
}
class_of_agent() { local c; c=$(mcfg --arg a "$1" '.models.agents[$a] // "standard"'); echo "${c:-standard}"; }
model_for() { [ "$(model_routing)" = off ] || mcfg --arg t "$1" --arg c "$2" '.models.tools[$t][$c] // empty'; }   # TOOL CLASS
effort_for() { [ "$(model_routing)" = off ] || mcfg --arg c "$1" '.models.effort[$c] // empty'; }

# ---------- Oomm's own version and updates ----------
oomm_version() { tr -d ' \n' <"$OOMM_DIR/VERSION" 2>/dev/null; }
oomm_source() { local s; s=${OOMM_REPO:-$(cfg '.updates.source // empty')}; echo "${s:-https://github.com/hemsingh81/oomm}"; }
# ver_newer A B: is version A newer than B? (X.Y.Z, with or without a leading v)
ver_newer() {
  local IFS=. va vb i
  read -r -a va <<<"${1#v}"; read -r -a vb <<<"${2#v}"
  for i in 0 1 2; do
    [ "${va[i]:-0}" -gt "${vb[i]:-0}" ] 2>/dev/null && return 0
    [ "${va[i]:-0}" -lt "${vb[i]:-0}" ] 2>/dev/null && return 1
  done
  return 1
}
# latest_release -> the newest release's tag (vX.Y.Z), from where releases/latest redirects; empty offline
latest_release() {
  local u
  command -v curl >/dev/null || return 0
  u=$(curl -fsSIL --max-time 5 -o /dev/null -w '%{url_effective}' "$(oomm_source)/releases/latest" 2>/dev/null)
  printf '%s\n' "${u##*/}" | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' || true
}
# update_notice: one line when a newer release exists (updates.check false turns it off)
update_notice() {
  local cur new
  [ "$(cfg '.updates.check')" = false ] && return 0
  cur=$(oomm_version); new=$(latest_release)
  [ -n "$cur" ] && [ -n "$new" ] && ver_newer "$new" "$cur" &&
    echo "Oomm $new is available (you have v$cur): run 'bash .oomm/oomm.sh upgrade', review the changes and commit them."
  return 0
}

# ---------- team ----------
member_count() { local n; n=$(cfg '(.team.members // []) | length'); echo "${n:-0}"; }
# gh_approver LOGIN -> who an /oomm comment by this GitHub login is recorded as: the roster member with that
# github handle ("Name <email>"), or "LOGIN (GitHub)" in solo mode; empty if a roster exists without them
gh_approver() {
  local w
  w=$(cfg --arg g "$(lower "$1")" '[.team.members[]? | select(((.github // "") | ascii_downcase | ltrimstr("@")) == $g)][0] | if . then "\(.name) <\(.email)>" else empty end')
  [ -n "$w" ] || [ "$(member_count)" -gt 0 ] || w="$1 (GitHub)"
  echo "$w"
}
# custom_skills -> "oomm-review, oomm-security": skills with team additions in .oomm/custom/ (upgrades keep them)
custom_skills() {
  local f out=""
  for f in "$OOMM_DIR"/custom/*.md; do
    [ -f "$f" ] && [ "$(basename "$f")" != README.md ] || continue
    out="${out:+$out, }$(basename "$f" .md)"
  done
  echo "$out"
}
# who_email WHO -> lower-case email of "Name <email>", an email, or a roster member's name (empty if unknown)
who_email() {
  case "$1" in
    *"<"*">"*) lower "$(printf '%s' "$1" | sed -E 's/.*<([^>]*)>.*/\1/')" ;;
    *@*) lower "$1" ;;
    *) cfg --arg n "$(lower "$1")" '[.team.members[]? | select(((.name // "") | ascii_downcase) == $n) | .email][0] // empty' | tr '[:upper:]' '[:lower:]' ;;
  esac
}
# same_person A B: do A and B ("Name <email>", an email, or a roster member's name) name the same person?
same_person() {
  local ea eb na nb
  ea=$(who_email "$1"); eb=$(who_email "$2")
  [ -n "$ea" ] && [ "$ea" = "$eb" ] && return 0
  na=$(lower "$(printf '%s' "$1" | sed 's/ *<.*//; s/^ *//; s/ *$//')"); nb=$(lower "$(printf '%s' "$2" | sed 's/ *<.*//; s/^ *//; s/ *$//')")
  [ -n "$na" ] && [ "$na" = "$nb" ]
}
# relay_problem WHO VIA -> why recording WHO's approval at this keyboard needs --via (empty if it doesn't): an
# approval given elsewhere (Slack, a call) must say where, so the pull request check can show who relayed it.
relay_problem() {
  [ -n "$2" ] || same_person "$1" "$(me)" && return 0
  echo "$1 isn't you ($(me)): say where they approved with --via \"<where: Slack, a call, a meeting>\". Never record an approval for someone who hasn't given it."
}
# distinct_problem WHO PHASE WORKFILE -> why WHO may not approve PHASE (empty if they may): with
# process.require_distinct_approver, nobody who changed the stage's document may approve it. "Changed" =
# authored a commit to it, or has uncommitted changes to it at this keyboard.
distinct_problem() {
  local out rel e
  [ "$(cfg '.process.require_distinct_approver // false')" = true ] || return 0
  out=$(output_of "$2"); [ -n "$out" ] || return 0
  rel=$(relpath "$(dirname "$3")/$out"); e=$(who_email "$1"); [ -n "$e" ] || return 0
  # (each part must succeed: callers may run under pipefail; hence the if, and grep without -q)
  if { git -C "$ROOT" log --format=%ae -- "$rel" 2>/dev/null
       if [ -n "$(git -C "$ROOT" status --porcelain -- "$rel" 2>/dev/null)" ]; then git -C "$ROOT" config user.email; fi
     } | tr '[:upper:]' '[:lower:]' | grep -xF "$e" >/dev/null; then
    echo "$1 changed $out, so someone else must approve '$2' (process.require_distinct_approver)."
  fi
}
phase_owner() { cfg --arg p "$1" '.team.phase_owners[$p] // empty'; }

# member_roles WHO -> roles of the roster member matching WHO ("Name <email>", an email, or a name)
member_roles() {
  local who=$1 email name
  email=$(echo "$who" | sed -n 's/.*<\([^>]*\)>.*/\1/p')
  [ -z "$email" ] && case "$who" in *@*) email=$who ;; esac
  name=$(echo "$who" | sed 's/ *<.*//; s/^ *//; s/ *$//')
  cfg --arg e "$(lower "$email")" --arg n "$(lower "$name")" \
    '[.team.members[]? | select((($e != "") and (((.email // "") | ascii_downcase) == $e)) or (($n != "") and (((.name // "") | ascii_downcase) == $n))) | .roles[]?] | unique | join(" ")'
}

# members_with_roles "ROLE ..." -> names of members holding any of the roles
members_with_roles() {
  cfg --arg r "$1" '[.team.members[]? | select(any(.roles[]?; . as $x | ($r | split(" ") | index($x)))) | .name] | join(", ")'
}

# waiting_for PHASE -> who the work waits for in PHASE (team mode only)
waiting_for() {
  [ "$1" = done ] && return 0
  [ "$(member_count)" -gt 0 ] || return 0
  phase_owner "$1"
}

# approver_problem WHO PHASE -> prints why WHO may not approve PHASE (nothing if allowed)
approver_problem() {
  local who=$1 phase=$2 roles allowed r
  [ "$(member_count)" -gt 0 ] || return 0
  allowed=$(cfg --arg p "$phase" '(.team.approvers[$p] // []) | join(" ")')
  roles=$(member_roles "$who")
  if [ -z "$roles" ]; then
    echo "'$who' isn't in the team roster, so can't approve '$phase'. People who can: $(members_with_roles "$allowed")."
    return 0
  fi
  [ -z "$allowed" ] && return 0
  for r in $roles; do in_list "$r" "$allowed" && return 0; done
  echo "$who (roles: $roles) can't approve '$phase'. Allowed roles: $allowed. People who can: $(members_with_roles "$allowed")."
}

# ---------- work items ----------
# fm FILE KEY -> value of KEY in FILE's YAML front matter (comment, spaces and quotes removed)
fm() {
  awk -v k="$2" '
    NR == 1 { if ($0 == "---") { infm = 1; next } else exit }
    infm && $0 == "---" { exit }
    infm {
      i = index($0, ":"); if (i == 0) next
      if (substr($0, 1, i - 1) != k) next
      v = substr($0, i + 1)
      sub(/[ \t]#.*$/, "", v)
      gsub(/^[ \t]+|[ \t]+$/, "", v)
      gsub(/^"|"$/, "", v)
      print v; exit
    }' "$1"
}

# fm_set FILE KEY VALUE -> set KEY in FILE's front matter (keeps a trailing comment; adds the key if missing)
fm_set() {
  local f=$1 k=$2 v tmp
  v=$(printf '%s' "$3" | tr -d '\\#\n\r')
  tmp="$f.oomm.$$"
  awk -v k="$k" -v v="$v" '
    NR == 1 && $0 == "---" { infm = 1; print; next }
    infm && $0 == "---" { if (!done) print k ": " v; infm = 0; print; next }
    infm && !done {
      i = index($0, ":")
      if (i > 0 && substr($0, 1, i - 1) == k) {
        rest = substr($0, i + 1); c = ""
        j = match(rest, /[ \t]#/); if (j > 0) c = "   " substr(rest, j + 1)
        line = k ": " v; if (c != "") line = line c
        print line; done = 1; next
      }
    }
    { print }' "$f" >"$tmp" && mv "$tmp" "$f"
}

# The log lives next to work.md in log.md, which is merged with git's union driver
# (see .gitattributes), so two branches adding rows never conflict.
log_file() { echo "$(dirname "$1")/log.md"; }
# last_activity LOGFILE -> date of the last log row
last_activity() {
  [ -f "$1" ] || return 0
  awk -F'|' '$2 ~ /[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/ { d = $2 } END { gsub(/[ \t]/, "", d); print substr(d, 1, 10) }' "$1"
}

# work_items [all] -> work.md files on the current branch (skips "done" unless "all")
work_items() {
  local branch f
  branch=$(current_branch)
  [ -n "$branch" ] || return 0
  for f in "$ROOT"/docs/work/[!_]*/work.md; do
    [ -f "$f" ] || continue
    [ "$(fm "$f" branch)" = "$branch" ] || continue
    if [ "${1:-}" != "all" ] && [ "$(fm "$f" phase)" = "done" ]; then continue; fi
    echo "$f"
  done
}

# follow_up_items -> work.md files from OTHER branches whose phase is a follow-up phase
follow_up_items() {
  local branch f
  branch=$(current_branch)
  for f in "$ROOT"/docs/work/[!_]*/work.md; do
    [ -f "$f" ] || continue
    [ "$(fm "$f" branch)" = "$branch" ] && continue
    in_list "$(fm "$f" phase)" "$FOLLOW_UP_PHASES" && echo "$f"
  done
}

# index_of WORD LIST -> 0-based position of WORD in LIST (fails if absent)
index_of() {
  local i=0 p
  for p in $2; do
    if [ "$p" = "$1" ]; then echo "$i"; return 0; fi
    i=$((i + 1))
  done
  return 1
}

# next_phase TIER PHASE -> the phase after PHASE in TIER
next_phase() {
  local prev="" p
  for p in $(tier_phases "$1"); do
    [ "$prev" = "$2" ] && { echo "$p"; return 0; }
    prev=$p
  done
  return 1
}

# gates_before TIER PHASE -> gate flags of the tier's phases before PHASE
gates_before() {
  local p g
  for p in $(tier_phases "$1"); do
    [ "$p" = "$2" ] && break
    g=$(gate_of "$p") && echo "$g"
  done
}

# dropped_gates OLD_TIER NEW_TIER -> gate phases OLD_TIER has that NEW_TIER doesn't (a retier that skips approvals)
dropped_gates() {
  local p new_phases
  new_phases=$(tier_phases "$2")
  for p in $(tier_phases "$1"); do
    gate_of "$p" >/dev/null || continue
    in_list "$p" "$new_phases" || echo "$p"
  done
}

# remaining TIER PHASE -> "a → b → c" from PHASE to the end
remaining() {
  local on=false out="" p
  for p in $(tier_phases "$1"); do
    [ "$p" = "$2" ] && on=true
    $on || continue
    [ "$p" = done ] && break
    in_list "$p" "$GATES" && p="${p}⛔"
    out="${out:+$out → }$p"
  done
  echo "$out"
}

# ---------- matching what people say to work items ----------
# Words that say what to do rather than what to do it to; ignored when matching titles.
STOPWORDS="the and for with from into onto this that these those lets let can could would should please our your their its are was were been have has had will just also about again some any all new add adds added fix fixes fixed test tests testing tested check implement implementing build building make start continue resume pick review approve approved ship release deploy deployed status what how why when where which who feature features story stories ticket item work bug bugs issue thing stuff page screen today now there here then them they him her she his"

# match_score "QUERY" ID TITLE -> 100 if the id is mentioned, else the number of significant words shared
match_score() {
  local q id hay w s=0
  id=$(lower "$2")
  # ids may contain . and _ (T_1, v1.2): compare them with those kept, minus sentence punctuation
  q=" $(lower "$1" | tr -c 'a-z0-9._-' ' ' | sed -E 's/[.]+( |$)/ /g; s/(^| )[.]+/ /g') "
  case "$q" in *" $id "*) echo 100; return ;; esac
  q=" $(lower "$1" | tr -c 'a-z0-9' ' ') "     # ids were compared above; "invoice-export" is two words
  hay=" $(lower "$2 $3" | tr -c 'a-z0-9' ' ') "
  for w in $q; do
    [ ${#w} -ge 3 ] || continue
    in_list "$w" "$STOPWORDS" && continue
    [ ${#w} -ge 5 ] && w=${w%s}
    case "$hay" in *"$w"*) s=$((s + 1)) ;; esac
  done
  echo "$s"
}

# uncommitted_code -> changed, staged or new files outside the always-editable paths, one per line
uncommitted_code() {
  git -C "$ROOT" rev-parse --verify -q HEAD >/dev/null 2>&1 || return 0
  { git -C "$ROOT" -c core.quotePath=false diff --name-only HEAD 2>/dev/null
    git -C "$ROOT" -c core.quotePath=false ls-files -o --exclude-standard 2>/dev/null; } |
    grep -vE "$EXEMPT_REGEX" | sed '/^$/d' | sort -u
}
# uncommitted_message FILES WHAT -> why WHAT waits for these files
uncommitted_message() {
  local n; n=$(wc -l <<<"$1" | tr -d ' ')
  printf 'commit the code first (or remove or git-ignore what is not part of it): %s freezes the code as committed, and the commit hook refuses code after it. Uncommitted: %s%s' \
    "$2" "$(head -n 3 <<<"$1" | tr '\n' ' ' | sed 's/ $//')" "$( [ "$n" -gt 3 ] && echo " +$((n - 3)) more")"
}

# ---------- may the assistant change this file now? ----------
# edit_allowed RELPATH -> returns 0 if allowed; otherwise prints the reasons and returns 1.
# Shared by the Edit/Write hook and the Bash hook so both apply the same rules.
edit_allowed() {
  local rel branch items f name tier phase phases rule missing g reasons="" what ok=false hard=""
  rel=$(normpath "$1")
  case "$rel" in ../* | ..) return 0 ;; esac   # outside the project: not ours to police
  if grep -Eq "$EXEMPT_REGEX" <<<"$rel"; then return 0; fi
  git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1 || return 0   # not a git repo: not enforced
  branch=$(current_branch)
  items=$(work_items)
  if [ -z "$items" ]; then
    items=$(work_items all)
    if [ -n "$items" ]; then   # every item on the branch is done: say so, not "no work item"
      while IFS= read -r f; do
        name=$(fm "$f" id); phases=$(tier_phases "$(fm "$f" tier)")
        if gate_of release >/dev/null && in_list release "$phases" && [ "$(fm "$f" release_approved)" = "true" ]; then
          reasons+="- $name is done and its release was approved, so the code is frozen. To change it: .oomm/oomm.sh reset $name implement \"<reason>\", tell the user why, and go back through review."$'\n'
        else
          reasons+="- $name is done. To change its code, reopen it (.oomm/oomm.sh reset $name <phase> \"<reason>\") or start a new work item (oomm-intake)."$'\n'
        fi
      done <<<"$items"
      printf '%s' "$reasons"
      return 1
    fi
    echo "No active work item for branch '${branch:-<detached HEAD>}'. Find or start one first (oomm-intake; it runs .oomm/oomm.sh find, then new or adopt). The knowledge base under docs/ can be edited without one."
    return 1
  fi
  # Any item on the branch may allow the change, but one still waiting on approvals (or frozen) blocks it:
  # a second, lighter item on the same branch must not open code the first one is still gating.
  while IFS= read -r f; do
    name=$(relpath "$(dirname "$f")")
    tier=$(fm "$f" tier); phase=$(fm "$f" phase); phases=$(tier_phases "$tier")
    if [ -z "$phases" ]; then reasons+="- $name: tier '$tier' isn't enabled (enabled: $TIERS)."$'\n'; continue; fi
    rule=$(path_rule "$tier")
    if [ -n "$rule" ] && ! grep -Eq "$rule" <<<"$rel"; then
      what="files matching $rule"
      [ "$rule" = "$DEFAULT_TEST_PATHS" ] && what="test files (tests/, test/, __tests__/, spec/, e2e/, cypress/, playwright/, fixtures, *.test.*, *.spec.*, *_test.go, *Tests.cs)"
      reasons+="- $name is $(a_an "$tier") $tier item: it may only change $what. For product code, start a feature, bug or tech item."$'\n'; continue
    fi
    if ! in_list implement "$phases"; then
      in_list spike "$phases" && { ok=true; continue; }
      reasons+="- $name is $(a_an "$tier") $tier: it doesn't change code; that happens in its child work items, on their own branches."$'\n'; continue
    fi
    if [ "${OOMM_IGNORE_FREEZE:-}" != 1 ] && in_list release "$phases" && [ "$(fm "$f" release_approved)" = "true" ]; then
      hard+="- $name: the release was approved, so the code is frozen. To change it: .oomm/oomm.sh reset $(fm "$f" id) implement \"<reason>\", tell the user why, and go back through review."$'\n'; continue
    fi
    missing=""
    for g in $(gates_before "$tier" implement); do [ "$(fm "$f" "$g")" = "true" ] || missing+=" $g"; done
    [ -z "$missing" ] && { ok=true; continue; }
    hard+="- $name (tier $tier, phase $phase) still needs approval for:$missing. Finish that document, present it, and record the approval with oomm.sh approve (or oomm.sh expedite for an emergency hotfix)."$'\n'
  done <<<"$items"
  if [ -z "$hard" ] && $ok; then return 0; fi
  reasons=$hard$reasons
  printf '%s' "$reasons"
  return 1
}
