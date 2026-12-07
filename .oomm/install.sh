#!/usr/bin/env bash
# Install (or upgrade) Oomm in a repository, for whichever AI tools the team uses.
#
#   ./install.sh <path-to-repo> [--tools claude,copilot,cursor,codex,gemini,antigravity,devin,kiro|all]
#   ./install.sh <path-to-repo> --upgrade        # newer engine, skills and templates; keeps your config and docs
# A first install at a terminal offers to set up the process (oomm.sh init). --init asks its questions
# even without a terminal (answers from standard input), --no-init never asks.
#
# Without cloning, from inside your repository (OOMM_VERSION=v1.2.3 pins a release; default: the latest):
#   curl -fsSL https://raw.githubusercontent.com/hemsingh81/oomm/main/install.sh | bash -s -- . [--tools …]
# The release it downloads must match the release's SHA256SUMS (see below).
# Once installed, upgrade with:  bash .oomm/oomm.sh upgrade
#
# Never overwrites your files: an existing AGENTS.md, CLAUDE.md, .gitattributes or tool settings file is merged
# (Oomm's part is added between markers), and everything else that already exists is left alone.
# Needs bash 3.2+, git and jq (on Windows: Git Bash or WSL).
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
SRC="$HERE/template"

die() { echo "install: $*" >&2; exit 1; }
# sha256_of FILE -> its SHA-256 (sha256sum on Linux and Git Bash, shasum on macOS); empty if neither exists
sha256_of() {
  if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1
  elif command -v shasum >/dev/null; then shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

# No template next to this script (run from a pipe, or as a project's .oomm/install.sh by `oomm.sh upgrade`):
# download a release and run its installer. One compound command, so a piped bash has read all of it first.
# The release's archive is installed only if it matches the release's SHA256SUMS; OOMM_REQUIRE_ATTESTATION=1
# also checks, with gh, that it was built by this repository's release workflow. Releases from before
# checksums were published (v1.1.1 and older) install only with OOMM_ALLOW_UNVERIFIED=1.
if [ ! -f "$SRC/.oomm/oomm.sh" ]; then
  repo=${OOMM_REPO:-https://github.com/hemsingh81/oomm} v=${OOMM_VERSION:-latest}
  command -v curl >/dev/null || die "curl is required to download Oomm"
  [ "$v" != latest ] || { v=$(curl -fsSIL --max-time 30 -o /dev/null -w '%{url_effective}' "$repo/releases/latest"); v=${v##*/}; }
  v=v${v#v}
  printf '%s\n' "$v" | grep -Eq '^v[0-9]+\.[0-9]+\.[0-9]+$' || die "couldn't find Oomm release '${OOMM_VERSION:-latest}' at $repo"
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/oomm.XXXXXX")
  a="oomm-$v.tar.gz" verified="" rc=1
  echo "Downloading Oomm $v from $repo"
  if curl -fsSL --max-time 300 -o "$tmp/$a" "$repo/releases/download/$v/$a" &&
     curl -fsSL --max-time 60 -o "$tmp/SHA256SUMS" "$repo/releases/download/$v/SHA256SUMS"; then
    want=$(awk -v a="$a" '$2 == a || $2 == "*" a { print $1; exit }' "$tmp/SHA256SUMS")
    got=$(sha256_of "$tmp/$a")
    if [ -z "$got" ]; then
      echo "install: sha256sum or shasum is needed to check the download; not installing it" >&2
    elif [ -z "$want" ] || [ "$want" != "$got" ]; then
      echo "install: $a doesn't match the SHA-256 in the release's SHA256SUMS; not installing it" >&2
    else
      verified="its SHA-256 matches the release's SHA256SUMS"
    fi
  elif [ "${OOMM_ALLOW_UNVERIFIED:-}" = 1 ]; then
    echo "install: WARNING: $v has no checksums; installing GitHub's source archive unchecked (OOMM_ALLOW_UNVERIFIED=1)" >&2
    curl -fsSL --max-time 300 -o "$tmp/$a" "$repo/archive/refs/tags/$v.tar.gz" && verified="not checked (OOMM_ALLOW_UNVERIFIED=1)"
  else
    echo "install: couldn't download $a and its SHA256SUMS from $repo/releases/tag/$v." >&2
    echo "install: releases from before checksums were published (v1.1.1 and older) install only with OOMM_ALLOW_UNVERIFIED=1." >&2
  fi
  if [ -n "$verified" ] && [ "${OOMM_REQUIRE_ATTESTATION:-}" = 1 ]; then
    if command -v gh >/dev/null && gh attestation verify "$tmp/$a" --repo "${repo#https://github.com/}" >/dev/null 2>&1; then
      verified="$verified, and its attestation shows it was built by ${repo#https://github.com/}'s release workflow"
    else
      echo "install: couldn't verify the attestation of $a (OOMM_REQUIRE_ATTESTATION=1 needs gh, logged in); not installing it" >&2
      verified=""
    fi
  fi
  if [ -n "$verified" ]; then
    if tar -xzf "$tmp/$a" -C "$tmp" 2>/dev/null && inst=$(ls "$tmp"/*/install.sh 2>/dev/null) && [ -f "$inst" ]; then
      echo "Checked $a: $verified."
      bash "$inst" "$@" </dev/null; rc=$?
    else
      echo "install: couldn't unpack $a" >&2
    fi
  fi
  rm -rf "$tmp"; exit $rc
fi
target="" tools="" upgrade=false init=ask
while [ $# -gt 0 ]; do
  case "$1" in
    --tools) tools=${2:-}; shift 2 ;;
    --tools=*) tools=${1#--tools=}; shift ;;
    --upgrade) upgrade=true; shift ;;
    --init) init=yes; shift ;;
    --no-init) init=no; shift ;;
    -h | --help) sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) die "unknown option $1" ;;
    *) target=$1; shift ;;
  esac
done
[ -n "$target" ] || die "usage: install.sh <path-to-repo> [--tools <list>|all] [--upgrade] [--init|--no-init]"
[ -d "$target" ] || die "$target is not a directory"
command -v git >/dev/null || die "git is required"
command -v jq >/dev/null || die "jq is required: macOS 'brew install jq', Debian/Ubuntu 'sudo apt install jq', Windows 'winget install jqlang.jq'"
T=$(cd "$target" && pwd -P)   # physical path: /var/folders/… on macOS is really /private/var/folders/…
git -C "$T" rev-parse --git-dir >/dev/null 2>&1 || die "$T is not a git repository (run 'git init' there first)"
# Compare physical paths both ways (git may print C:/… on Windows, or a path through a symlink).
top=$(cd "$(git -C "$T" rev-parse --show-toplevel)" 2>/dev/null && pwd -P)
[ "$top" = "$T" ] || die "give the repository's top-level folder (${top:-$(git -C "$T" rev-parse --show-toplevel)})"
if $upgrade && [ ! -f "$T/.oomm/oomm.sh" ]; then die "no Oomm install found in $T (drop --upgrade to install)"; fi
# oomm_version is the settings format. A project whose settings are newer than this release would be broken
# by it; when a release changes the format, it migrates older settings here.
have=$(jq -r '.oomm_version // 1' "$T/.oomm/config.json" 2>/dev/null) want=$(jq -r '.oomm_version // 1' "$SRC/.oomm/config.json")
if $upgrade && [ "${have:-1}" -gt "$want" ] 2>/dev/null; then
  die "this project's settings (format $have) are newer than this Oomm release (format $want): install a newer release"
fi

added=0 kept=0 updated=0
if $upgrade; then   # what changed between the installed version and this one
  old=$(tr -d ' \n' <"$T/.oomm/VERSION" 2>/dev/null) new=$(tr -d ' \n' <"$SRC/.oomm/VERSION")
  if [ "$old" = "$new" ]; then echo "Oomm v$new is already installed; checking its files."
  else
    echo "Upgrading Oomm ${old:+from v$old }to v$new. What changed:"
    awk -v o="## v$old " '/^## / { on = 1 } o != "## v " && index($0, o) == 1 { exit } on { print "  " $0 }' "$HERE/CHANGELOG.md" 2>/dev/null
  fi
  echo
fi
copy_new() {   # REL: copy if missing; on upgrade, also replace files Oomm owns
  local rel=$1 owned=${2:-false}
  if [ ! -e "$T/$rel" ]; then
    mkdir -p "$(dirname "$T/$rel")"; cp -p "$SRC/$rel" "$T/$rel"; added=$((added + 1))
  elif $upgrade && $owned; then
    cmp -s "$SRC/$rel" "$T/$rel" || { cp -p "$SRC/$rel" "$T/$rel"; updated=$((updated + 1)); }
  else
    kept=$((kept + 1))
  fi
}
# Files Oomm owns: replaced by --upgrade. Everything else is the project's once installed.
owned() {
  case "$1" in
    .oomm/config.json | .oomm/generated.txt) return 1 ;;
    .oomm/* | .agents/skills/oomm-*/* | docs/work/_templates/* | .github/workflows/oomm.yml) return 0 ;;
    *) return 1 ;;
  esac
}

# Each AI tool's files are generated by `oomm.sh tools sync` for the tools the team enabled, merging into
# any settings files the project already has; they are never copied from the template.
skip=$(grep -v '^#' "$SRC/.oomm/generated.txt" 2>/dev/null)
skip+=$'\n'".oomm/generated.txt"$'\n'"CLAUDE.md"$'\n'"GEMINI.md"$'\n'".github/copilot-instructions.md"$'\n'".claude/settings.json"$'\n'".gemini/settings.json"

cd "$SRC" || exit 1
while IFS= read -r rel; do
  rel=${rel#./}
  case "$rel" in AGENTS.md | .gitattributes | .DS_Store | */.DS_Store) continue ;; esac
  grep -qxF -- "$rel" <<<"$skip" && continue
  if owned "$rel"; then copy_new "$rel" true; else copy_new "$rel" false; fi
done < <(find . -type f | sort)
cd "$T" || exit 1

# This installer, so that `oomm.sh upgrade` can fetch and run the next one.
if ! cmp -s "$HERE/install.sh" .oomm/install.sh; then
  if [ -e .oomm/install.sh ]; then updated=$((updated + 1)); else added=$((added + 1)); fi
  cp "$HERE/install.sh" .oomm/install.sh
fi

# AGENTS.md: the shared instructions. Merge into an existing one; on upgrade replace only Oomm's section.
START='<!-- oomm:process:start'; END='<!-- oomm:process:end -->'
if [ ! -f AGENTS.md ]; then
  cp "$SRC/AGENTS.md" AGENTS.md; added=$((added + 1))
elif grep -qF "$START" AGENTS.md; then
  if $upgrade; then
    awk -v s="$START" -v e="$END" -v src="$SRC/AGENTS.md" '
      function block(  l, on) { while ((getline l < src) > 0) { if (index(l, s) == 1) on = 1; if (on) print l; if (index(l, e) == 1) on = 0 } }
      index($0, s) == 1 { skip = 1; block(); next }
      skip && index($0, e) == 1 { skip = 0; next }
      !skip' AGENTS.md >AGENTS.md.oomm && mv AGENTS.md.oomm AGENTS.md
    updated=$((updated + 1))
  fi
else
  { cat AGENTS.md; printf '\n'; cat "$SRC/AGENTS.md"; } >AGENTS.md.oomm && mv AGENTS.md.oomm AGENTS.md
  echo "AGENTS.md: your existing instructions are kept at the top; Oomm's were added below them."
fi

# config.json is the project's: an upgrade only adds settings it doesn't have yet (new features' defaults).
if $upgrade && [ -f .oomm/config.json ]; then
  # New top-level sections are added whole; inside "models" (whose list of tools and phases grows) missing
  # entries are added too, and knowledge.types if the project has none yet. Other sections are left alone:
  # a tier, gate or document type you removed stays removed.
  if jq -s '.[0] as $u | .[1] as $t | ($t + $u) | if ($t | has("models")) then .models = (($t.models // {}) * ($u.models // {})) else . end
      | if ($t.knowledge.types != null) and ((.knowledge.types // null) == null) then .knowledge.types = $t.knowledge.types else . end' \
      .oomm/config.json "$SRC/.oomm/config.json" >.oomm/config.json.oomm 2>/dev/null && [ -s .oomm/config.json.oomm ]; then
    if [ "$(jq -S . .oomm/config.json.oomm)" != "$(jq -S . .oomm/config.json)" ]; then
      mv .oomm/config.json.oomm .oomm/config.json
      echo "config.json: added the defaults of new settings; your settings are unchanged."
    else
      rm -f .oomm/config.json.oomm
    fi
  else
    rm -f .oomm/config.json.oomm
    echo "config.json: couldn't add new settings automatically; compare it with $SRC/.oomm/config.json." >&2
  fi
fi

# .gitattributes: add the lines that are missing.
touch .gitattributes
while IFS= read -r line; do
  [ -n "$line" ] || continue
  grep -qxF -- "$line" .gitattributes || { printf '%s\n' "$line" >>.gitattributes; }
done <"$SRC/.gitattributes"

chmod +x .oomm/*.sh .oomm/hooks/*.sh .oomm/ci/*.sh .oomm/evals/*.sh .oomm/githooks/* 2>/dev/null
echo "Oomm files: $added added, $updated updated, $kept already there (left as they were)."
echo

# Per-clone setup: git hook, each AI tool's files, then a health check. OOMM_ROOT pins it to the target,
# whatever project an AI session running this installer belongs to.
export OOMM_ROOT="$T"
unset OOMM_CONFIG
if [ -n "$tools" ]; then bash .oomm/oomm.sh setup --tools "$tools"; else bash .oomm/oomm.sh setup; fi
status=$?

if $upgrade; then
  printf '\nNext: review the changes (git diff), then commit them together:  git add -A && git commit -m "Upgrade Oomm to v%s"\n' "$(cat .oomm/VERSION)"
  printf 'Each teammate gets them with their next pull.\n'
  exit $status
fi

# The process setup. The settings belong to the repository, so only a project that isn't set up yet is
# offered it, and only when someone is at a terminal (never in CI or a pipe): --init runs it anyway
# (answers from standard input; at its end, the recommended ones), --no-init never.
initialized=$(jq -r '.initialized' .oomm/config.json 2>/dev/null)
if [ "$init" = ask ] && [ "$initialized" != true ] && [ -t 0 ] && [ -t 1 ]; then
  printf '\nSet up the process now, in this terminal? A few questions, each with a recommended answer. [Y/n] '
  read -r a || a=n
  case $a in [nN]*) init=no ;; *) init=yes ;; esac
fi
if [ "$init" = yes ]; then
  echo
  bash .oomm/oomm.sh init && initialized=true
fi

if [ "$initialized" = true ]; then
  cat <<EOF

Next steps
  1. Commit everything together:  git add -A && git commit -m "Adopt the Oomm development process"
  2. Each teammate, once in their clone:  bash .oomm/oomm.sh setup
  3. Open the repository in your AI tool and ask for work in your own words.
  Change the setup any time:  bash .oomm/oomm.sh init, or type  oomm-init  in your AI tool.
  Which files each tool uses, and what works where: .oomm/TOOLS.md
EOF
else
  cat <<EOF

Next steps
  1. Set up the process:  bash .oomm/oomm.sh init  in a terminal, or type  oomm-init  in your AI tool
     (or just ask for work: it sets itself up with recommended settings).
  2. Commit everything Oomm added, together:  git add -A && git commit -m "Adopt the Oomm development process"
  3. Each teammate, once in their clone:  bash .oomm/oomm.sh setup
  Which files each tool uses, and what works where: .oomm/TOOLS.md
EOF
fi
exit $status
