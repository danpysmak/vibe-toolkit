#!/bin/bash
# Checks version numbers against main (fetched first), so two branches built side by side, in
# workspaces that don't know about each other, can't ship different changes under one number.
# `vibe-toolkit update` installs a tool only when its version differs from the installed one: a
# change merged under a number a Mac already has never reaches that Mac, and nothing says so.
#
# It fails when, compared with the latest main:
#   - something a tool puts on the Mac changed, but its version isn't above main's. For a
#     Hammerspoon tool that's its tool.conf, config.lua and what files= lists; for an app tool,
#     everything but README.md, NOTES.md, CHANGELOG.md and test/.
#   - the hub (hub/hub.lua, hub/icons/) or the vibe-toolkit command changed, but the version in
#     the root CHANGELOG.md isn't above main's.
#   - a CHANGELOG has a heading that isn't a version, or one that isn't below the one above it
#     (e.g. two 1.4 sections, from a merge conflict resolved by keeping both).
# Docs and tests never need a new version. A tool that isn't on main yet can have any version.
# Uncommitted and new files count too. Run: bash test/version-check.sh (part of run-all.sh).
set -u
REPO=$(cd "$(dirname "$0")/.." && pwd)
cd "${REPO}"
MAIN=origin/main
status=0
ok() { echo "✓ $*"; }
fail() { echo "✗ $*"; status=1; }

if [ ! -e .git ]; then echo "Not a git clone, so there's no main to compare with: skipped."; exit 0; fi
if ! GIT_TERMINAL_PROMPT=0 git fetch --quiet origin main 2>/dev/null; then
  echo "(Couldn't fetch main: comparing with main as it was last fetched.)"
fi
if ! git rev-parse --verify --quiet "${MAIN}^{commit}" >/dev/null; then
  echo "There's no ${MAIN} to compare with: skipped."; exit 0
fi
if ! base=$(git merge-base "${MAIN}" HEAD 2>/dev/null); then
  fail "Couldn't find where this branch left main (a shallow clone?)."; exit 1
fi
echo "Against main at $(git rev-parse --short "${MAIN}"):"

conf() { { sed -n "s/^${2}=//p" "$1" 2>/dev/null || true; } | head -1; }  # conf <tool.conf> <key>
top_version() { awk '/^## /{print $2; exit}'; }  # reads a CHANGELOG on stdin
above() {  # above <a> <b>: a is a higher version than b (1.10 is above 1.9)
  awk -v a="$1" -v b="$2" 'BEGIN { n = split(a, x, "."); m = split(b, y, "."); if (m > n) n = m
    for (i = 1; i <= n; i++) { if (x[i] + 0 > y[i] + 0) exit 0; if (x[i] + 0 < y[i] + 0) exit 1 }
    exit 1 }'
}
next_after() {  # 1.9 -> 1.10
  awk -v v="$1" 'BEGIN { n = split(v, x, "."); x[n]++; s = x[1]; for (i = 2; i <= n; i++) s = s "." x[i]; print s }'
}

# 1. Every CHANGELOG: each heading is a version, lower than the one above it.
for log in CHANGELOG.md tools/*/CHANGELOG.md; do
  [ -f "${log}" ] || continue
  problem=$(awk -v f="${log}" '
    function cmp(a, b,   x, y, n, m, i) {
      n = split(a, x, "."); m = split(b, y, "."); if (m > n) n = m
      for (i = 1; i <= n; i++) if (x[i] + 0 != y[i] + 0) return (x[i] + 0 > y[i] + 0) ? 1 : -1
      return 0
    }
    /^## / {
      v = $2
      if (v !~ /^[0-9]+(\.[0-9]+)*$/) { print f " line " NR ": \"" $0 "\" is not a version heading (## x.y — YYYY-MM-DD)."; exit }
      if (prev != "" && cmp(v, prev) == 0) { print f " has two " v " sections (lines " pline " and " NR "). Give the newer one a new number above the other: a Mac that has " v " would never get it."; exit }
      if (prev != "" && cmp(v, prev) > 0) { print f ": " v " (line " NR ") comes after " prev " (line " pline "), but the newest version goes on top."; exit }
      prev = v; pline = NR
    }' "${log}")
  if [ -n "${problem}" ]; then fail "${problem}"; fi
done

# 2. What changed since this branch left main, and which version each change ships under.
shipped_with() {  # shipped_with <changed file>: "root", a tool id, or nothing (docs, tests, ...)
  local f="$1" id rest c x
  case "${f}" in
    vibe-toolkit|hub/hub.lua|hub/icons/*) echo root; return ;;
    tools/*/*) ;;
    *) return ;;
  esac
  id=${f#tools/}; id=${id%%/*}; rest=${f#tools/${id}/}; c=tools/${id}/tool.conf
  [ -f "${c}" ] || return  # a tool that's gone has no version to check
  case "${rest}" in README.md|NOTES.md|CHANGELOG.md|test/*) return ;; esac
  if [ "$(conf "${c}" kind)" = app ]; then echo "${id}"; return; fi
  case "${rest}" in tool.conf|config.lua) echo "${id}"; return ;; esac
  for x in $(conf "${c}" files); do
    case "${rest}" in "${x}"|"${x}"/*) echo "${id}"; return ;; esac
  done
}
pairs=$( { git diff --name-only --no-renames "${base}" --; git ls-files --others --exclude-standard; } | sort -u |
  while IFS= read -r f; do
    a=$(shipped_with "${f}")
    if [ -n "${a}" ]; then printf '%s %s\n' "${a}" "${f}"; fi
  done)
areas=$(printf '%s\n' "${pairs}" | awk 'NF { print $1 }' | sort -u)

for a in ${areas}; do
  if [ "${a}" = root ]; then log=CHANGELOG.md; name="Vibe Toolkit (the hub and the command)"
  else log=tools/${a}/CHANGELOG.md; name=$(conf "tools/${a}/tool.conf" name); fi
  files=$(printf '%s\n' "${pairs}" | awk -v a="${a}" -v p="tools/${a}/" '
    $1 == a { f = substr($0, length(a) + 2); if (index(f, p) == 1) f = substr(f, length(p) + 1)
              n++; if (n <= 3) s = s (n > 1 ? ", " : "") f }
    END { if (n > 3) s = s " and " n - 3 " more"; print s }')
  new=$( { cat "${log}" 2>/dev/null || true; } | top_version)
  old=$(git show "${MAIN}:${log}" 2>/dev/null | top_version)
  start=$(git show "${base}:${log}" 2>/dev/null | top_version)
  if [ -z "${new}" ]; then fail "${name}: ${files} changed, but ${log} has no version."; continue; fi
  if [ -z "${old}" ]; then ok "${name} ${new} (new: not on main yet)"; continue; fi
  if above "${new}" "${old}"; then ok "${name} ${new} (main has ${old}): ${files}"; continue; fi
  next=$(next_after "${old}")
  if above "${old}" "${start:-0}"; then
    fail "${name}: this branch says ${new}, but main already has ${old} (merged since this branch started). Bring the branch up to date (git merge origin/main), then put this branch's changes in a new ## ${next} section above main's ${old}, not in ${old}: a Mac that already has ${old} would never get them."
  else
    fail "${name}: ${files} changed, but its version is still ${new}. Add a ## ${next} section at the top of ${log} saying what changed: vibe-toolkit update only installs what has a new version."
  fi
done
if [ -z "${areas}" ]; then ok "Nothing that gets installed on a Mac changed since this branch left main, so no version needs to go up."; fi
exit "${status}"
