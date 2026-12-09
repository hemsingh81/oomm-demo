# shellcheck shell=bash
# init.sh - `oomm.sh init`: set up or change the process from a terminal, without an AI tool.
# It asks the questions in init-questions.json (the oomm-init skill asks the same ones), works on a copy of
# config.json, validates the copy and saves it only when it's valid. Sourced by oomm.sh.
#
# Answers are read from standard input: Enter takes the recommended answer, and at the end of input every
# remaining question takes its recommended answer, so `init </dev/null` behaves like `init --defaults`.

INIT_EOF=false

init_read() {   # PROMPT -> the line typed (empty at end of input)
  local line
  if $INIT_EOF; then REPLY=""; return; fi
  printf '%s' "$1"
  if IFS= read -r line; then REPLY=$line; else INIT_EOF=true; REPLY=""; echo; fi
}

# init_detect -> JSON of what the repository says: name, description, type, codebase, github, people, me, tools
init_detect() {
  local name desc type codebase gh people tracked n
  cd "$ROOT" || return 1
  name=$( [ -f package.json ] && jq -r '.name // empty' package.json 2>/dev/null ); [ -n "$name" ] || name=$(basename "$ROOT")
  desc=""
  if [ -f README.md ]; then
    desc=$(awk '/^[[:space:]]*$/ { next } /^(#|\[|!|<|`|=|-|\||>)/ { next } { print; exit }' README.md | cut -c1-200)
  fi
  tracked=$(git ls-files 2>/dev/null)
  type=library
  if [ -f pubspec.yaml ] || [ -d android ] || [ -d ios ] || grep -qE '\.xcodeproj/' <<<"$tracked"; then type=mobile
  elif [ -f package.json ] && jq -e '((.dependencies // {}) + (.devDependencies // {})) | keys | any(IN("react", "next", "vue", "svelte", "@angular/core", "nuxt", "@remix-run/react", "astro"))' package.json >/dev/null 2>&1; then type="web application"
  elif [ -f package.json ] && jq -e '(.dependencies // {}) | keys | any(IN("express", "fastify", "koa", "@nestjs/core", "hapi"))' package.json >/dev/null 2>&1; then type=api
  elif [ -f go.mod ] || [ -f pom.xml ] || [ -f gradlew ] || ls ./*.csproj ./*.sln >/dev/null 2>&1 || grep -qE '(manage\.py|app\.py|main\.py)$' <<<"$tracked"; then type=api
  fi
  n=$(git rev-list --count HEAD 2>/dev/null || echo 0)
  codebase=new
  if [ "$n" -gt 3 ] || grep -vqE '^(\.oomm/|\.agents/|\.claude/|\.github/|docs/|AGENTS\.md|CLAUDE\.md|README|LICENSE|\.git)' <<<"$tracked"; then codebase=existing; fi
  [ -n "$tracked" ] || codebase=new
  gh=false; case "$(git remote get-url origin 2>/dev/null)" in *github.com*) gh=true ;; esac
  people=$(git shortlog -sne --since=6.months HEAD 2>/dev/null | head -15 \
    | sed -nE 's/^[[:space:]]*[0-9]+[[:space:]]+(.*[^ ]) <([^>]*)>$/\1|\2/p' \
    | jq -R 'split("|") | {name: .[0], email: .[1]}' | jq -sc .)
  jq -n --arg name "$name" --arg desc "$desc" --arg type "$type" --arg codebase "$codebase" --argjson gh "$gh" \
    --argjson people "${people:-[]}" --arg mn "$(git config user.name 2>/dev/null)" --arg me "$(git config user.email 2>/dev/null)" \
    --arg tracked "$tracked" '
    ($tracked | split("\n")) as $f
    | def has_path(re): $f | any(test(re));
    {name: $name, description: $desc, type: $type, codebase: $codebase, github: $gh, people: $people,
     me: {name: $mn, email: $me},
     tools: [
       (select(has_path("^(\\.claude/|CLAUDE\\.md$)")) | "claude"),
       (select(has_path("^\\.github/(copilot|instructions/)")) | "copilot"),
       (select(has_path("^(\\.cursor/|\\.cursorrules$)")) | "cursor"),
       (select(has_path("^\\.codex/")) | "codex"),
       (select(has_path("^(\\.gemini/|GEMINI\\.md$)")) | "gemini"),
       (select(has_path("^(\\.windsurf/|\\.windsurfrules$|\\.devin/)")) | "devin"),
       (select(has_path("^\\.kiro/")) | "kiro")
     ]}'
}

init_ctx() { jq -c --argjson d "$INIT_D" '{c: ., d: $d}' "$INIT_TMP"; }   # -> {c: config copy, d: detected}

# init_ask Q DEFAULT -> sets ANSWER (JSON)
init_ask() {
  local q=$1 def=$2 type ask about n i line v bad
  type=$(jq -r .type <<<"$q"); ask=$(jq -r .ask <<<"$q"); about=$(jq -r '.about // empty' <<<"$q")
  echo; echo "$ask"; [ -n "$about" ] && echo "  $about"
  case $type in
    choice)
      n=$(jq '.options | length' <<<"$q")
      i=$(jq --argjson d "$def" '[.options[].value] | index($d) // 0' <<<"$q")
      jq -r --argjson k "$i" '.options | to_entries[] | "  \(.key + 1)) \(.value.label)\(if .key == $k then " (Recommended)" else "" end)\(if .value.about then ": \(.value.about)" else "" end)"' <<<"$q"
      while :; do
        init_read "Choose 1-$n [$((i + 1))]: "
        line=${REPLY// /}
        [ -z "$line" ] && { ANSWER=$(jq -c --argjson k "$i" '.options[$k].value' <<<"$q"); return; }
        case $line in *[!0-9]*) ;; *) if [ "$line" -ge 1 ] && [ "$line" -le "$n" ]; then ANSWER=$(jq -c --argjson k "$((line - 1))" '.options[$k].value' <<<"$q"); return; fi ;; esac
        echo "  Type a number from 1 to $n."
      done ;;
    multi)
      jq -r --argjson d "$def" '.options | to_entries[] | "  \(.key + 1)) [\(if (.value.value as $v | $d | index($v)) then "x" else " " end)] \(.value.label)"' <<<"$q"
      n=$(jq '.options | length' <<<"$q")
      while :; do
        init_read "Numbers separated by spaces; Enter keeps the [x] ones; 0 for none: "
        line=$(printf '%s' "$REPLY" | tr ',' ' ')
        [ -z "${line// /}" ] && { ANSWER=$def; return; }
        [ "${line// /}" = 0 ] && { ANSWER='[]'; return; }
        bad=""; for v in $line; do case $v in *[!0-9]*) bad=1 ;; *) { [ "$v" -ge 1 ] && [ "$v" -le "$n" ]; } || bad=1 ;; esac; done
        [ -z "$bad" ] && { ANSWER=$(jq -c --arg l "$line" '[($l | split(" ") | map(select(. != "") | tonumber - 1) | unique)[] as $k | .options[$k].value]' <<<"$q"); return; }
        echo "  Type numbers from 1 to $n."
      done ;;
    text)
      init_read "[$(jq -r . <<<"$def")] (Enter keeps it, - for empty): "
      case $REPLY in "") ANSWER=$def ;; -) ANSWER='""' ;; *) ANSWER=$(jq -Rc . <<<"$REPLY") ;; esac ;;
    members) init_members "$def" ;;
  esac
}

# init_members DEFAULT -> ANSWER: the roster, typed one person per line
init_members() {
  local list=$1 roles people line who rl m bad first=true
  roles=$(jq -r '.team.roles | join(" ")' "$INIT_TMP")
  people=$(jq -c '.people' <<<"$INIT_D")
  echo "  Now:"; jq -r 'if length == 0 then "  (nobody yet)" else .[] | "  - \(.name) <\(.email)>\(if (.github // "") != "" then " @\(.github)" else "" end): \(.roles | join(", "))" end' <<<"$list"
  if [ "$(jq length <<<"$people")" -gt 0 ]; then
    echo "  People who committed recently:"; jq -r 'to_entries[] | "  \(.key + 1)) \(.value.name) <\(.value.email)>"' <<<"$people"
  fi
  echo "  Roles: $roles"
  echo "  Type one person per line, as  2: tech-lead, developer  (a number above) or"
  echo "  Jane Doe <jane@example.com> @janedoe: product-owner  (the @handle is optional)."
  echo "  Enter on its own keeps the list above; after typing people, an empty line finishes."
  while :; do
    init_read "> "
    line=$REPLY
    if [ -z "$line" ]; then ANSWER=$list; return; fi
    $first && { list='[]'; first=false; }
    case $line in *:*) who=${line%:*}; rl=${line##*:} ;; *) echo "  Add the roles after a colon."; continue ;; esac
    rl=$(printf '%s' "$rl" | tr ',' ' ')
    bad=""; for m in $rl; do in_list "$m" "$roles" || bad="$bad $m"; done
    [ -z "${rl// /}" ] && bad=" (none given)"
    [ -n "$bad" ] && { echo "  Unknown role:$bad. Roles: $roles"; continue; }
    who=$(printf '%s' "$who" | sed -E 's/^[[:space:]]+|[[:space:]]+$//g')
    case $who in
      *[!0-9]*)
        m=$(printf '%s' "$who" | sed -nE 's/^(.*[^ ])[[:space:]]*<([^>]+)>[[:space:]]*(@([A-Za-z0-9-]+))?$/\1|\2|\4/p')
        [ -n "$m" ] || { echo "  Write it as  Name <email> @handle: roles"; continue; }
        m=$(jq -Rc 'split("|") | {name: .[0], email: .[1], github: .[2]}' <<<"$m") ;;
      *)
        m=$(jq -c --argjson k "$((who - 1))" '.[$k] // empty | . + {github: ""}' <<<"$people")
        [ -n "$m" ] || { echo "  There's no person $who above."; continue; } ;;
    esac
    list=$(jq -c --argjson m "$m" --arg r "$rl" '[.[] | select((.email | ascii_downcase) != ($m.email | ascii_downcase))] + [$m + {roles: ($r | split(" ") | map(select(. != "")) | unique)}]' <<<"$list")
    echo "  Added $(jq -r .name <<<"$m"). Next person, or Enter to finish."
  done
}

init_apply() {   # Q ANSWER: apply the answer to the copy
  jq --argjson v "$2" --argjson p "$INIT_P" "$(jq -r .apply <<<"$1")" "$INIT_TMP" >"$INIT_TMP.2" && mv "$INIT_TMP.2" "$INIT_TMP" \
    || die "init: couldn't apply the answer to '$(jq -r .id <<<"$1")'"
}

init_summary() {
  jq -r '
    "  Project:  \(.project.name)\(if .project.description != "" then ": \(.project.description)" else "" end)",
    "  Process:  \(.process.preset); approvals at \(.process.gates | join(", "))",
    "  Team:     \(if .team.mode == "solo" then "just you" else (.team.members | map("\(.name) (\(.roles | join(", ")))") | join("; ")) end)",
    "  Commits:  \(if .source_control.ai_may_open_pr then "the AI commits and opens pull requests" elif .source_control.ai_may_commit then "the AI commits, people push" else "people commit; the AI never does" end)",
    "  AI tools: \(.tools.enabled | join(", "))",
    "  Commands: \([.commands | to_entries[] | select((.value | type) == "string" and .value != "") | .key] | if length == 0 then "none found yet" else join(", ") end)"
  ' "$INIT_TMP"
}

cmd_init() {
  local defaults=false sections="" sets="" first q id sec fast ctx def when ans asked mode i line
  while [ $# -gt 0 ]; do
    case "$1" in
      --defaults) defaults=true; shift ;;
      --section) sections="$sections ${2:-}"; shift 2 || die "'$1' needs a value" ;;
      --set) sets="$sets${2:-}"$'\n'; shift 2 || die "'$1' needs a value" ;;
      *) die "usage: init [--defaults] [--section <id>]... [--set <question>=<answer>]..." ;;
    esac
  done
  $CONFIG_OK || die ".oomm/config.json is missing or invalid"
  local Q="$OOMM_DIR/init-questions.json"
  [ -f "$Q" ] || die "init: $Q is missing (run oomm.sh upgrade)"
  for i in $sections; do jq -e --arg s "$i" '.sections | any(.id == $s)' "$Q" >/dev/null || die "init: unknown section '$i' (sections: $(jq -r '[.sections[].id] | join(", ")' "$Q"))"; done
  INIT_TMP="$CONFIG.init.$$"
  cp "$CONFIG" "$INIT_TMP"
  # shellcheck disable=SC2064  # expand now: the copy's name is fixed
  trap "rm -f '$INIT_TMP' '$INIT_TMP.2'" EXIT
  INIT_P=$(jq -sc 'map({(.preset): .}) | add' "$OOMM_DIR"/presets/*.json)
  INIT_D=$(init_detect) || die "init: couldn't look at the repository"
  first=true; [ "$(jq -r '.initialized' "$INIT_TMP")" = true ] && first=false
  $defaults && INIT_EOF=true

  echo "Oomm setup for $(basename "$ROOT")"
  if $first; then
    echo; echo "Found in the repository:"
    OOMM_CONFIG="$INIT_TMP" bash "$OOMM_DIR/oomm.sh" detect --write | grep -vE '^(Detected:|Saved to)' | sed 's/^/  /'
    jq -r '"  - people who committed in the last 6 months: \(.people | length)", "  - on GitHub: \(if .github then "yes" else "no" end)"' <<<"$INIT_D"
  else
    echo; echo "Current setup:"; init_summary
  fi

  if [ -n "$sections" ]; then mode=sections
  elif $first; then
    echo; echo "The recommended setup: the $(jq -r "$(jq -r '.questions[] | select(.id == "preset") | .default' "$Q")" <<<"$(init_ctx)") process,"
    echo "people commit (the AI never does), the AI never deploys, and your answers on the team and AI tools."
    init_ask '{"type": "choice", "ask": "How do you want to set up?", "options": [{"value": "fast", "label": "Use the recommended setup", "about": "a few questions"}, {"value": "all", "label": "Walk me through each part"}]}' '"fast"'
    mode=$(jq -r . <<<"$ANSWER")
    [ "$mode" = all ] && { mode=sections; sections=$(jq -r '[.sections[].id] | join(" ")' "$Q"); }
  else
    init_ask "$(jq -c '{type: "multi", ask: "What do you want to change?", options: [.sections[] | {value: .id, label: .label}]}' "$Q")" '[]'
    sections=$(jq -r 'join(" ")' <<<"$ANSWER")
    [ -n "$sections" ] || { echo "Nothing to change."; return 0; }
    mode=sections
  fi

  while IFS= read -r q <&3; do
    id=$(jq -r .id <<<"$q"); sec=$(jq -r .section <<<"$q"); fast=$(jq -r '.fast // false' <<<"$q")
    if [ "$mode" = fast ]; then asked=$fast; else in_list "$sec" "$sections" || continue; asked=true; fi
    ctx=$(init_ctx)
    when=$(jq -r '.when // "true"' <<<"$q")
    [ "$(jq -r "$when" <<<"$ctx" 2>/dev/null)" = true ] || continue
    def=$(jq -c "$(jq -r .default <<<"$q")" <<<"$ctx" 2>/dev/null) || def=null
    line=$(grep -E "^$id=" <<<"$sets" | tail -1)
    if [ -n "$line" ]; then
      ans=${line#*=}; jq -e . >/dev/null 2>&1 <<<"$ans" || ans=$(jq -Rc . <<<"$ans")
    elif $asked && ! $INIT_EOF; then
      init_ask "$q" "$def"; ans=$ANSWER
    else
      ans=$def
    fi
    init_apply "$q" "$ans"
  done 3< <(jq -c '.questions[]' "$Q")
  jq '.initialized = true' "$INIT_TMP" >"$INIT_TMP.2" && mv "$INIT_TMP.2" "$INIT_TMP"

  echo; echo "Checking the settings…"
  if ! OOMM_CONFIG="$INIT_TMP" bash "$OOMM_DIR/oomm.sh" validate; then
    echo "Nothing was saved. Run oomm.sh init again, or fix these in your AI tool with oomm-init." >&2
    return 1
  fi
  echo; echo "The setup:"; init_summary
  if ! $INIT_EOF; then
    init_read "Save it? [Y/n] "
    case $REPLY in [nN]*) echo "Nothing was saved."; return 1 ;; esac
  fi
  mv "$INIT_TMP" "$CONFIG"; trap - EXIT

  # AGENTS.md: the project block at the top.
  if [ -f "$ROOT/AGENTS.md" ] && grep -qF '<!-- /oomm:project -->' "$ROOT/AGENTS.md"; then
    awk -v n="$(jq -r .project.name "$CONFIG")" -v d="$(jq -r .project.description "$CONFIG")" '
      $0 == "<!-- oomm:project -->" { print; print "# " n; if (d != "") { print ""; print d }; skip = 1; next }
      $0 == "<!-- /oomm:project -->" { skip = 0 }
      !skip' "$ROOT/AGENTS.md" >"$ROOT/AGENTS.md.oomm" && mv "$ROOT/AGENTS.md.oomm" "$ROOT/AGENTS.md"
  fi
  # docs/process-changes.md: what changed, so the team knows.
  local pc="$ROOT/docs/process-changes.md" what
  if $first; then what="Set up the process: $(jq -r '"\(.process.preset) preset, \(.team.mode)"' "$CONFIG")"; else what="Changed: $(printf '%s' "${sections# }" | tr ' ' ',')"; fi
  [ -f "$pc" ] || printf '# Process changes\n\n| Date | Who | Change | Why |\n|------|-----|--------|-----|\n' >"$pc"
  printf '| %s | %s | %s (oomm.sh init) | %s |\n' "$(date +%Y-%m-%d)" "$(git -C "$ROOT" config user.name 2>/dev/null || echo unknown)" "$what" \
    "$(if $first; then echo "first setup"; else echo "updated settings"; fi)" >>"$pc"

  echo; bash "$OOMM_DIR/oomm.sh" tools sync | tail -1
  cat <<EOF

Saved to .oomm/config.json. Next:
  - Commit everything together:  git add -A && git commit -m "Set up the Oomm development process"
  - Each teammate, once in their clone:  bash .oomm/oomm.sh setup
  - To change something later:  bash .oomm/oomm.sh init  (or type oomm-init in your AI tool).
    Single stages, approvers, commands and the knowledge base are changed with oomm-init.
EOF
}
