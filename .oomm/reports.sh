# shellcheck shell=bash
# reports.sh - reports built from the work items' history (log.md), across every branch: delivery metrics
# (`oomm.sh metrics`) and the approvals audit (`oomm.sh audit`). Sourced by oomm.sh.

# item_events BASE -> one tab-separated line per event in the item's log:
#   kind  id  tier  phase  start  end  by  via  quote  recorded_by  title
# kinds: created, stage (time spent in a stage; end empty while it's the current one), done,
# wait (a gate waiting for its approval: from the first "Waiting on" in that stage, else from entering it,
# to the approval; end empty while waiting), approval, reopen, retier, expedite, confirm.
item_events() {
  local b=$1
  awk -F' [|] ' -v id="$(fm "$b.md" id)" -v tier="$(fm "$b.md" tier)" -v title="$(fm "$b.md" title)" \
      -v gates=" $GATES " -v phase_now="$(fm "$b.md" phase)" -v created="$(fm "$b.md" created)" '
    function out(k, p, s, e, by, via, q, who) { gsub(/\t/, " ", q); print k "\t" id "\t" tier "\t" p "\t" s "\t" e "\t" by "\t" via "\t" q "\t" who "\t" title }
    function enter(p, d) {
      if (cur != "" && cur != "done") out("stage", cur, since, d)
      cur = p; since = d; waited = ""
      if (p == "done") out("done", "", d, d)
    }
    function who_of(s) { sub(/ via .*/, "", s); return s }
    function quoted(s) { if (match(s, /: ".*"\./)) return substr(s, RSTART + 3, RLENGTH - 5); return "" }
    function via_of(s,   v) { if (!match(s, / via [^:]*:/)) return ""; v = substr(s, RSTART + 5, RLENGTH - 6); return v }
    /^\| [0-9][0-9][0-9][0-9]-/ {
      d = $1; sub(/^\| /, "", d); p = $2; note = $3; who = $4; sub(/ \|[[:space:]]*$/, "", who)
      if (note ~ /^Work item created/) { out("created", p, d, d); enter(p, d); next }
      if (note ~ /^Imported from /) { if (cur == "") { out("created", p, d, d); enter(p, d) } next }
      if (cur == "") { out("created", p, d, d); enter(p, d) }
      if (note ~ /^Approved by /) {
        s = note; sub(/^Approved by /, "", s); by = s; sub(/: ".*$/, "", by)
        v = via_of(note); by = who_of(by)
        out("approval", p, d, d, by, v, quoted(note), who)
        if (index(gates, " " p " ")) out("wait", p, (waited != "" ? waited : since), d)
      } else if (note ~ /^Reopened at /) {
        out("reopen", p, d, d, "", "", "", who); enter(p, d); next
      } else if (note ~ /^Retiered from /) {
        s = note; sub(/^Retiered from /, "", s); r = s; sub(/ by .*/, "", r)
        by = s; sub(/^[^ ]+ to [^ ]+ by /, "", by); sub(/: ".*$/, "", by); by = who_of(by)
        out("retier", p, d, d, by, via_of(note), quoted(note) " (" r ")", who); enter(p, d); next
      } else if (note ~ /^EXPEDITED /) {
        out("expedite", p, d, d, who, "", quoted(note), who)
      } else if (note ~ /^Expedite confirmed after the fact by /) {
        s = note; sub(/^Expedite confirmed after the fact by /, "", s); by = s; sub(/: ".*$/, "", by)
        out("confirm", p, d, d, who_of(by), via_of(note), quoted(note), who)
      } else if (note ~ /^Waiting on: /) {
        if (waited == "") waited = d
      }
      if (match(note, /Next: [a-z-]+\.$/)) enter(substr(note, RSTART + 6, RLENGTH - 7), d)
    }
    END {
      if (cur == "" && created != "") { out("created", phase_now, created, created); cur = phase_now; since = created }
      if (cur != "" && cur != "done") {
        out("stage", cur, since, "")
        if (index(gates, " " cur " ")) out("wait", cur, (waited != "" ? waited : since), "")
      }
    }' "$b.log"
}

# all_events [--fetch] [--all] -> $OOMM_TMP/events: every item's events (collect_items picks each item's copy)
all_events() {
  local id base
  collect_items "$@"
  : >"$OOMM_TMP/events"
  while IFS='|' read -r id _ _ base; do
    [ -n "$id" ] && item_events "$base" >>"$OOMM_TMP/events"
  done <"$OOMM_TMP/items"
}

events_json() {   # -> JSON array of the events
  jq -Rsc 'split("\n") | map(select(. != "") | split("\t")
    | {kind: .[0], id: .[1], tier: .[2], phase: .[3], start: .[4], end: .[5], by: .[6], via: .[7], quote: .[8], recorded_by: .[9], title: .[10]})' \
    "$OOMM_TMP/events"
}

# metrics [--days N | --since YYYY-MM-DD] [--json] [--fetch] [--all]
cmd_metrics() {
  local days=90 since="" json=false pass=() a
  while [ $# -gt 0 ]; do
    a=$1
    case "$a" in
      --days) days=${2:-}; shift 2 || shift; case "$days" in '' | *[!0-9]*) die "--days takes a number" ;; esac ;;
      --since) since=${2:-}; shift 2 || shift; case "$since" in [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;; *) die "--since takes a date, YYYY-MM-DD" ;; esac ;;
      --json) json=true; shift ;;
      --fetch | --all) pass+=("$a"); shift ;;
      *) die "usage: metrics [--days N | --since YYYY-MM-DD] [--json] [--fetch] [--all]" ;;
    esac
  done
  [ -n "$since" ] || since=$(days_ago "$days")
  all_events "${pass[@]+"${pass[@]}"}"
  local report
  report=$(events_json | jq -c --arg since "$since" --arg today "$(today)" '
    # Log times are UTC to the minute (2026-12-07T10:15Z); older rows have only a date (midnight UTC).
    def ts: if length == 10 then . + "T00:00:00Z" else sub("Z$"; ":00Z") end | fromdateiso8601;
    def hours($a; $b): (($b | ts) - ($a | ts)) / 3600 | . * 100 | round / 100;
    def stats: sort | {count: length, median: (if length == 0 then null elif length % 2 == 1 then .[length / 2 | floor] else ((.[length / 2 - 1] + .[length / 2]) / 2) end), average: (if length == 0 then null else (add / length * 100 | round / 100) end), longest: (if length == 0 then null else max end)};
    (now | strftime("%Y-%m-%dT%H:%MZ")) as $now |
    . as $ev
    | ($ev | map(select(.kind == "created")) | map({key: .id, value: .start}) | from_entries) as $created
    | ($ev | map(select(.kind == "done")) | map({key: .id, value: .start}) | from_entries) as $done
    | ($ev | map(select(.kind == "created")) | map({key: .id, value: .tier}) | from_entries) as $tier
    | [$created | keys[] | select(($done[.] // "9999") >= $since)] as $active
    | {
        since: $since, until: $today, unit: "hours",
        items_active: ($active | length),
        items_finished: ([$done | to_entries[] | select(.value >= $since)] | length),
        cycle_time: ([$done | to_entries[] | select(.value >= $since) | {tier: $tier[.key], hours: hours($created[.key]; .value)}]
          | group_by(.tier) | map({tier: .[0].tier} + (map(.hours) | stats))),
        approval_wait: ([$ev[] | select(.kind == "wait" and .end != "" and .end >= $since)] | group_by(.phase)
          | map({stage: .[0].phase} + (map(hours(.start; .end)) | stats))),
        waiting_now: ([$ev[] | select(.kind == "wait" and .end == "")] | map({id, stage: .phase, hours: hours(.start; $now)}) | sort_by(-.hours)),
        stage_time: ([$ev[] | select(.kind == "stage" and .end != "" and .end >= $since)] | group_by(.phase)
          | map({stage: .[0].phase} + (map(hours(.start; .end)) | stats))),
        reopened: ([$ev[] | select(.kind == "reopen" and .start >= $since)] | {count: length, items: (map(.id) | unique), stages: (group_by(.phase) | map({stage: .[0].phase, count: length}))}),
        retiered: ([$ev[] | select(.kind == "retier" and .start >= $since)] | length),
        expedited: ([$ev[] | select(.kind == "expedite" and .start >= $since)] | length)
      }
    | .reopen_rate = (if .items_active == 0 then 0 else (.reopened.items | length) * 100 / .items_active | round end)')
  if $json; then echo "$report"; return 0; fi
  local order
  order=$(printf '%s\n' $ALL_PHASES | jq -Rsc 'split("\n") | map(select(. != ""))')
  jq -r --argjson order "$order" '
    def n: if . == null then "–" elif . < 1 then "\(. * 60 | round) min" elif . < 48 then "\(. * 10 | round / 10) h" else "\(. / 24 * 10 | round / 10) d" end;
    def by_stage: sort_by(.stage as $s | $order | index($s) // 99);
    "# Delivery metrics, \(.since) to \(.until)", "",
    "\(.items_active) work item(s) active in this period; \(.items_finished) finished.", "",
    "## Cycle time: created to done", "",
    (if (.cycle_time | length) == 0 then "Nothing finished in this period." else
      ("| Kind | Finished | Median | Average | Longest |", "|------|---------:|-------:|--------:|--------:|",
       (.cycle_time[] | "| \(.tier) | \(.count) | \(.median | n) | \(.average | n) | \(.longest | n) |")) end), "",
    "## Waiting for approval: asked to approved", "",
    (if (.approval_wait | length) == 0 then "No approvals in this period." else
      ("| Stage | Approvals | Median | Average | Longest |", "|-------|----------:|-------:|--------:|--------:|",
       (.approval_wait | by_stage[] | "| \(.stage) | \(.count) | \(.median | n) | \(.average | n) | \(.longest | n) |")) end), "",
    (if (.waiting_now | length) > 0 then ("Waiting now: " + (.waiting_now | map("\(.id) for \(.stage), \(.hours | n)") | join("; ")), "") else empty end),
    "## Time in each stage", "",
    (if (.stage_time | length) == 0 then "No stage finished in this period." else
      ("| Stage | Times passed | Median | Average | Longest |", "|-------|-------------:|-------:|--------:|--------:|",
       (.stage_time | by_stage[] | "| \(.stage) | \(.count) | \(.median | n) | \(.average | n) | \(.longest | n) |")) end), "",
    "## Rework", "",
    "- Reopened: \(.reopened.items | length) of \(.items_active) item(s) (\(.reopen_rate)%)\(if .reopened.count > 0 then ": \(.reopened.items | join(", ")); at \(.reopened.stages | map("\(.stage) \(.count)") | join(", "))" else "" end)",
    "- Kind of work changed (retiered): \(.retiered)",
    "- Expedited (approvals deferred in an emergency): \(.expedited)", "",
    "From the times in each item'"'"'s log.md (UTC; older rows have only a date, counted from midnight), across every branch active in the last 180 days (--all: every branch). min = minutes, h = hours, d = days."
  ' <<<"$report"
}

# audit [<id>...] [--since D] [--until D] [--md | --csv | --json] [--fetch] [--all]
cmd_audit() {
  local since="" until="" fmt=md ids="" pass=() a
  while [ $# -gt 0 ]; do
    a=$1
    case "$a" in
      --since | --until)
        case "${2:-}" in [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;; *) die "$a takes a date, YYYY-MM-DD" ;; esac
        if [ "$a" = --since ]; then since=$2; else until=$2; fi; shift 2 || die "'$1' needs a value" ;;
      --md) fmt=md; shift ;; --csv) fmt=csv; shift ;; --json) fmt=json; shift ;;
      --fetch | --all) pass+=("$a"); shift ;;
      -*) die "usage: audit [<id>...] [--since YYYY-MM-DD] [--until YYYY-MM-DD] [--md | --csv | --json] [--fetch] [--all]" ;;
      *) ids="$ids $(printf '%s' "$a" | tr '[:lower:]' '[:upper:]')"; shift ;;
    esac
  done
  all_events "${pass[@]+"${pass[@]}"}"
  local rows
  rows=$(events_json | jq -c --arg since "$since" --arg until "${until:-9999-12-31}" --arg ids "$ids" '
    ($ids | split(" ") | map(select(. != ""))) as $want
    | map(select(.kind | IN("approval", "expedite", "confirm", "retier", "reopen"))
      | select(.start >= $since and .start <= $until)
      | select(($want | length) == 0 or (.id as $i | $want | index($i))))
    | map({date: .start, id, title, kind: .tier, stage: .phase,
           event: {approval: "approved", expedite: "expedited (approvals deferred)", confirm: "expedite confirmed",
                   retier: "kind of work changed (approvals cleared)", reopen: "reopened (later approvals cleared)"}[.kind],
           approver: .by, given_via: (if .via == "" then (if .by == "" or (.by | ascii_downcase) == (.recorded_by | ascii_downcase) then "themselves" else "" end) else .via end),
           words: .quote, recorded_by})
    | sort_by(.date, .id)')
  case $fmt in
    json) echo "$rows" ;;
    csv) jq -r '(["date", "id", "title", "kind", "stage", "event", "approver", "given_via", "words", "recorded_by"] | @csv),
                (.[] | [.date, .id, .title, .kind, .stage, .event, .approver, .given_via, .words, .recorded_by] | @csv)' <<<"$rows" ;;
    md)
      jq -r --arg since "${since:-the start}" --arg until "${until:-$(today)}" --arg repo "$(basename "$ROOT")" '
        def cell: tostring | gsub("\\|"; "/") | gsub("\n"; " ");
        "# Approvals audit: \($repo), \($since) to \($until)", "",
        "\(length) event(s): \(map(select(.event == "approved")) | length) approval(s), \(map(select(.event | startswith("expedite"))) | length) expedite event(s), \(map(select(.event | startswith("reopened") or startswith("kind"))) | length) reopen or kind change(s).", "",
        (if length == 0 then "Nothing recorded in this period." else
          ("| When (UTC) | Item | Stage | Event | Approver | Given via | Their words | Recorded by |",
           "|------|------|-------|-------|----------|-----------|-------------|-------------|",
           (.[] | "| \(.date | sub("T"; " ") | sub("Z$"; "")) | \(.id): \(.title | cell) | \(.stage) | \(.event) | \(.approver | cell) | \(.given_via | cell) | \(.words | cell) | \(.recorded_by | cell) |")) end), "",
        "From each work item'"'"'s log.md (written only by oomm.sh), across every branch active in the last 180 days (--all: every branch).",
        "\"Given via\" is where an approver said it when someone else recorded it. Who committed each record is in git history (git log -p docs/work/<id>/log.md)."
      ' <<<"$rows" ;;
  esac
}
