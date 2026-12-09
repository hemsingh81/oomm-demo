#!/usr/bin/env bash
# shellcheck disable=SC2154  # ROOT, CONFIG_OK, TIERS, ... come from lib.sh, which oomm.sh sources first
# Oomm tracker integration: Jira, GitHub Issues and Azure Boards. Sourced by oomm.sh; not run directly.
#
# Reads a ticket into a work item (title, kind of work, description) and, as the work item moves, writes
# back a short comment and, for phases mapped in config.json tracker.statuses, a status. Every call is
# best effort: a tracker that is down, slow or misconfigured prints a warning and never blocks the process.
#
# Credentials come only from the environment, never from config.json or the work item:
#   Jira          JIRA_API_TOKEN, plus JIRA_EMAIL on Jira Cloud (without JIRA_EMAIL the token is sent as a
#                 Bearer personal access token, for Jira Data Center and Server)
#   GitHub        GH_TOKEN or GITHUB_TOKEN, otherwise the gh CLI's login (gh auth token)
#   Azure Boards  AZURE_DEVOPS_PAT (or AZURE_DEVOPS_EXT_PAT); in Azure Pipelines, SYSTEM_ACCESSTOKEN
# Tokens are passed to curl on its standard input, so they never appear in the process list.
#
# OOMM_TRACKER=off turns every tracker call off (offline work, tests). OOMM_CURL replaces curl (tests).

TRACKER_TYPES="jira github azure"
TRACKER_DOWN=false   # after one failed call, the rest of this command skips the tracker (no repeated timeouts)
TR_STATUS="" TR_BODY="" TR_ERR="" TR_JSON=""
TR_PREFETCHED=""     # a ticket already fetched by this command (import), so new doesn't fetch it again

tr_warn() { echo "tracker: $*" >&2; }

# tracker_type -> jira | github | azure | none (accepts the names oomm-init and people write)
tracker_type() {
  local t
  t=$(lower "$(cfg '.tracker.type // "none"')")
  case "$t" in
    jira | "jira cloud" | "jira data center" | "jira server") echo jira ;;
    github | "github issues" | github-issues | gh) echo github ;;
    azure | "azure boards" | azure-boards | ado | azure-devops | "azure devops") echo azure ;;
    "" | none | null) echo none ;;
    *) echo "$t" ;;
  esac
}
tracker_configured() { in_list "$(tracker_type)" "$TRACKER_TYPES"; }
tracker_on() { [ "${OOMM_TRACKER:-}" != off ] && ! $TRACKER_DOWN && tracker_configured; }
tracker_name() { case "$(tracker_type)" in jira) echo Jira ;; github) echo "GitHub Issues" ;; azure) echo "Azure Boards" ;; *) echo none ;; esac; }

tr_url() { cfg '.tracker.url // empty' | sed 's:/*$::'; }
tr_project() { cfg '.tracker.project_key // empty'; }
urlenc() { jq -rn --arg s "$1" '$s | @uri'; }

# GitHub: owner/repo from project_key, else from the origin remote
tr_gh_repo() {
  local r
  r=$(tr_project)
  if [ -z "$r" ]; then
    r=$(git -C "$ROOT" remote get-url origin 2>/dev/null | sed -nE 's#^.*github[^/:]*[:/]([^/]+/[^/]+)$#\1#p' | sed 's/\.git$//')
  fi
  echo "$r"
}
tr_gh_api() { local u; u=$(tr_url); echo "${u:-https://api.github.com}"; }

# ---------- keys and ids
# tracker_key KEY -> the ticket's key as the tracker's API wants it (fails if KEY isn't one)
#   Jira ABC-123 · GitHub 123, #123, GH-123 · Azure 123, AB#123, AB-123
tracker_key() {
  local k=$1
  case "$(tracker_type)" in
    jira)
      k=$(printf '%s' "$k" | tr '[:lower:]' '[:upper:]')
      printf '%s' "$k" | grep -Eq '^[A-Z][A-Z0-9_]*-[0-9]+$' || return 1
      echo "$k" ;;
    github | azure)
      k=$(printf '%s' "$k" | sed -E 's/^([Gg][Hh]|[Aa][Bb])[-#]//; s/^#//')
      printf '%s' "$k" | grep -Eq '^[0-9]+$' || return 1
      echo "$k" ;;
    *) return 1 ;;
  esac
}
# tracker_default_id KEY -> the work item id for a ticket (ABC-123, GH-123, AB-123)
tracker_default_id() {
  case "$(tracker_type)" in
    jira) echo "$1" ;;
    github) echo "GH-$1" ;;
    azure) echo "AB-$1" ;;
  esac
}
# tracker_ticket_of_id ID -> the ticket a work item id names, if it names one (used to link automatically)
tracker_ticket_of_id() {
  local id=$1 p
  case "$(tracker_type)" in
    jira)
      p=$(printf '%s' "$(tr_project)" | tr '[:lower:]' '[:upper:]')
      if [ -n "$p" ]; then printf '%s' "$id" | grep -Eq "^$p-[0-9]+$" || return 1
      else printf '%s' "$id" | grep -Eq '^[A-Z][A-Z0-9_]*-[0-9]+$' || return 1; fi
      echo "$id" ;;
    github) printf '%s' "$id" | grep -Eq '^GH-[0-9]+$' || return 1; echo "${id#GH-}" ;;
    azure) printf '%s' "$id" | grep -Eq '^AB-[0-9]+$' || return 1; echo "${id#AB-}" ;;
    *) return 1 ;;
  esac
}
# tracker_link KEY -> the ticket's web page
tracker_link() {
  local u
  case "$(tracker_type)" in
    jira) echo "$(tr_url)/browse/$1" ;;
    github)
      u=$(tr_gh_api)
      case "$u" in https://api.github.com) u=https://github.com ;; */api/v3) u=${u%/api/v3} ;; esac
      echo "$u/$(tr_gh_repo)/issues/$1" ;;
    azure) echo "$(tr_url)/$(urlenc "$(tr_project)")/_workitems/edit/$1" ;;
  esac
}
tracker_display() { case "$(tracker_type)" in github) echo "#$1" ;; azure) echo "AB#$1" ;; *) echo "$1" ;; esac; }

# ---------- credentials and HTTP
# tr_auth -> the Authorization header value; fails with what to set
tr_auth() {
  local tok
  case "$(tracker_type)" in
    jira)
      [ -n "${JIRA_API_TOKEN:-}" ] || { TR_ERR="set JIRA_API_TOKEN (and JIRA_EMAIL on Jira Cloud) in your environment"; return 1; }
      if [ -n "${JIRA_EMAIL:-}" ]; then echo "Basic $(printf '%s:%s' "$JIRA_EMAIL" "$JIRA_API_TOKEN" | base64 | tr -d '\n')"
      else echo "Bearer $JIRA_API_TOKEN"; fi ;;
    github)
      tok=${GH_TOKEN:-${GITHUB_TOKEN:-}}
      [ -n "$tok" ] || tok=$(command -v gh >/dev/null 2>&1 && gh auth token 2>/dev/null)
      [ -n "$tok" ] || { TR_ERR="set GH_TOKEN (or log in with 'gh auth login')"; return 1; }
      echo "Bearer $tok" ;;
    azure)
      tok=${AZURE_DEVOPS_PAT:-${AZURE_DEVOPS_EXT_PAT:-}}
      if [ -n "$tok" ]; then echo "Basic $(printf ':%s' "$tok" | base64 | tr -d '\n')"
      elif [ -n "${SYSTEM_ACCESSTOKEN:-}" ]; then echo "Bearer $SYSTEM_ACCESSTOKEN"
      else TR_ERR="set AZURE_DEVOPS_PAT in your environment"; return 1; fi ;;
    *) TR_ERR="no tracker is configured"; return 1 ;;
  esac
}
tracker_has_credentials() { tr_auth >/dev/null 2>&1; }

# tr_http METHOD URL [BODY] [CONTENT-TYPE] -> TR_STATUS, TR_BODY; fails on a network error or HTTP >= 400
tr_http() {
  local method=$1 url=$2 body=${3:-} ctype=${4:-application/json} auth tmp code
  TR_STATUS="" TR_BODY="" TR_ERR=""
  tr_auth >/dev/null || return 1
  auth=$(tr_auth)
  tmp=$(mktemp "${TMPDIR:-/tmp}/oomm-tracker.XXXXXX") || { TR_ERR="couldn't create a temporary file"; return 1; }
  auth=$(printf '%s' "$auth" | sed 's/[\\"]/\\&/g')
  if [ -n "$body" ]; then
    printf '%s' "$body" >"$tmp.in"
    code=$(printf 'header = "Authorization: %s"\n' "$auth" | "${OOMM_CURL:-curl}" -sS -K - \
      --connect-timeout 5 --max-time "${OOMM_TRACKER_TIMEOUT:-15}" -X "$method" \
      -H "Accept: application/json" -H "User-Agent: oomm" -H "Content-Type: $ctype" --data-binary "@$tmp.in" \
      -o "$tmp" -w '%{http_code}' "$url" 2>"$tmp.err")
  else
    code=$(printf 'header = "Authorization: %s"\n' "$auth" | "${OOMM_CURL:-curl}" -sS -K - \
      --connect-timeout 5 --max-time "${OOMM_TRACKER_TIMEOUT:-15}" -X "$method" \
      -H "Accept: application/json" -H "User-Agent: oomm" \
      -o "$tmp" -w '%{http_code}' "$url" 2>"$tmp.err")
  fi
  TR_STATUS=$code
  TR_BODY=$(cat "$tmp" 2>/dev/null)
  case "$code" in
    2??) rm -f "$tmp" "$tmp.in" "$tmp.err"; return 0 ;;
    000 | "") TR_ERR="couldn't reach $(printf '%s' "$url" | sed -E 's#^(https?://[^/]+).*#\1#'): $(head -n 1 "$tmp.err" | head -c 200)"; TRACKER_DOWN=true ;;
    401 | 403) TR_ERR="HTTP $code: the token was refused or lacks permission" ;;
    404) TR_ERR="HTTP 404: not found" ;;
    5??) TR_ERR="HTTP $code: the tracker had an error"; TRACKER_DOWN=true ;;
    *) TR_ERR="HTTP $code: $(printf '%s' "$TR_BODY" | jq -r '(.errorMessages // [] | join("; ")) + (.message // "")' 2>/dev/null | head -c 200)" ;;
  esac
  rm -f "$tmp" "$tmp.in" "$tmp.err"
  return 1
}

# ---------- reading a ticket
# tracker_fetch KEY -> TR_JSON = {key, title, type, status, url, labels, description}. Sets globals rather than
# printing, so call it directly, not in $(...): the error (TR_ERR) and TRACKER_DOWN must survive.
tracker_fetch() {
  local key=$1 u p
  TR_JSON=""
  case "$(tracker_type)" in
    jira)
      tr_http GET "$(tr_url)/rest/api/2/issue/$key?fields=summary,description,issuetype,status,labels" || return 1
      TR_JSON=$(printf '%s' "$TR_BODY" | jq --arg k "$key" --arg u "$(tracker_link "$key")" \
        '{key: $k, title: (.fields.summary // ""), type: (.fields.issuetype.name // ""), status: (.fields.status.name // ""),
          url: $u, labels: (.fields.labels // []), description: (.fields.description // "")}') ;;
    github)
      tr_http GET "$(tr_gh_api)/repos/$(tr_gh_repo)/issues/$key" || return 1
      TR_JSON=$(printf '%s' "$TR_BODY" | jq --arg k "$key" \
        '{key: $k, title: (.title // ""), labels: [.labels[]? | .name? // .],
          type: (.type.name? // ""), status: (.state // ""), url: (.html_url // ""), description: (.body // "")}') ;;
    azure)
      p=$(urlenc "$(tr_project)"); u=$(tr_url)
      tr_http GET "$u/$p/_apis/wit/workitems/$key?api-version=7.1" || return 1
      TR_JSON=$(printf '%s' "$TR_BODY" | jq --arg k "$key" --arg u "$(tracker_link "$key")" '
        def text: gsub("<br[^>]*>|</p>|</div>|</li>|</h[1-6]>"; "\n") | gsub("<li[^>]*>"; "- ") | gsub("<[^>]*>"; "")
          | gsub("&nbsp;"; " ") | gsub("&lt;"; "<") | gsub("&gt;"; ">") | gsub("&quot;"; "\"") | gsub("&#39;"; "'"'"'") | gsub("&amp;"; "&");
        {key: $k, title: (.fields["System.Title"] // ""), type: (.fields["System.WorkItemType"] // ""),
         status: (.fields["System.State"] // ""), url: $u,
         labels: ((.fields["System.Tags"] // "") | split("; ") | map(select(. != ""))),
         description: ((.fields["System.Description"] // .fields["Microsoft.VSTS.TCM.ReproSteps"] // "") | text)}') ;;
    *) TR_ERR="no tracker is configured"; return 1 ;;
  esac
}

# tracker_tier TICKET-JSON -> the tier its type (or, on GitHub, its labels) suggests, among the enabled tiers
tracker_tier() {
  local t w cand=""
  # config tracker.types first ({"Story": "feature", ...}, matched without regard to case)
  cand=$(printf '%s' "$1" | jq -r --argjson m "$(cfg '.tracker.types // {}')" '
    ($m | with_entries(.key |= ascii_downcase)) as $m
    | ([.type] + .labels) | map(ascii_downcase) | map($m[.] // empty) | first // empty' 2>/dev/null)
  if [ -z "$cand" ]; then
    for w in $(printf '%s' "$1" | jq -r '([.type] + .labels) | map(ascii_downcase | gsub("[^a-z]"; "")) | join(" ")'); do
      case "$w" in
        bug | defect | regression) t=bug ;;
        epic | initiative | theme) t=initiative ;;
        incident | hotfix | outage) t=hotfix ;;
        spike | research | investigation) t=spike ;;
        testcase | test | tests) t="test" ;;
        techdebt | technicaldebt | chore | refactor | refactoring | maintenance | dependencies) t=tech ;;
        story | userstory | feature | enhancement | task | productbacklogitem | requirement | improvement) t=feature ;;
        *) t="" ;;
      esac
      [ -n "$t" ] && { cand=$t; break; }
    done
  fi
  [ -n "$cand" ] && in_list "$cand" "$TIERS" && { echo "$cand"; return; }
  in_list feature "$TIERS" && { echo feature; return; }
  echo "$TIERS" | awk '{print $1}'
}

# tracker_write_snapshot WORKFILE TICKET-JSON -> docs/work/<id>/ticket.md, the ticket as imported
tracker_write_snapshot() {
  local d j=$2
  d=$(dirname "$1")
  {
    echo "---"
    echo "ticket: $(printf '%s' "$j" | jq -r .key)"
    echo "tracker: $(tracker_type)"
    echo "url: $(printf '%s' "$j" | jq -r .url)"
    echo "type: $(clean "$(printf '%s' "$j" | jq -r .type)")"
    echo "status: $(clean "$(printf '%s' "$j" | jq -r .status)")"
    echo "imported: $(today)"
    echo "---"
    echo
    echo "# $(tracker_display "$(printf '%s' "$j" | jq -r .key)"): $(printf '%s' "$j" | jq -r .title)"
    echo
    echo "Imported from $(tracker_name) on $(today): the ticket as it was then, as source material for"
    echo "\`requirement.md\`. The tracker stays the place for discussion with people outside the team; anything decided"
    echo "there that matters goes into *Context and decisions* in \`work.md\`."
    echo
    printf '%s' "$j" | jq -r 'if (.labels | length) > 0 then "Labels: " + (.labels | join(", ")) + "\n" else empty end'
    echo "## Description"
    echo
    printf '%s' "$j" | jq -r 'if .description == "" then "(no description)" else .description end'
  } >"$d/ticket.md"
}

# ---------- writing back
# tracker_comment KEY TEXT
tracker_comment() {
  local key=$1 text=$2 p u
  case "$(tracker_type)" in
    jira) tr_http POST "$(tr_url)/rest/api/2/issue/$key/comment" "$(jq -n --arg b "$text" '{body: $b}')" ;;
    github) tr_http POST "$(tr_gh_api)/repos/$(tr_gh_repo)/issues/$key/comments" "$(jq -n --arg b "$text" '{body: $b}')" ;;
    azure)
      p=$(urlenc "$(tr_project)"); u=$(tr_url)
      tr_http POST "$u/$p/_apis/wit/workItems/$key/comments?api-version=7.1-preview.4" \
        "$(jq -n --arg b "$text" '{text: ($b | gsub("&"; "&amp;") | gsub("<"; "&lt;") | gsub(">"; "&gt;") | gsub("\n"; "<br>"))}')" ;;
    *) return 1 ;;
  esac
}

# tracker_transition KEY STATUS -> move the ticket to STATUS (nothing if it is already there)
#   GitHub has no workflow states: STATUS is "open", "closed" or "label:<name>" (adds that label and removes
#   the labels other phases map to).
tracker_transition() {
  local key=$1 want=$2 cur id p u l
  case "$(tracker_type)" in
    jira)
      tr_http GET "$(tr_url)/rest/api/2/issue/$key?fields=status" || return 1
      cur=$(printf '%s' "$TR_BODY" | jq -r '.fields.status.name // ""')
      [ "$(lower "$cur")" = "$(lower "$want")" ] && return 0
      tr_http GET "$(tr_url)/rest/api/2/issue/$key/transitions" || return 1
      id=$(printf '%s' "$TR_BODY" | jq -r --arg w "$(lower "$want")" \
        '[.transitions[]? | select(((.to.name // "") | ascii_downcase) == $w or ((.name // "") | ascii_downcase) == $w) | .id][0] // empty')
      [ -n "$id" ] || { TR_ERR="no transition from '$cur' to '$want' in the Jira workflow"; return 1; }
      tr_http POST "$(tr_url)/rest/api/2/issue/$key/transitions" "$(jq -n --arg i "$id" '{transition: {id: $i}}')" ;;
    github)
      u="$(tr_gh_api)/repos/$(tr_gh_repo)/issues/$key"
      case "$want" in
        open | closed) tr_http PATCH "$u" "$(jq -n --arg s "$want" '{state: $s}')" ;;
        label:*)
          for l in $(cfg '[.tracker.statuses // {} | .[] | select(startswith("label:")) | ltrimstr("label:") | @uri] | unique | join(" ")'); do
            [ "$l" = "$(urlenc "${want#label:}")" ] && continue
            tr_http DELETE "$u/labels/$l" || [ "$TR_STATUS" = 404 ] || return 1
          done
          tr_http POST "$u/labels" "$(jq -n --arg l "${want#label:}" '{labels: [$l]}')" ;;
        *) TR_ERR="GitHub statuses are open, closed or label:<name>, not '$want'"; return 1 ;;
      esac ;;
    azure)
      p=$(urlenc "$(tr_project)"); u=$(tr_url)
      tr_http PATCH "$u/$p/_apis/wit/workitems/$key?api-version=7.1" \
        "$(jq -n --arg s "$want" '[{op: "add", path: "/fields/System.State", value: $s}]')" application/json-patch+json ;;
    *) return 1 ;;
  esac
}

# tracker_message WORKFILE TEXT -> the comment posted to the ticket
tracker_message() {
  local f=$1 id phase wait br
  id=$(fm "$f" id); phase=$(fm "$f" phase); wait=$(fm "$f" waiting_on); br=$(fm "$f" branch)
  printf 'Oomm: %s\n' "$2"
  printf '%s (%s) is now at: %s' "$id" "$(fm "$f" tier)" "$phase"
  [ "$phase" != done ] && printf ' (remaining: %s)' "$(remaining "$(fm "$f" tier)" "$phase" | sed 's/⛔/ [approval]/g')"
  [ -n "$wait" ] && printf '\nWaiting on: %s' "$wait"
  printf '\nBranch %s, records in docs/work/%s/\n' "$br" "$id"
}

# tracker_notify WORKFILE TEXT -> comment on the item's ticket and move its status if this phase is mapped.
# Never fails: problems are warnings with the command to retry.
tracker_notify() {
  local f=$1 text=$2 key phase st ok=true
  tracker_on || return 0
  key=$(fm "$f" ticket)
  [ -n "$key" ] && [ "$key" != none ] || return 0
  if ! tr_auth >/dev/null; then tr_warn "$(tracker_display "$key") not updated: $TR_ERR."; return 0; fi
  if [ "$(cfg '.tracker.comments')" != false ]; then
    tracker_comment "$key" "$(tracker_message "$f" "$text")" || { tr_warn "couldn't comment on $(tracker_display "$key"): $TR_ERR."; ok=false; }
  fi
  phase=$(fm "$f" phase)
  st=$(cfg --arg p "$phase" '.tracker.statuses[$p] // empty')
  if [ -n "$st" ] && ! $TRACKER_DOWN; then
    tracker_transition "$key" "$st" || { tr_warn "couldn't move $(tracker_display "$key") to '$st': $TR_ERR."; ok=false; }
  fi
  $ok || tr_warn "the work item itself was updated. To update the ticket later: oomm.sh tracker sync $(fm "$f" id)"
  return 0
}

# tracker_attach WORKFILE KEY -> after new/link: snapshot the ticket (ticket.md) and say where it is
tracker_attach() {
  local f=$1 key=$2 j
  tracker_on || return 0
  if [ -n "$TR_PREFETCHED" ]; then j=$TR_PREFETCHED
  elif tracker_fetch "$key"; then j=$TR_JSON
  else
    tr_warn "linked to $(tracker_display "$key"), but couldn't read it: $TR_ERR. Retry with: oomm.sh tracker link $(fm "$f" id) $key"
    return 0
  fi
  tracker_write_snapshot "$f" "$j"
  echo "Linked to $(tracker_name) $(tracker_display "$key"): $(printf '%s' "$j" | jq -r .url) (ticket saved in docs/work/$(fm "$f" id)/ticket.md)"
}

# ---------- commands
cmd_import() {
  local key="" tier="" id="" parent="" j title
  while [ $# -gt 0 ]; do
    case "$1" in
      --tier) tier=${2:-}; shift 2 || die "'$1' needs a value" ;;
      --id) id=${2:-}; shift 2 || die "'$1' needs a value" ;;
      --parent) parent=${2:-}; shift 2 || die "'$1' needs a value" ;;
      -*) die "unknown option $1" ;;
      *) key=$1; shift ;;
    esac
  done
  [ -n "$key" ] || die "usage: import <ticket> [--tier <tier>] [--id <id>] [--parent <id>]"
  tracker_configured || die "no tracker is configured (tracker.type in .oomm/config.json; oomm-init sets it)"
  [ "${OOMM_TRACKER:-}" != off ] || die "the tracker is turned off (OOMM_TRACKER=off)"
  key=$(tracker_key "$key") || die "'$1' isn't a $(tracker_name) ticket key"
  tracker_fetch "$key" || die "couldn't read $(tracker_display "$key") from $(tracker_name): $TR_ERR"
  j=$TR_JSON
  title=$(printf '%s' "$j" | jq -r .title)
  [ -n "$tier" ] || tier=$(tracker_tier "$j")
  [ -n "$id" ] || id=$(tracker_default_id "$key")
  echo "$(tracker_display "$key") is a $(printf '%s' "$j" | jq -r '.type | if . == "" then "ticket" else . end') ($(printf '%s' "$j" | jq -r .status)): creating it as a $tier."
  TR_PREFETCHED=$j
  if [ -n "$parent" ]; then cmd_new "$id" "$tier" "$title" --ticket "$key" --parent "$parent"
  else cmd_new "$id" "$tier" "$title" --ticket "$key"; fi
}

cmd_tracker() {
  local sub=${1:-check} f key j
  shift || true
  case "$sub" in
    check)
      tracker_configured || { echo "No tracker configured (tracker.type is '$(tracker_type)'). oomm-init sets one up: Jira, GitHub Issues or Azure Boards."; return 0; }
      echo "Tracker: $(tracker_name)"
      case "$(tracker_type)" in
        jira) echo "  site: $(tr_url)  project: $(tr_project)"; [ -n "$(tr_url)" ] || die "tracker.url is empty: set your Jira site (https://<you>.atlassian.net)" ;;
        github) echo "  repository: $(tr_gh_repo)  API: $(tr_gh_api)"; [ -n "$(tr_gh_repo)" ] || die "no repository: set tracker.project_key to owner/repo" ;;
        azure) echo "  organisation: $(tr_url)  project: $(tr_project)"; [ -n "$(tr_url)" ] && [ -n "$(tr_project)" ] || die "set tracker.url (https://dev.azure.com/<org>) and tracker.project_key (the project name)" ;;
      esac
      echo "  comments: $([ "$(cfg '.tracker.comments')" = false ] && echo off || echo on) · statuses: $(cfg '.tracker.statuses // {} | to_entries | map("\(.key) → \(.value)") | join(", ") | if . == "" then "none mapped" else . end')"
      [ "${OOMM_TRACKER:-}" != off ] || { echo "  OOMM_TRACKER=off: the tracker isn't used from this shell."; return 0; }
      tr_auth >/dev/null || die "$TR_ERR"
      case "$(tracker_type)" in
        jira) tr_http GET "$(tr_url)/rest/api/2/myself" ;;
        github) tr_http GET "$(tr_gh_api)/repos/$(tr_gh_repo)" ;;
        azure) tr_http GET "$(tr_url)/_apis/projects/$(urlenc "$(tr_project)")?api-version=7.1" ;;
      esac || die "connection failed: $TR_ERR"
      echo "  ✔ connected$(printf '%s' "$TR_BODY" | jq -r '(.displayName // .full_name // .name // empty) | " (" + . + ")"' 2>/dev/null)" ;;
    show)
      [ -n "${1:-}" ] || die "usage: tracker show <ticket>"
      tracker_configured || die "no tracker is configured"
      key=$(tracker_key "$1") || die "'$1' isn't a $(tracker_name) ticket key"
      tracker_fetch "$key" || die "couldn't read $(tracker_display "$key"): $TR_ERR"
      j=$TR_JSON
      printf '%s' "$j" | jq -r '"\(.title)\n- type: \(.type)  status: \(.status)  labels: \(.labels | join(", "))\n- \(.url)"'
      echo "- Oomm would create: id $(tracker_default_id "$key"), tier $(tracker_tier "$j")  (oomm.sh import $1)"
      for f in "$ROOT"/docs/work/[!_]*/work.md; do
        [ -f "$f" ] && [ "$(fm "$f" ticket)" = "$key" ] && echo "- Already linked to work item $(fm "$f" id) (phase $(fm "$f" phase))"
      done
      echo
      printf '%s' "$j" | jq -r '.description' | head -40 ;;
    link)
      [ $# -ge 2 ] || die "usage: tracker link <id> <ticket>"
      tracker_configured || die "no tracker is configured"
      f=$(item_file "$1") || exit 1
      key=$(tracker_key "$2") || die "'$2' isn't a $(tracker_name) ticket key"
      fm_set "$f" ticket "$key"
      log_row "$f" "$(fm "$f" phase)" "Linked to $(tracker_name) $(tracker_display "$key")."
      echo "$(fm "$f" id) is linked to $(tracker_display "$key")."
      tracker_attach "$f" "$key"
      tracker_notify "$f" "linked to this ticket." ;;
    sync)
      f=$(item_file "${1:-}") || exit 1
      [ -n "$(fm "$f" ticket)" ] || die "$(fm "$f" id) has no ticket: oomm.sh tracker link $(fm "$f" id) <ticket>"
      tracker_configured || die "no tracker is configured"
      [ "${OOMM_TRACKER:-}" != off ] || die "the tracker is turned off (OOMM_TRACKER=off)"
      tracker_notify "$f" "current state."
      $TRACKER_DOWN || echo "$(tracker_display "$(fm "$f" ticket)") updated from $(fm "$f" id)." ;;
    *) die "usage: tracker [check | show <ticket> | link <id> <ticket> | sync <id>]" ;;
  esac
}

# tracker_validate -> errors and warnings for cmd_validate (prints "E:..." / "W:..." lines)
tracker_validate() {
  local t k v
  t=$(tracker_type)
  [ "$t" = none ] && return 0
  in_list "$t" "$TRACKER_TYPES" || { echo "E:tracker.type '$(cfg '.tracker.type')' isn't supported (jira, github, azure or none)"; return 0; }
  case "$(tr_url)" in http://*) echo "W:tracker.url starts with http://, so your token would be sent unencrypted: use https://" ;; esac
  case "$t" in
    jira)
      [ -n "$(tr_url)" ] || echo "E:tracker.url must be your Jira site, e.g. https://<you>.atlassian.net"
      [ -n "$(tr_project)" ] || echo "W:tracker.project_key is empty: work item ids won't be linked to Jira tickets automatically" ;;
    github) [ -n "$(tr_gh_repo)" ] || echo "W:tracker.project_key is empty and origin isn't a GitHub remote: set it to owner/repo" ;;
    azure)
      [ -n "$(tr_url)" ] || echo "E:tracker.url must be your Azure DevOps organisation, e.g. https://dev.azure.com/<org>"
      [ -n "$(tr_project)" ] || echo "E:tracker.project_key must be the Azure DevOps project name" ;;
  esac
  for k in $(cfg '(.tracker.statuses // {}) | keys | join(" ")'); do
    [ "$k" = done ] || in_list "$k" "$ALL_PHASES" || echo "E:tracker.statuses has unknown phase '$k' (phases: $ALL_PHASES done)"
  done
  if [ "$t" = github ]; then
    for v in $(cfg '(.tracker.statuses // {}) | to_entries[] | select(.value | (. == "open" or . == "closed" or startswith("label:")) | not) | .key'); do
      echo "E:tracker.statuses.$v: on GitHub a status is open, closed or label:<name>"
    done
  fi
  for k in $(cfg '(.tracker.types // {}) | to_entries[] | .value' | sort -u); do
    in_list "$k" "$ALL_TIERS_KNOWN" || { echo "E:tracker.types maps to unknown tier '$k'"; continue; }
    in_list "$k" "$TIERS" || echo "W:tracker.types maps to '$k', which isn't an enabled tier (feature is used instead)"
  done
  return 0
}
ALL_TIERS_KNOWN="initiative feature bug tech hotfix spike test trivial"
