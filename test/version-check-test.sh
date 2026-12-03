#!/bin/bash
# Tests test/version-check.sh on throwaway repos: a bare "origin" stands in for GitHub, clone a
# for this workspace, and changes pushed straight to origin's main for another workspace's PR
# being merged. Run: bash test/version-check-test.sh
set -u
REPO=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "${T}"' EXIT
W="${T}/a"
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1  # your own git settings don't matter
pass=0; failed=0

put() { mkdir -p "$(dirname "$1")"; printf '%b' "$2" > "$1"; }  # put <path> <content>
bump() {  # bump <CHANGELOG.md> <version> <bullet>: a new section on top, as a release adds it
  awk -v v="$2" -v b="$3" '!done && /^## / { print "## " v " — 2026-12-04"; print "- " b; print ""; done = 1 } { print }' "$1" > "$1.new" && mv "$1.new" "$1"
}
in_a() { ( cd "${W}" && eval "$1" ); }  # in_a '<commands>': a change in this workspace
commit() { git -C "${W}" add -A && git -C "${W}" commit -q -m "$1"; }
merged_elsewhere() {  # merged_elsewhere '<commands>': another workspace's PR, merged into main
  git clone -q "${T}/origin.git" "${T}/b"
  ( cd "${T}/b" && eval "$1" && git add -A && git commit -q -m other && git push -q origin main )
  rm -rf "${T}/b"
}
expect() {  # expect "<what>" <exit code> "<text the output has>"
  local out code
  out=$(bash "${W}/test/version-check.sh" 2>&1); code=$?
  if [ "${code}" = "$2" ] && printf '%s\n' "${out}" | grep -qF -- "$3"; then
    echo "ok: $1"; pass=$((pass + 1))
  else
    echo "FAIL: $1 (exit ${code}; wanted $2 and: $3)"; printf '%s\n' "${out}" | sed 's/^/    /'; failed=$((failed + 1))
  fi
}

# main as it is on GitHub: Vibe Toolkit 1.0, a Hammerspoon tool (Nag 1.7), an app tool (Mic Fix
# 1.9). Then this workspace: a clone of it, on a branch.
fresh() {
  local s="${T}/seed"
  rm -rf "${T:?}"/*
  git init -q --bare -b main "${T}/origin.git"
  git init -q -b main "${s}"
  ( cd "${s}"
    put .gitignore 'tools/*/share/\n'
    put CHANGELOG.md '# Changelog\n\n## 1.0 — 2026-12-01\n- First.\n'
    put vibe-toolkit '#!/bin/bash\n'
    put hub/hub.lua 'local VERSION = "__VERSION__"\n'
    put hub/icons/on.png 'png\n'
    put hub/NOTES.md 'Notes.\n'
    put hub/test/test.lua '-- test\n'
    put README.md 'Readme.\n'
    put tools/nag/tool.conf 'name=Nag\nkind=hammerspoon\nfiles=nag.lua icons sounds\n'
    put tools/nag/nag.lua 'return {}\n'
    put tools/nag/config.lua 'return {}\n'
    put tools/nag/icons/on.png 'png\n'
    put tools/nag/sounds/boing.mp3 'mp3\n'
    put tools/nag/make_sounds.py 'print()\n'
    put tools/nag/README.md 'Readme.\n'
    put tools/nag/NOTES.md 'Notes.\n'
    put tools/nag/test/test.lua '-- test\n'
    put tools/nag/CHANGELOG.md '# Changelog\n\n## 1.7 — 2026-12-03\n- Seven.\n\n## 1.6 — 2026-12-02\n- Six.\n'
    put tools/mic/tool.conf 'name=Mic Fix\nkind=app\nfiles=icons\n'
    put tools/mic/src/main.swift '// app\n'
    put tools/mic/install.sh '#!/bin/bash\n'
    put tools/mic/icons/on.png 'png\n'
    put tools/mic/README.md 'Readme.\n'
    put tools/mic/CHANGELOG.md '# Changelog\n\n## 1.9 — 2026-12-03\n- Nine.\n'
    mkdir -p test; cp "${REPO}/test/version-check.sh" test/
    git add -A && git commit -q -m seed && git push -q "${T}/origin.git" main )
  git clone -q "${T}/origin.git" "${W}"
  git -C "${W}" switch -q -c work
}

echo "-- nothing that ships"
fresh
expect "nothing changed" 0 "Nothing that gets installed on a Mac changed"
in_a 'put README.md "New.\n"; put BACKLOG.md "Todo.\n"; put hub/NOTES.md "More.\n"; put tools/nag/README.md "New.\n"
      put tools/nag/NOTES.md "More.\n"; put tools/nag/test/test.lua "-- more\n"; put tools/nag/make_sounds.py "print(1)\n"
      put tools/mic/README.md "New.\n"; put tools/mic/share/app.zip "built\n"'
expect "docs, tests, a script that isn't installed and an ignored build need no version" 0 "Nothing that gets installed on a Mac changed"

echo "-- a Hammerspoon tool"
fresh
in_a 'put tools/nag/nag.lua "return { a = 1 }\n"'
expect "an uncommitted change to the tool needs a version" 1 "✗ Nag: nag.lua changed, but its version is still 1.7. Add a ## 1.8 section at the top of tools/nag/CHANGELOG.md"
commit "nag"
expect "so does a committed one" 1 "Nag: nag.lua changed, but its version is still 1.7"
in_a 'bump tools/nag/CHANGELOG.md 1.8 "Better."'
expect "1.8 is enough" 0 "✓ Nag 1.8 (main has 1.7): nag.lua"
fresh
in_a 'put tools/nag/icons/new.png "png\n"'
expect "a new file in a folder that files= lists (not yet added to git)" 1 "Nag: icons/new.png changed"
fresh
in_a 'put tools/nag/config.lua "return { x = 1 }\n"'
expect "config.lua ships" 1 "Nag: config.lua changed"
fresh
in_a 'put tools/nag/tool.conf "name=Nag\nkind=hammerspoon\nfiles=nag.lua icons sounds\nicon=x\n"; rm tools/nag/sounds/boing.mp3
      put tools/nag/sounds/a.mp3 "a\n"; put tools/nag/sounds/b.mp3 "b\n"; put tools/nag/nag.lua "x\n"'
expect "a long list is cut short" 1 "Nag: nag.lua, sounds/a.mp3, sounds/b.mp3 and 2 more changed"

echo "-- an app tool"
fresh
in_a 'put tools/mic/src/main.swift "// better\n"; put tools/mic/install.sh "#!/bin/bash\n# more\n"'
expect "its source and installer ship" 1 "Mic Fix: install.sh, src/main.swift changed, but its version is still 1.9. Add a ## 1.10 section"
in_a 'bump tools/mic/CHANGELOG.md 1.10 "Better."'
expect "1.10 is above 1.9" 0 "✓ Mic Fix 1.10 (main has 1.9)"
fresh
in_a 'rm -r tools/mic'
expect "a removed tool has no version to check" 0 "Nothing that gets installed"

echo "-- the hub and the command"
fresh
in_a 'put hub/hub.lua "-- better\n"; put vibe-toolkit "#!/bin/bash\n# better\n"'
expect "they share the root CHANGELOG's version" 1 "✗ Vibe Toolkit (the hub and the command): hub/hub.lua, vibe-toolkit changed, but its version is still 1.0. Add a ## 1.1 section at the top of CHANGELOG.md"
in_a 'bump CHANGELOG.md 1.1 "Better."'
expect "1.1 is enough" 0 "✓ Vibe Toolkit (the hub and the command) 1.1 (main has 1.0)"
fresh
in_a 'put hub/icons/on.png "new\n"'
expect "so do the hub's icons" 1 "hub/icons/on.png changed"

echo "-- a new tool"
fresh
in_a 'put tools/new/tool.conf "name=New\nkind=hammerspoon\nfiles=new.lua\n"; put tools/new/new.lua "return {}\n"
      put tools/new/CHANGELOG.md "# Changelog\n\n## 0.1 — 2026-12-04\n- First version.\n"'
expect "can have any version" 0 "✓ New 0.1 (new: not on main yet)"

echo "-- two workspaces"
fresh
in_a 'put tools/nag/nag.lua "-- A\n"; bump tools/nag/CHANGELOG.md 1.8 "A."'; commit "A"
merged_elsewhere 'put tools/mic/src/main.swift "// B\n"; bump tools/mic/CHANGELOG.md 1.10 "B."'
expect "different tools don't clash" 0 "✓ Nag 1.8 (main has 1.7)"
fresh
in_a 'put tools/nag/nag.lua "-- A\n"'; commit "A"
merged_elsewhere 'put tools/nag/config.lua "-- B\n"; bump tools/nag/CHANGELOG.md 1.8 "B."'
expect "main moved on while this branch had no version yet" 1 "Nag: this branch says 1.7, but main already has 1.8 (merged since this branch started). Bring the branch up to date (git merge origin/main), then put this branch's changes in a new ## 1.9 section"
fresh
in_a 'put tools/nag/nag.lua "-- A\n"; bump tools/nag/CHANGELOG.md 1.8 "A."'; commit "A"
merged_elsewhere 'put tools/nag/config.lua "-- B\n"; bump tools/nag/CHANGELOG.md 1.8 "B."'
expect "both took 1.8: caught before the merge" 1 "Nag: this branch says 1.8, but main already has 1.8"
git -C "${W}" branch -q before
resolve() {  # resolve <CHANGELOG content>: merge main in, fixing the conflict like that
  git -C "${W}" reset -q --hard before
  git -C "${W}" merge -q origin/main >/dev/null 2>&1
  if ! git -C "${W}" diff --name-only --diff-filter=U | grep -qx tools/nag/CHANGELOG.md; then
    echo "FAIL: merging main should conflict in tools/nag/CHANGELOG.md"; failed=$((failed + 1))
  fi
  put "${W}/tools/nag/CHANGELOG.md" "$1"
  git -C "${W}" add -A && git -C "${W}" commit -q --no-edit
}
resolve '# Changelog\n\n## 1.8 — 2026-12-04\n- B.\n- A.\n\n## 1.7 — 2026-12-03\n- Seven.\n\n## 1.6 — 2026-12-02\n- Six.\n'
expect "both changes put in main's 1.8" 1 "Nag: nag.lua changed, but its version is still 1.8. Add a ## 1.9 section"
resolve '# Changelog\n\n## 1.8 — 2026-12-04\n- A.\n\n## 1.8 — 2026-12-04\n- B.\n\n## 1.7 — 2026-12-03\n- Seven.\n\n## 1.6 — 2026-12-02\n- Six.\n'
expect "both 1.8 sections kept" 1 "✗ tools/nag/CHANGELOG.md has two 1.8 sections (lines 3 and 6)"
resolve '# Changelog\n\n## 1.9 — 2026-12-04\n- A.\n\n## 1.8 — 2026-12-04\n- B.\n\n## 1.7 — 2026-12-03\n- Seven.\n\n## 1.6 — 2026-12-02\n- Six.\n'
expect "renumbered to 1.9, above main's 1.8" 0 "✓ Nag 1.9 (main has 1.8): nag.lua"

echo "-- CHANGELOG headings"
fresh
in_a 'put tools/nag/CHANGELOG.md "# Changelog\n\n## 1.6 — 2026-12-02\n- Six.\n\n## 1.7 — 2026-12-03\n- Seven.\n"'
expect "out of order" 1 "✗ tools/nag/CHANGELOG.md: 1.7 (line 6) comes after 1.6 (line 3), but the newest version goes on top."
fresh
in_a 'put CHANGELOG.md "# Changelog\n\n## Unreleased\n- Soon.\n\n## 1.0 — 2026-12-01\n- First.\n"'
expect "not a version" 1 "✗ CHANGELOG.md line 3: \"## Unreleased\" is not a version heading"

echo "-- nothing to compare with"
fresh
git -C "${W}" remote remove origin
expect "no origin/main" 0 "There's no origin/main to compare with: skipped."
fresh
rm -rf "${W}/.git"
expect "not a git clone (an unzipped share)" 0 "Not a git clone"

echo
echo "${pass} passed, ${failed} failed"
[ "${failed}" = 0 ]
