#!/usr/bin/env bash
# PreToolUse hook (Bash). Closes the gap where files are changed through the shell instead of the
# Edit and Write tools. It recognises the common forms (redirection into a file, sed -i / perl -i,
# tee, cp, mv, rm, touch, truncate, patch, git apply/am/checkout/restore/stash pop) and applies the
# same rule as guard-edit.sh to each target. Git-ignored files (build output, node_modules) and
# temporary files are always allowed. Anything it can't parse is allowed: it's a guard rail, not a
# sandbox; AGENTS.md forbids working around it.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "$0")/../lib.sh"

command -v jq >/dev/null || exit 0
input=$(cat)
cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
[ -n "$cmd" ] || exit 0
git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1 || exit 0

# Drop heredoc bodies. Quoted words that look like paths lose their quotes ("src/a.js" -> src/a.js), so
# quoting a file name doesn't hide it; other quoted text becomes '_Q_', so "a -> b" isn't read as a
# redirect (and an empty '' stays empty: BSD sed -i '' has one).
scan=$(printf '%s\n' "$cmd" | awk '
  skip { t = $0; gsub(/^[ \t]+/, "", t); if (t == delim) skip = 0; next }
  { line = $0
    if (match(line, /<<-?[ \t]*["'"'"']?[A-Za-z_][A-Za-z0-9_]*/)) {
      d = substr(line, RSTART, RLENGTH); gsub(/^<<-?[ \t]*["'"'"']?/, "", d); delim = d; skip = 1
    }
    print line }' | awk -v RS='\001' '
  # Walk the whole command (one record: a quoted string may span lines, like a commit message) keeping
  # track of quotes; replace every quoted string as a whole.
  function flush(q, body) {
    if (body == "") return q q
    if (body ~ /^[A-Za-z0-9_.\/@:+,=-]+$/) return body
    return q "_Q_" q
  }
  { out = ""; q = ""; body = ""
    n = length($0)
    for (i = 1; i <= n; i++) {
      c = substr($0, i, 1)
      if (q == "") {
        # a comment (# at the start of a word) runs to the end of its line: quotes in it are not quotes
        if (c == "#" && (i == 1 || substr($0, i - 1, 1) ~ /[ \t\n;&|(]/)) {
          e = index(substr($0, i), "\n"); if (e == 0) break; i = i + e - 2; continue
        }
        if (c == "\\" && i < n) { out = out c substr($0, i + 1, 1); i++; continue }
        if (c == "\047" || c == "\"") { q = c; body = ""; continue }
        out = out c
      } else if (q == "\"" && c == "\\" && i < n) { body = body substr($0, i + 1, 1); i++
      } else if (c == q) { out = out flush(q, body); q = ""
      } else { body = body c }
    }
    if (q != "") out = out flush(q, body)   # unterminated: treat what is there as quoted text
    print out }')

# Variables set earlier in the same command (d=docs/work/X; cat > $d/a.md) are replaced by their values,
# so the real path is checked. Only plain values; anything else stays as written (and is checked as written).
while IFS= read -r asg; do
  [ -n "$asg" ] || continue
  name=${asg%%=*}; value=${asg#*=}   # letters, digits and ./@:+,_- only: safe inside the sed below
  scan=$(printf '%s\n' "$scan" | sed -E "s#\\\$\\{$name\\}#$value#g; s#\\\$$name([^A-Za-z0-9_]|\$)#$value\\1#g")
done < <(printf '%s\n' "$scan" | grep -oE '(^|[;&|[:space:]])[A-Za-z_][A-Za-z0-9_]*=[A-Za-z0-9_./@:+,-]+' | sed -E 's/^[;&|[:space:]]//')

# Fast path: nothing here can write a file.
grep -Eq '(>|(^|[;&|[:space:]])(sed|perl)[[:space:]].*-[a-z]*i|(^|[;&|[:space:](])(tee|cp|mv|rm|touch|truncate|patch|install|ln)[[:space:]]|git[[:space:]]+(apply|am|checkout|restore|stash))' <<<"$scan" || exit 0

list_targets() {
  printf '%s\n' "$scan" | tr ';&|()' '\n\n\n\n\n' | while IFS= read -r part; do
    set -f   # never expand globs in the command being parsed (this loop runs in a subshell)
    # redirections: > file and >> file (not >&2)
    printf '%s\n' "$part" | grep -oE '[0-9]?>>?[[:space:]]*[^[:space:]&>|;<]+' | sed -E 's/^[0-9]?>>?[[:space:]]*//'
    set -- $part
    while [ $# -gt 0 ]; do case "$1" in sudo | command | builtin | env | *=*) shift ;; *) break ;; esac; done
    verb=${1:-}; [ $# -gt 0 ] && shift
    case "$verb" in
      sed | perl)
        case " $* " in
          *" -i"* | *" -pi"* | *" -ni"* | *" --in-place"*)
            # The first operand is the script unless -e/-f gave it; the rest are files. BSD `sed -i ''`
            # has an empty suffix argument right after -i.
            has_e=false; for a in "$@"; do case "$a" in -e | -f | --expression | --file) has_e=true ;; -[!-]*e) [ "$verb" = perl ] && has_e=true ;; esac; done
            script_seen=$has_e; skip=false; prev=""
            for a in "$@"; do
              if $skip; then skip=false; prev=$a; continue; fi
              case "$a" in
                -e | -f | --expression | --file) skip=true ;;
                -[!-]*e) [ "$verb" = perl ] && skip=true ;;   # perl -pie 'code'
                -*) ;;
                "''" | '""') [ "$prev" = "-i" ] || script_seen=true ;;   # BSD empty suffix, or an empty script
                "'_Q_'" | '"_Q_"') if $script_seen; then echo "__ANY__"; else script_seen=true; fi ;;   # the script, or a name we can't read
                *) if $script_seen; then echo "$a"; else script_seen=true; fi ;;
              esac
              prev=$a
            done ;;
        esac ;;
      tee | touch | truncate | rm) for a in "$@"; do case "$a" in -* | "''" | '""') ;; "'_Q_'" | '"_Q_"') echo "__ANY__" ;; *) echo "$a" ;; esac; done ;;
      cp | mv | install | ln) [ $# -gt 0 ] && eval "echo \"\${$#}\"" ;;
      patch) echo "__ANY__" ;;
      git)
        case "${1:-}" in
          apply | am) echo "__ANY__" ;;
          stash) case "${2:-}" in pop | apply) echo "__ANY__" ;; esac ;;
          checkout | restore)
            shift
            for a in "$@"; do case "$a" in -*) ;; *) [ -f "$ROOT/$a" ] || [ -f "$a" ] || [ -d "$a" ] && echo "$a" ;; esac; done ;;
        esac ;;
    esac
  done | grep -vE '^(/dev/|&|$)' | sed -E "s/^('_Q_'|\"_Q_\")$/__ANY__/" | sort -u
}
targets=$(list_targets)
[ -n "$targets" ] || exit 0

reasons=""
while IFS= read -r t; do
  case "$t" in "" | "''" | '""' | "'_Q_'" | '"_Q_"') continue ;; esac
  if [ "$t" = "__ANY__" ]; then
    why=$(edit_allowed "__any_code_file__") || reasons+="- this command can change code:"$'\n'"$why"$'\n'
    continue
  fi
  case "$t" in /tmp/* | /private/tmp/* | /var/folders/* | "${TMPDIR:-/nonexistent}"*) continue ;; esac
  case "$t" in /*) abs=$t ;; *) abs="$PWD/$t" ;; esac
  abs=$(normpath "$abs")
  case "$abs" in "$ROOT"/*) ;; *) continue ;; esac
  rel=$(relpath "$abs")
  if grep -Eq '^docs/work/[^/]+/work\.md$' <<<"$rel"; then
    reasons+="- $rel: change a work item's phase and approvals with .oomm/oomm.sh, and its other parts with the file edit tool, not the shell."$'\n'
    continue
  fi
  if git -C "$ROOT" check-ignore -q -- "$rel" 2>/dev/null || git -C "$ROOT" check-ignore -q -- "$rel/" 2>/dev/null; then continue; fi
  why=$(edit_allowed "$rel") || reasons+="- $rel:"$'\n'"$why"$'\n'
done <<<"$targets"

[ -z "$reasons" ] && exit 0
block "Blocked: this shell command changes files the Oomm process doesn't allow yet on branch '$(current_branch)'.
$reasons
Don't work around this with another command or tool; finish the missing step first, or ask the user."
