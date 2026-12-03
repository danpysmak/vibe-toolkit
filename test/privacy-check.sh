#!/bin/bash
# Privacy check. The repo is public: run this before every commit and push (test/run-all.sh
# runs it too). It looks for anything that ties the repo to the owner or their Mac:
#   - home-folder paths, email addresses, workspace IDs and links, device and host names,
#     IP and hardware addresses, screenshots, secrets, text in image metadata
#   - the identity of the computer it runs on (user name, computer name, full name, git email),
#     worked out at run time so this file never contains it
#   - commits that would carry a personal email address
#   - words only the owner knows to look for (real name, other projects, team names), one per
#     line in .context/private/private-words.txt or the file named by PRIVACY_WORDS_FILE.
#     That file is never committed.
#
#   bash test/privacy-check.sh            this checkout: files (tracked and new) and unpushed commits
#   bash test/privacy-check.sh --history  also every commit on every branch, local and on GitHub
#
# It's a safety net, not a proof: read your diff too. See CLAUDE.md → "The repo is public".
set -u
REPO=$(cd "$(dirname "$0")/.." && pwd)
cd "${REPO}" || exit 2
SELF=test/privacy-check.sh

history=no
while [ $# -gt 0 ]; do
  case "$1" in
    --history) history=yes ;;
    -h|--help) sed -n '2,16p' "${SELF}"; exit 0 ;;
    *) echo "Unknown option: $1 (try --help)" >&2; exit 2 ;;
  esac
  shift
done

TMP=$(mktemp -d "${TMPDIR:-/tmp}/privacy-check.XXXXXX") || exit 2
trap 'rm -rf "${TMP}"' EXIT
CORPUS="${TMP}/corpus"   # every line to check, prefixed with where it comes from
FOUND="${TMP}/found"     # <what>\t<where: line>
: > "${FOUND}"
flag() { printf '%s\t%s\n' "$1" "$2" >> "${FOUND}"; }
lower() { printf '%s' "$1" | tr 'A-Z' 'a-z'; }

# The GitHub account the repo lives under is public by definition (it's in the install line).
OWNER=$(git remote get-url origin 2>/dev/null | sed -E 's#^.*github\.com[:/]+([^/]+)/.*$#\1#')
case "${OWNER}" in */*|*:*|*' '*) OWNER="" ;; esac

if [ "${history}" = yes ]; then
  RANGE="--branches --remotes --tags"; scope="every commit on every branch"
else
  RANGE="--branches --not --remotes"; scope="commits not yet pushed"
fi

# ---- What to look at -------------------------------------------------------------------------
{
  git grep --untracked -I -n -e '' -- . ":(exclude)${SELF}" 2>/dev/null
  git ls-files -co --exclude-standard | sed 's#^#(file name) #'
  # shellcheck disable=SC2086
  git log ${RANGE} --no-color --format='@@commit %h%n%B' 2>/dev/null |
    awk '/^@@commit /{c=$2; next} {print "commit " c " (message): " $0}'
  # Lines added by those commits, so something added and later removed is still caught.
  # shellcheck disable=SC2086
  git log ${RANGE} --no-color -p -U0 --format='@@commit %h' -- . ":(exclude)${SELF}" 2>/dev/null |
    awk '/^@@commit /{c=$2; next} /^diff --git /{f=$NF; sub(/^b\//,"",f); next} /^\+\+\+ /{next}
         /^\+/{print "commit " c " " f ": " substr($0,2)}'
} > "${CORPUS}"

# ---- Patterns ----------------------------------------------------------------------------------
# check <what> <ERE> [<ERE of allowed forms>]: allowed forms are blanked out before matching again.
check() {
  grep -E -e "$2" "${CORPUS}" |
    { if [ -n "${3:-}" ]; then sed -E "s#$3#[ok]#g"; else cat; fi; } |
    grep -E -e "$2" | cut -c1-240 |
    while IFS= read -r line; do flag "$1" "${line}"; done
}
check "Home folder path with a user name (write ~ instead)" \
  '(/Users|/home)/[A-Za-z0-9._-]+' '/Users/Shared'
check "Email address" \
  '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}' \
  '[A-Za-z0-9._%+-]+@users\.noreply\.github\.com|noreply@(github|anthropic)\.com|[A-Za-z0-9._%+-]+@example\.(com|org|net)|git@github\.com'
# Two fixed UUIDs are part of Telegram Mic Fix's driver build (BlackHole's and ours).
check "UUID (workspace, session or device ID?)" \
  '[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}' \
  '83B3262B-4112-48A0-93FB-026498D69639|e395c745-4eea-4d94-bb92-46224221047c'
check "Conductor workspace path or link" \
  'remote-workspace-sync/[^ /`]+|[A-Za-z0-9-]+\.conductor\.show|conductor\.build/[A-Za-z0-9_-]+' \
  'remote-workspace-sync/vibe-toolkit'
check "Device or computer name" \
  "[A-Za-z]+('|’)s (MacBook|iMac|Mac mini|Mac Studio|Mac Pro|AirPods|iPhone|iPad|Apple Watch)|[A-Za-z0-9-]+-(MacBook|iMac|Mac-mini|Mac-Studio|Mac-Pro)[A-Za-z0-9-]*"
check "IP address" \
  '(^|[^0-9.])([0-9]{1,3}\.){3}[0-9]{1,3}([^0-9.]|$)' '127\.0\.0\.1|0\.0\.0\.0'
check "Hardware (MAC) address or serial number" \
  '([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}|[Ss]erial( [Nn]umber)?[ :=]+[A-Z0-9]{8,}'
check "Screenshot or photo (look at it; check the file name and metadata)" \
  'Screen ?[Ss]hot [0-9]{4}-|IMG_[0-9]{4}'
check "Secret (token or key)" \
  '(ghp|gho|ghu|ghs|ghr|github_pat)_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9_-]{20,}|AKIA[0-9A-Z]{16}|xox[abprs]-[A-Za-z0-9-]{10,}|-----BEGIN [A-Z ]*PRIVATE KEY-----'

# ---- This computer's identity, and the private word list -----------------------------------------
# ident <what> <string> [word]: case-insensitive; "word" matches whole words only.
ident() {
  [ ${#2} -ge 4 ] || return 0
  case "$(lower "$2")" in root|admin|user|runner|ubuntu|ec2-user|localhost|"$(lower "${OWNER}")") return 0 ;; esac
  if [ "${3:-}" = word ]; then whole=-w; else whole=-i; fi
  grep -i -F "${whole}" -e "$2" "${CORPUS}" | cut -c1-240 |
    while IFS= read -r line; do flag "$1" "${line}"; done
}
allowed_email() {
  case "$(lower "$1")" in
    *@users.noreply.github.com|noreply@github.com|noreply@anthropic.com|*@example.com|*@example.org|*@example.net) return 0 ;;
  esac
  return 1
}
ident "This computer's user name" "$(id -un)" word
ident "This computer's host name" "$(hostname -s 2>/dev/null || hostname)" word
if [ "$(uname)" = Darwin ]; then
  ident "This Mac's name" "$(scutil --get ComputerName 2>/dev/null)"
  ident "This Mac's host name" "$(scutil --get LocalHostName 2>/dev/null)"
  full=$(id -F 2>/dev/null)
  ident "Your full name" "${full}"
  for part in ${full}; do ident "Your name" "${part}" word; done
fi
email=$(git config user.email 2>/dev/null)
if [ -n "${email}" ] && ! allowed_email "${email}"; then
  flag "Git identity" "your next commit would carry ${email}; use the GitHub noreply address (CLAUDE.md → Git)"
  ident "Your email address" "${email}"
  ident "Your email address" "${email%%@*}"
fi
ident "Your git name" "$(git config user.name 2>/dev/null)" word

WORDS=${PRIVACY_WORDS_FILE:-.context/private/private-words.txt}
if [ -f "${WORDS}" ]; then
  while IFS= read -r w || [ -n "${w}" ]; do
    case "${w}" in ''|'#'*) continue ;; esac
    ident "A private word (${WORDS})" "${w}"
  done < "${WORDS}"
  words="and the private words in ${WORDS}"
else
  words="(no private word list at ${WORDS}, so only generic checks ran)"
fi

# ---- Commit emails -------------------------------------------------------------------------------
# shellcheck disable=SC2086
git log ${RANGE} --format='%h %ae %ce' 2>/dev/null | while read -r h a c; do
  allowed_email "${a}" || flag "Commit by a personal email address" "commit ${h}: author ${a}"
  allowed_email "${c}" || flag "Commit by a personal email address" "commit ${h}: committer ${c}"
done

# ---- Image metadata ------------------------------------------------------------------------------
git ls-files -co --exclude-standard | grep -i -E '\.(png|jpe?g|heic|heif|tiff?|gif|webp)$' > "${TMP}/images"
if [ -s "${TMP}/images" ]; then
  if command -v perl >/dev/null 2>&1; then
    tr '\n' '\0' < "${TMP}/images" | xargs -0 perl -e '
      for my $f (@ARGV) {
        open(my $fh, "<:raw", $f) or next; local $/; my $d = <$fh>; close $fh;
        my @text;
        if (substr($d, 0, 8) eq "\x89PNG\r\n\x1a\n") {
          my $i = 8;
          while ($i + 8 <= length $d) {
            my ($n, $t) = unpack("N a4", substr($d, $i, 8));
            my $body = substr($d, $i + 8, $n);
            if ($t =~ /^(tEXt|iTXt|zTXt)$/) { (my $k = $body) =~ s/\0.*//s; push @text, "$t $k"; }
            if ($t eq "eXIf") { push @text, grep { length >= 4 } ($body =~ /([\x20-\x7e]{4,})/g); }
            last if $t eq "IEND";
            $i += 12 + $n;
          }
        } elsif ($d =~ /Exif\0\0(.{0,4000})/s) {
          push @text, "EXIF", ($1 =~ /([\x20-\x7e]{4,})/g);
        }
        print "$f: " . join(", ", @text[0 .. ($#text < 5 ? $#text : 5)]) . "\n" if @text;
      }' > "${TMP}/meta"
    while IFS= read -r line; do flag "Image with text in its metadata (strip it, or check it's harmless)" "${line}"; done < "${TMP}/meta"
  else
    echo "(perl not found: image metadata not checked)"
  fi
fi

# ---- New binary files: not checkable here, so list them for a human look ---------------------------
review=""
if [ "${history}" = no ]; then
  # shellcheck disable=SC2086
  review=$({ git ls-files -o --exclude-standard
             git log ${RANGE} --format= --name-only --diff-filter=AM 2>/dev/null; } |
           sort -u | while IFS= read -r f; do
             [ -s "${f}" ] && ! grep -I -q . "${f}" 2>/dev/null && echo "    ${f}"
           done)
fi

# ---- Report --------------------------------------------------------------------------------------
echo "Privacy check: files in this checkout, ${scope}, git identity, image metadata, this computer's"
echo "identity ${words}."
if [ -n "${review}" ]; then
  echo "Look at or listen to these new binary files yourself before pushing (no automatic check):"
  echo "${review}"
fi
n=$(sort -u "${FOUND}" | wc -l | tr -d ' ')
if [ "${n}" = 0 ]; then
  echo "✓ Nothing personal found."
  exit 0
fi
sort -u "${FOUND}" | awk -F'\t' '$1 != last { last = $1; print "✗ " $1 } { sub(/^[^\t]*\t/, ""); gsub(/\t/, " "); print "    " $0 }'
echo "✗ ${n} finding(s). Remove them before pushing. If one is really fine, add it to the allowed"
echo "  forms in ${SELF} with a comment saying why."
exit 1
