#!/usr/bin/env bash
# The facts a release is cut from, read off git and the docs, so the ship
# workflow (.github/workflows/ship.yml), the /ship skill and the commit hook
# all ask the same questions and get the same answers. docs/release.md §3.
#
#   scripts/ship.sh lint <rev-range>    every commit subject in the range has a type
#   scripts/ship.sh lint-message <file> one commit message (the commit-msg hook)
#   scripts/ship.sh last-tag [<rev>]    the newest v* tag reachable from <rev>
#   scripts/ship.sh version [<rev>]     the next version, from the commit types
#   scripts/ship.sh deploy [<rev>]      what cloud work the commits since the tag owe
#   scripts/ship.sh notes <version>     that version's row in docs/release.md §3d
#   scripts/ship.sh docs-ready <version> the docs say the version shipped
#
# <rev> defaults to HEAD. Every command prints its answer on stdout and its
# reasons on stderr, and exits non-zero when it cannot answer.
set -euo pipefail

# The types a subject may start with. `feat` is a minor bump; `!` after the
# type or scope, or a BREAKING CHANGE footer, is a breaking one; everything
# else is a patch.
TYPES='feat|fix|docs|test|chore|refactor|perf|build|ci|style|revert'
SUBJECT_RE="^(${TYPES})(\\([^()]+\\))?!?: [^ ]"

die() { echo "ship: $*" >&2; exit 1; }

root="$(git rev-parse --show-toplevel)"
cd "$root"

subject_ok() {
  # A subject git writes on its own is not ours to judge.
  case "$1" in
    "Merge "* | "Revert \""*) return 0 ;;
  esac
  [[ "$1" =~ $SUBJECT_RE ]]
}

cmd_lint() {
  local range="${1:?usage: ship.sh lint <rev-range>}"
  local bad=0 sha subject
  while IFS=$'\t' read -r sha subject; do
    [ -z "$sha" ] && continue
    if ! subject_ok "$subject"; then
      echo "  ${sha:0:8} $subject" >&2
      bad=$((bad + 1))
    fi
  done < <(git log --no-merges --format=$'%H\t%s' "$range")
  if [ "$bad" -gt 0 ]; then
    echo "ship: $bad commit subject(s) above have no type." >&2
    echo "  Write them as 'type(scope): what changed', type one of: ${TYPES//|/ }." >&2
    echo "  The release bump is read off these: feat is minor, ! is breaking, the rest patch." >&2
    return 1
  fi
  echo "ok"
}

cmd_lint_message() {
  local file="${1:?usage: ship.sh lint-message <file>}"
  local subject
  # The first line that is not a comment: git strips those itself.
  subject="$(grep -v '^#' "$file" | head -n1)"
  if subject_ok "$subject"; then return 0; fi
  # fixup!/squash! are rewritten away by an autosquash before they land.
  case "$subject" in "fixup! "* | "squash! "* | "amend! "*) return 0 ;; esac
  echo "commit-msg: the subject has no type: $subject" >&2
  echo "  Write it as 'type(scope): what changed', type one of: ${TYPES//|/ }." >&2
  echo "  feat is a minor bump, a ! after the type is breaking, the rest are patches." >&2
  return 1
}

cmd_last_tag() {
  local rev="${1:-HEAD}"
  git describe --tags --abbrev=0 --match 'v[0-9]*.[0-9]*.[0-9]*' "$rev" 2> /dev/null \
    || die "no v* tag behind $rev (in CI, check out with fetch-depth: 0 and tags)"
}

cmd_version() {
  local rev="${1:-HEAD}" last major minor patch
  last="$(cmd_last_tag "$rev")"
  [[ "$last" =~ ^v([0-9]+)\.([0-9]+)\.([0-9]+)$ ]] || die "the last tag $last is not vX.Y.Z"
  major="${BASH_REMATCH[1]}" minor="${BASH_REMATCH[2]}" patch="${BASH_REMATCH[3]}"

  local subjects bodies
  subjects="$(git log --no-merges --format=%s "$last..$rev")"
  [ -n "$subjects" ] || die "nothing since $last: there is no release to cut"
  bodies="$(git log --no-merges --format=%b "$last..$rev")"

  local bump=patch why
  if grep -qE "^(${TYPES})(\\([^()]+\\))?!: " <<< "$subjects" \
    || grep -qE '^BREAKING[ -]CHANGE: ' <<< "$bodies"; then
    bump=breaking
  elif grep -qE '^feat(\([^()]+\))?: ' <<< "$subjects"; then
    bump=minor
  fi

  case "$bump" in
    breaking)
      # Before 1.0 a breaking change is a minor bump, as semver allows; the
      # workflow says so out loud on the run.
      if [ "$major" -eq 0 ]; then
        minor=$((minor + 1)) patch=0
        why="a breaking change, before 1.0: minor"
      else
        major=$((major + 1)) minor=0 patch=0
        why="a breaking change: major"
      fi
      ;;
    minor) minor=$((minor + 1)) patch=0 why="a feat: minor" ;;
    patch) patch=$((patch + 1)) why="no feat: patch" ;;
  esac
  {
    echo "since $last ($(wc -l <<< "$subjects" | tr -d ' ') commits) — $why"
    sed -E 's/^([a-z]+)(\([^()]+\))?(!)?: .*/\1\3/' <<< "$subjects" | sort | uniq -c | sort -rn | sed 's/^/  /'
  } >&2
  echo "v${major}.${minor}.${patch}"
}

# What the commits since the last tag owe the cloud, by the paths they touch
# (docs/release.md, "What syncs how"): `deploy` for migrations, edge
# functions, the sync streams or the share Worker; `reseed` for the template
# vocabulary. One word per line; nothing when the release is app-only.
cmd_deploy() {
  local rev="${1:-HEAD}" last files
  last="$(cmd_last_tag "$rev")"
  files="$(git diff --name-only "$last" "$rev")"
  if grep -qE '^(supabase/migrations/|supabase/functions/|docker/powersync-cloud\.streams\.yaml$|cloudflare/share-worker/|PRIVACY\.md$)' <<< "$files"; then
    echo deploy
  fi
  if grep -qE '^(supabase/seed/|supabase/seed_vocab\.sql$|supabase/seed_usda(_index)?\.sql$)' <<< "$files"; then
    echo reseed
  fi
}

# The version's row in docs/release.md §3d, as the release's notes: its What
# cell, which is the changelog this repo already keeps. The row is
# | Tag | Date | What | Runs |, and What never holds " | ".
cmd_notes() {
  local version="${1:?usage: ship.sh notes <version>}" row
  row="$(grep -F -m1 "| \`$version\` |" docs/release.md || true)"
  [ -n "$row" ] || die "docs/release.md §3d has no row for \`$version\`"
  awk -F' [|] ' '{ print $3 }' <<< "$row"
}

# The release notes the app shows after an update, one entry per tag.
RELEASE_NOTES=app/lib/features/tour/domain/release_notes.dart

# The docs say the version shipped: its §3d row exists, a minor release has
# decided on a tour, and the roadmap's "On main, not yet tagged" says Nothing
# (its rows have moved to Shipped).
cmd_docs_ready() {
  local version="${1:?usage: ship.sh docs-ready <version>}" pending
  cmd_notes "$version" > /dev/null
  # A minor (any feat) answers on purpose: a release note for its tag, or
  # `no tour` in its §3d row. A patch is never asked.
  if [[ "$version" =~ \.0$ ]] \
    && ! grep -qF "'$version'" "$RELEASE_NOTES" 2> /dev/null \
    && ! grep -F -m1 "| \`$version\` |" docs/release.md | grep -qF 'no tour'; then
    die "$version is a feature release with no tour decision: add its note to $RELEASE_NOTES (a new screen, a new door, or something moved or hidden), or write \`no tour\` in its docs/release.md §3d row"
  fi
  pending="$(awk '/^## On main, not yet tagged/ { on = 1; next } /^## / { on = 0 } on && NF' docs/exec-plans/roadmap.md)"
  if [ "$pending" != "Nothing." ]; then
    echo "$pending" >&2
    die "the roadmap's \"On main, not yet tagged\" still lists the above: move it to Shipped with \`$version\`"
  fi
  echo "ok"
}

case "${1:-}" in
  lint) shift; cmd_lint "$@" ;;
  lint-message) shift; cmd_lint_message "$@" ;;
  last-tag) shift; cmd_last_tag "$@" ;;
  version) shift; cmd_version "$@" ;;
  deploy) shift; cmd_deploy "$@" ;;
  notes) shift; cmd_notes "$@" ;;
  docs-ready) shift; cmd_docs_ready "$@" ;;
  *) sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2 ;;
esac
