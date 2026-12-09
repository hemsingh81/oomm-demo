# shellcheck shell=bash
# related.sh - `oomm.sh related <id>`: the knowledge-base pages and past work items that share code with a
# work item, most shared files first, so an assistant reads those instead of the whole of docs/.
# Read-only. Sourced by oomm.sh.

# related_map -> "id<TAB>file<TAB>time" for every commit on the first-parent history of HEAD and the
# default branch: each work item the commit touched (docs/work/<id>/...) with each code file (outside
# docs/) it changed. A merge counts as its whole branch (its diff against the first parent), so an item's
# documents and code are linked even when they were committed separately. One git call.
related_map() {
  local def r refs=HEAD
  def=$(default_branch)
  for r in "$def" "origin/$def"; do
    if git -C "$ROOT" rev-parse --verify -q "$r" >/dev/null; then refs="HEAD $r"; break; fi
  done
  # shellcheck disable=SC2086  # refs is one or two ref names
  git -C "$ROOT" log --first-parent -m --no-renames --name-only --format='@%ct' $refs -- 2>/dev/null | awk '
    function flush(  i, j) { for (i in ids) for (j = 1; j <= nf; j++) print i "\t" files[j] "\t" t; split("", ids); nf = 0 }
    /^@/ { flush(); t = substr($0, 2); next }
    $0 == "" { next }
    /^docs\/work\/[^\/_][^\/]*\// { split($0, p, "/"); ids[p[3]] = 1; next }
    /^docs\// { next }
    { files[++nf] = $0 }
    END { flush() }'
}

# related_files ID WORK_MD MAP [EXTRA...] -> the item's code files, one per line, sorted, none under docs/
related_files() {
  local id=$1 f=$2 map=$3 cur base def p x
  shift 3
  cur=$(current_branch); def=$(default_branch)
  {
    # Its history (commits that changed docs/work/<id>/, and merges of its branch)...
    awk -F'\t' -v id="$id" '$1 == id { print $2 }' "$map"
    # ...and, on its own branch, what that branch changes, uncommitted work included.
    if [ -n "$cur" ] && [ "$cur" = "$(fm "$f" branch)" ]; then
      if [ "$cur" != "$def" ]; then
        base=$(git -C "$ROOT" merge-base HEAD "$def" 2>/dev/null || git -C "$ROOT" merge-base HEAD "origin/$def" 2>/dev/null)
        [ -n "$base" ] && git -C "$ROOT" diff --name-only "$base" 2>/dev/null
      fi
      git -C "$ROOT" diff --name-only HEAD 2>/dev/null
      git -C "$ROOT" ls-files -o --exclude-standard 2>/dev/null
    fi
    for p in plan.md implementation-plan.md; do
      [ -f "$(dirname "$f")/$p" ] || continue
      grep -o '`[^` ]*`' "$(dirname "$f")/$p" | tr -d '`' | while IFS= read -r x; do
        x=${x#./}; x=${x%%:[0-9]*}
        if [ -f "$ROOT/$x" ]; then echo "$x"; elif [ -n "$x" ] && [ -d "$ROOT/$x" ]; then git -C "$ROOT" ls-files -- "$x"; fi
      done
    done
    [ $# -gt 0 ] && printf '%s\n' "$@"
  } | grep -v -e '^docs/' -e '^$' | sort -u
}

# related_pages FILES -> one JSON object per knowledge-base page whose sources cover any of FILES
related_pages() {
  local files=$1 pg src s t shared kind title rel
  for pg in $(kb_pages); do
    src=$(fm "$pg" sources); [ -n "$src" ] || continue
    shared=""
    for s in $(echo "$src" | tr ',' ' '); do
      while IFS= read -r t; do
        [ -n "$t" ] || continue
        case "$t" in "$s"*) shared="$shared$t"$'\n' ;; esac
      done <<<"$files"
    done
    [ -n "$shared" ] || continue
    rel=$(relpath "$pg"); kind=${rel#docs/}; kind=${kind%%/*}; [ "$kind" = "${rel#docs/}" ] && kind=docs
    title=$(fm "$pg" title); [ -n "$title" ] || title=$(sed -n 's/^# //p' "$pg" | head -1)
    jq -cn --arg path "$rel" --arg kind "$kind" --arg title "$title" --arg status "$(fm "$pg" status)" \
      --arg shared "$shared" \
      '{path: $path, kind: $kind, title: $title, status: $status, shared: ($shared | split("\n") | map(select(. != "")) | unique)}'
  done
}

# related_items ID FILES MAP -> one JSON object per other work item (in this checkout) whose commits changed any of FILES
related_items() {
  local id=$1 files=$2 map=$3 other t shared w d has x
  [ -n "$files" ] || return 0
  printf '%s\n' "$files" | awk -F'\t' -v id="$id" '
    FNR == NR { if ($0 != "") want[$0] = 1; next }
    $1 != id && ($2 in want) {
      if (!(($1, $2) in seen)) { seen[$1, $2] = 1; n[$1]++; list[$1] = list[$1] $2 "\n" }
      if ($3 > tmax[$1]) tmax[$1] = $3
    }
    END { for (i in n) { gsub(/\n/, ",", list[i]); print i "\t" n[i] "\t" tmax[i] "\t" list[i] } }' - "$map" |
  while IFS=$'\t' read -r other _ t shared; do
    w="$ROOT/docs/work/$other/work.md"; [ -f "$w" ] || continue
    d=$(dirname "$w"); has=""
    for x in retro plan; do [ -f "$d/$x.md" ] && has="$has $x"; done
    jq -cn --arg id "$other" --arg tier "$(fm "$w" tier)" --arg phase "$(fm "$w" phase)" --arg title "$(fm "$w" title)" \
      --arg has "$has" --arg shared "$shared" --argjson time "${t:-0}" \
      '{id: $id, tier: $tier, phase: $phase, title: $title, has: ($has | split(" ") | map(select(. != ""))),
        shared: ($shared | split(",") | map(select(. != "")) | sort), time: $time}'
  done
}

cmd_related() {
  local id="" json=false limit=5 mode="" f files pages items map
  local -a extra=()
  while [ $# -gt 0 ]; do
    case "$1" in
      --json) json=true; mode="" ;;
      --limit) [ $# -ge 2 ] || die "--limit needs a number"; limit=$2; shift; mode="" ;;
      --files) mode=files ;;
      -*) die "unknown option '$1' (usage: oomm.sh related <id> [--files <path>...] [--limit N] [--json])" ;;
      *) if [ "$mode" = files ]; then extra+=("${1#./}"); elif [ -z "$id" ]; then id=$1; else die "unexpected '$1' (to name files, put them after --files)"; fi ;;
    esac
    shift
  done
  [ -n "$id" ] || die "usage: oomm.sh related <id> [--files <path>...] [--limit N] [--json]"
  case "$limit" in '' | *[!0-9]* | 0) die "--limit needs a number of 1 or more" ;; esac
  f="$ROOT/docs/work/$id/work.md"
  [ -f "$f" ] || die "no work item '$id' in this checkout (oomm.sh find $id shows which branch has it)"
  OOMM_RELATED_MAP=$(mktemp "${TMPDIR:-/tmp}/oomm-related.XXXXXX"); map=$OOMM_RELATED_MAP
  trap 'rm -f "${OOMM_RELATED_MAP:-}"' EXIT
  related_map >"$map"
  files=$(related_files "$id" "$f" "$map" ${extra[@]+"${extra[@]}"})
  pages=$(related_pages "$files" | jq -cs 'sort_by(-(.shared | length), .path)')
  items=$(related_items "$id" "$files" "$map" | jq -cs 'sort_by(-(.shared | length), -.time, .id)')
  if $json; then
    jq -n --arg id "$id" --arg files "$files" --argjson pages "$pages" --argjson items "$items" --argjson limit "$limit" \
      '{id: $id, files: ($files | split("\n") | map(select(. != ""))),
        pages: $pages[:$limit], items: ($items[:$limit] | map(del(.time))),
        more: {pages: ([($pages | length) - $limit, 0] | max), items: ([($items | length) - $limit, 0] | max)}}'
    return 0
  fi
  jq -rn --arg id "$id" --arg files "$files" --argjson pages "$pages" --argjson items "$items" --argjson limit "$limit" '
    def few: if length > 2 then "\(.[:2] | join(", ")) +\(length - 2) more" else join(", ") end;
    def more($n): if $n > $limit then ["  +\($n - $limit) more (--limit \($n))"] else [] end;
    ($files | split("\n") | map(select(. != ""))) as $f
    | if ($f | length) == 0 then
        "No code files are known for \($id) yet (no changes on its branch, no commits, no existing paths in its plans). Name some with: oomm.sh related \($id) --files <path>..."
      elif ($pages | length) == 0 and ($items | length) == 0 then
        "Nothing in docs/ or past work items shares code with \($id) (\($f | length) file(s): \($f | few)). Name other files with --files <path>..."
      else
        (["Related to \($id), by shared code (\($f | length) file(s): \($f | few)). Read these before going on."]
         + (if ($pages | length) > 0 then ["", "Docs pages"]
              + ($pages[:$limit] | map("- \(.path) (\(.kind)\(if .status != "" then ", \(.status)" else "" end)): \(.title) - \(.shared | few)"))
              + more($pages | length) else [] end)
         + (if ($items | length) > 0 then ["", "Past work items (docs/work/<id>/)"]
              + ($items[:$limit] | map("- \(.id) \(.title) (\(.tier), \(.phase)\(if (.has | length) > 0 then "; \(.has | join(", "))" else "" end)) - \(.shared | few)"))
              + more($items | length) else [] end))
        | join("\n")
      end'
}
