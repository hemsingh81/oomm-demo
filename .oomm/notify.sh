# shellcheck shell=bash
# notify.sh - `oomm.sh notify`: tell the team in Slack or Microsoft Teams when work waits on someone.
# Webhook addresses come only from the environment (OOMM_SLACK_WEBHOOK, OOMM_TEAMS_WEBHOOK; on GitHub,
# repository secrets of the same names), never from a file. Posting never blocks anything: a failure is a
# warning. Sourced by oomm.sh.
#
#   notify digest [--fetch] [--all]   everything waiting on someone or overdue (the daily message)
#   notify changed <git-ref>          items whose "waiting on" changed, or that were approved, since <git-ref>
#   notify item <id>                  one item's state now
#   notify test                       a test message
#   --dry-run (with any of them) prints the message instead of posting it.

notify_targets() {   # -> "slack teams" for the webhooks that are set
  local t=""
  [ -n "${OOMM_SLACK_WEBHOOK:-}" ] && t="$t slack"
  [ -n "${OOMM_TEAMS_WEBHOOK:-}" ] && t="$t teams"
  echo "${t# }"
}

notify_repo_url() {   # -> https://github.com/owner/repo when known
  local u
  if [ -n "${GITHUB_REPOSITORY:-}" ]; then echo "${GITHUB_SERVER_URL:-https://github.com}/$GITHUB_REPOSITORY"; return; fi
  u=$(git -C "$ROOT" remote get-url origin 2>/dev/null) || return 0
  case "$u" in
    git@github.com:*) u="https://github.com/${u#git@github.com:}" ;;
    https://*github.com/*) u="https://github.com/${u#*github.com/}" ;;
    *) return 0 ;;
  esac
  echo "${u%.git}"
}

# notify_people WAITING_ON -> JSON [{name, slack}] of the roster members it names (by role or by name)
notify_people() {
  cfg -c --arg w "$1" '
    ($w | split(":")[0] | ascii_downcase | gsub(" or |/|&"; ",") | split(",") | map(gsub("^\\s+|\\s+$"; "")) | map(select(. != ""))) as $who
    | [(.team.members // [])[] | select(any(.roles[]?; . as $r | $who | index($r)) or ((.name | ascii_downcase) as $n | $who | index($n)))
       | {name, slack: (.slack // "")}] | unique_by(.name)'
}

# notify_line BASE [DETAIL] -> JSON line for one item: {id, title, url, detail, people}
notify_line() {
  local b=$1 detail=${2:-} wait url repo
  wait=$(fm "$b.md" waiting_on)
  [ -n "$detail" ] || detail="waiting on $wait"
  repo=$(notify_repo_url)
  [ -n "$repo" ] && url="$repo/blob/$(fm "$b.md" branch)/docs/work/$(fm "$b.md" id)/work.md"
  jq -nc --arg id "$(fm "$b.md" id)" --arg title "$(fm "$b.md" title)" --arg url "${url:-}" --arg detail "$detail" \
    --argjson people "$(notify_people "$wait" || echo '[]')" '{id: $id, title: $title, url: $url, detail: $detail, people: ($people // [])}'
}

# notify_send HEADING LINES_JSON DRY: post to every webhook set (or print, with DRY=true)
notify_send() {
  local heading=$1 lines=$2 dry=$3 t url payload code rc=0
  local repo; repo=$(notify_repo_url)
  if [ "$(jq length <<<"$lines")" = 0 ]; then echo "notify: nothing to report."; return 0; fi
  if $dry; then
    echo "$heading"
    jq -r '.[] | "- \(.id) \(.title): \(.detail)\(if (.people | length) > 0 then " (\(.people | map(.name) | join(", ")))" else "" end)"' <<<"$lines"
    return 0
  fi
  [ -n "$(notify_targets)" ] || { echo "notify: no webhook set (OOMM_SLACK_WEBHOOK or OOMM_TEAMS_WEBHOOK); nothing posted."; return 0; }
  for t in $(notify_targets); do
    case $t in
      slack)
        url=$OOMM_SLACK_WEBHOOK
        payload=$(jq -c --arg h "$heading" --arg repo "$repo" '
          def esc: gsub("&"; "&amp;") | gsub("<"; "&lt;") | gsub(">"; "&gt;");
          {text: ($h + "\n" + (map("• " + (if .url != "" then "<\(.url)|\(.id)>" else .id end) + " \(.title | esc): \(.detail | esc)"
              + (if (.people | length) > 0 then " — " + (.people | map(if .slack != "" then "<@\(.slack)>" else (.name | esc) end) | join(", ")) else "" end)) | join("\n"))
              + (if $repo != "" then "\n<\($repo)|\($repo | sub("^https://[^/]+/"; ""))>" else "" end))}' <<<"$lines") ;;
      teams)
        url=$OOMM_TEAMS_WEBHOOK
        payload=$(jq -c --arg h "$heading" '
          {type: "message", attachments: [{contentType: "application/vnd.microsoft.card.adaptive", content: {
            "$schema": "http://adaptivecards.io/schemas/adaptive-card.json", type: "AdaptiveCard", version: "1.4",
            body: ([{type: "TextBlock", text: $h, weight: "Bolder", wrap: true}]
              + map({type: "TextBlock", wrap: true, text: ("- " + (if .url != "" then "[\(.id)](\(.url))" else .id end) + " \(.title): \(.detail)"
                  + (if (.people | length) > 0 then " (" + (.people | map(.name) | join(", ")) + ")" else "" end))}))}}]}' <<<"$lines") ;;
    esac
    code=$(curl -sS -m 15 -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' --data "$payload" "$url" 2>/dev/null) || code=000
    case $code in
      2*) echo "notify: posted to $t ($(jq length <<<"$lines") item(s))." ;;
      *) echo "notify: warning: couldn't post to $t (HTTP $code); check the webhook address." >&2; rc=1 ;;
    esac
  done
  [ $rc = 0 ] || echo "notify: nothing else was affected." >&2
  return 0
}

cmd_notify() {
  local sub=${1:-} dry=false a args=() lines id base why heading name f
  shift || true
  for a in "$@"; do if [ "$a" = --dry-run ]; then dry=true; else args+=("$a"); fi; done
  set -- "${args[@]+"${args[@]}"}"
  name=$(cfg '.project.name // empty'); [ -n "$name" ] || name=$(basename "$ROOT")
  case "$sub" in
    digest)
      [ "$(cfg '.notify.digest != false')" = false ] && { echo "notify: the daily message is off (notify.digest in config.json)."; return 0; }
      collect_items "$@"
      lines='[]'
      while IFS='|' read -r id _ _ base; do
        [ -n "$id" ] || continue
        [ "$(fm "$base.md" phase)" = done ] && continue
        why=$(due_reason "$base")
        if [ -n "$why" ]; then lines=$(jq -c --argjson l "$(notify_line "$base" "$why")" '. + [$l]' <<<"$lines")
        elif [ -n "$(fm "$base.md" waiting_on)" ]; then lines=$(jq -c --argjson l "$(notify_line "$base")" '. + [$l]' <<<"$lines"); fi
      done <"$OOMM_TMP/items"
      heading="$name: work waiting on someone ($(jq length <<<"$lines"))"
      notify_send "$heading" "$lines" "$dry" ;;
    changed)
      local ref=${1:-} old new rel gate
      [ -n "$ref" ] || die "usage: notify changed <git-ref> [--dry-run]"
      [ "$(cfg '.notify.changes != false')" = false ] && { echo "notify: messages on changes are off (notify.changes in config.json)."; return 0; }
      git -C "$ROOT" rev-parse -q --verify "$ref^{commit}" >/dev/null || { echo "notify: $ref isn't in this clone; nothing to compare."; return 0; }
      OOMM_TMP=$(mktemp -d "${TMPDIR:-/tmp}/oomm.XXXXXX"); trap 'rm -rf "${OOMM_TMP:-}"' EXIT
      lines='[]'
      for f in "$ROOT"/docs/work/[!_]*/work.md; do
        [ -f "$f" ] || continue
        rel=${f#"$ROOT"/}
        git -C "$ROOT" show "$ref:$rel" >"$OOMM_TMP/old.md" 2>/dev/null || : >"$OOMM_TMP/old.md"
        cp "$f" "$OOMM_TMP/new.md"; cp "$(log_file "$f")" "$OOMM_TMP/new.log" 2>/dev/null || : >"$OOMM_TMP/new.log"
        for gate in $GATES; do
          old=$(fm "$OOMM_TMP/old.md" "$(gate_flag "$gate")"); new=$(fm "$f" "$(gate_flag "$gate")")
          if [ "$new" = true ] && [ "$old" != true ]; then
            lines=$(jq -c --argjson l "$(notify_line "$OOMM_TMP/new" "$gate approved by $(fm "$f" "$(gate_flag "$gate")_by" | sed 's/ *<[^>]*>//; s/ on [0-9-]*$//')")" '. + [$l | .people = []]' <<<"$lines")
          fi
        done
        old=$(fm "$OOMM_TMP/old.md" waiting_on); new=$(fm "$f" waiting_on)
        if [ -n "$new" ] && [ "$new" != "$old" ] && [ "$(fm "$f" phase)" != done ]; then
          lines=$(jq -c --argjson l "$(notify_line "$OOMM_TMP/new" "now waiting on $new")" '. + [$l]' <<<"$lines")
        fi
      done
      notify_send "$name: work moved on" "$lines" "$dry" ;;
    item)
      f=$(item_file "${1:-}") || exit 1
      OOMM_TMP=$(mktemp -d "${TMPDIR:-/tmp}/oomm.XXXXXX"); trap 'rm -rf "${OOMM_TMP:-}"' EXIT
      cp "$f" "$OOMM_TMP/i.md"; cp "$(log_file "$f")" "$OOMM_TMP/i.log" 2>/dev/null || : >"$OOMM_TMP/i.log"
      why=$(due_reason "$OOMM_TMP/i")
      [ -n "$why" ] || { if [ -n "$(fm "$f" waiting_on)" ]; then why="waiting on $(fm "$f" waiting_on)"; else why="at $(fm "$f" phase)"; fi; }
      notify_send "$name: $(fm "$f" id)" "[$(notify_line "$OOMM_TMP/i" "$why")]" "$dry" ;;
    test)
      notify_send "$name: Oomm can post here" '[{"id": "TEST", "title": "a test message", "url": "", "detail": "messages about work waiting on people will look like this", "people": []}]' "$dry" ;;
    *) die "usage: notify digest|changed <git-ref>|item <id>|test [--dry-run]" ;;
  esac
}
