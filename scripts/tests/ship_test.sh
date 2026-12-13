#!/usr/bin/env bash
# Fixtures for scripts/ship.sh — the facts a release is cut from.
#
# Each case builds a throwaway git repository with the commits and docs it
# needs, so this never touches this checkout, a network or GitHub.
#
# Run: ./scripts/tests/ship_test.sh   (also `make scripts-test`)
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1

SHIP=$PWD/scripts/ship.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
pass=0
fail=0

check() { # name expected actual
  if [ "$2" = "$3" ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL %s\n  want: %s\n  got:  %s\n' "$1" "$2" "$3"
  fi
}

# A fresh repository at $tmp/$1, tagged v$2 on its first commit.
repo() {
  local dir=$tmp/$1
  rm -rf "$dir" && mkdir -p "$dir" && cd "$dir" || exit 1
  git init -q -b main
  git config user.email t@example.com
  git config user.name t
  git commit -q --allow-empty -m "chore: start"
  git tag "v$2"
}

# commit <subject> [<path> [<body>]]: a commit touching <path> (default a.txt).
commit() {
  local path=${2:-a.txt}
  mkdir -p "$(dirname "$path")"
  echo "$RANDOM" >> "$path"
  git add "$path"
  if [ -n "${3:-}" ]; then
    git commit -q -m "$1" -m "$3"
  else
    git commit -q -m "$1"
  fi
}

version() { "$SHIP" version 2> /dev/null || echo "error"; }

# --- the next version ---------------------------------------------------------

repo patch 0.42.0
commit "fix(cook): a part batch in portions"
commit "docs: the roadmap"
commit "test(sim): the week smoke"
check "fixes, docs and tests are a patch" "v0.42.1" "$(version)"

repo minor 0.42.1
commit "fix(cook): one"
commit "feat(import): two"
check "a feat is a minor, and resets the patch" "v0.43.0" "$(version)"

repo bang 0.42.1
commit "feat(sync)!: a new wire format"
check "a ! before 1.0 is a minor" "v0.43.0" "$(version)"

repo footer 0.42.1
commit "fix(sync): the wire format" a.txt "BREAKING CHANGE: v0.41 phones cannot read it"
check "a BREAKING CHANGE footer counts as a !" "v0.43.0" "$(version)"

repo major 1.4.2
commit "fix(api)!: rename the field"
check "a ! from 1.0 on is a major" "v2.0.0" "$(version)"

repo empty 0.42.0
check "nothing since the tag is no release" "error" "$(version)"

repo latest 0.40.0
commit "feat: one"
git tag v0.41.0
commit "fix: two"
check "the bump is counted from the newest tag" "v0.41.1" "$(version)"
check "last-tag names it" "v0.41.0" "$("$SHIP" last-tag)"

# --- commit subjects ------------------------------------------------------------

repo lint 0.1.0
commit "fix(cook): typed"
commit "chore(deps): typed too"
check "typed subjects pass" "ok" "$("$SHIP" lint v0.1.0..HEAD 2> /dev/null)"
commit "Fix the thing"
check "an untyped subject fails" "1" "$("$SHIP" lint v0.1.0..HEAD > /dev/null 2>&1; echo $?)"
check "and is named" "1" "$("$SHIP" lint v0.1.0..HEAD 2>&1 | grep -c 'Fix the thing')"

msg=$tmp/msg
lint_msg() { printf '%s\n' "$@" > "$msg"; "$SHIP" lint-message "$msg" > /dev/null 2>&1; echo $?; }
check "a typed message" "0" "$(lint_msg "feat(week): plan a meal" "" "Body.")"
check "a typed message under git's comments" "0" "$(lint_msg "# Please enter" "fix: x")"
check "a fixup is let through" "0" "$(lint_msg "fixup! fix: x")"
check "git's own revert subject" "0" "$(lint_msg 'Revert "fix: x"')"
check "an untyped message" "1" "$(lint_msg "update stuff")"
check "an unknown type" "1" "$(lint_msg "feature: x")"
check "no space after the colon" "1" "$(lint_msg "fix:x")"

# --- what the release owes the cloud ------------------------------------------

deploy() { "$SHIP" deploy 2> /dev/null | tr '\n' ' ' | sed 's/ $//'; }

repo app-only 0.1.0
commit "fix(cook): app" app/lib/a.dart
check "an app-only release owes nothing" "" "$(deploy)"

repo migration 0.1.0
commit "feat(db): column" supabase/migrations/0099_x.sql
check "a migration owes a deploy" "deploy" "$(deploy)"

repo function 0.1.0
commit "fix(import): prompt" supabase/functions/import-recipe/index.ts
check "an edge function owes a deploy" "deploy" "$(deploy)"

repo streams 0.1.0
commit "fix(sync): stream" docker/powersync-cloud.streams.yaml
check "the sync streams owe a deploy" "deploy" "$(deploy)"

repo seed 0.1.0
commit "chore(seed): vocab" supabase/seed/snapshot.jsonl
check "the seed owes a reseed and no deploy" "reseed" "$(deploy)"

repo both 0.1.0
commit "feat(import): x" supabase/functions/ask/index.ts
commit "chore(seed): y" supabase/seed_vocab.sql
check "both, deploy first" "deploy reseed" "$(deploy)"

# --- the docs say it shipped ----------------------------------------------------

repo docs 0.1.0
mkdir -p docs/exec-plans
cat > docs/release.md << 'EOF'
| Tag | Date | What | Runs |
|-----|------|------|------|
| `v0.1.0` | 2026-09-01 | The first | — |
| `v0.1.1` | 2026-09-02 | Cook says portions; `×2` stays | release 123 |
EOF
cat > docs/exec-plans/roadmap.md << 'EOF'
# Roadmap

## On main, not yet tagged

- **Cook says portions.**

## Shipped
EOF
# shellcheck disable=SC2016 # the backticks are the cell's own
check "the notes are the What cell" 'Cook says portions; `×2` stays' "$("$SHIP" notes v0.1.1 2> /dev/null)"
check "no row is an error" "1" "$("$SHIP" notes v0.1.2 > /dev/null 2>&1; echo $?)"
check "a roadmap still listing work is not ready" "1" "$("$SHIP" docs-ready v0.1.1 > /dev/null 2>&1; echo $?)"
# -i.bak: BSD sed (macOS) reads a bare -i's next word as the suffix.
sed -i.bak 's/^- \*\*Cook says portions.\*\*$/Nothing./' docs/exec-plans/roadmap.md && rm docs/exec-plans/roadmap.md.bak
check "the row and Nothing. are ready" "ok" "$("$SHIP" docs-ready v0.1.1 2> /dev/null)"
check "but not for a version with no row" "1" "$("$SHIP" docs-ready v0.1.2 > /dev/null 2>&1; echo $?)"

# --- a feature release decides on a tour ----------------------------------------

echo '| `v0.2.0` | 2026-09-03 | Homes | — |' >> docs/release.md
check "a minor with no note and no answer is not ready" "1" "$("$SHIP" docs-ready v0.2.0 > /dev/null 2>&1; echo $?)"
check "and says why" "1" "$("$SHIP" docs-ready v0.2.0 2>&1 | grep -c 'no tour decision')"
mkdir -p app/lib/features/tour/domain
echo "  ReleaseNote(id: 'v0.2.0', title: 'Homes', bullets: [])," > app/lib/features/tour/domain/release_notes.dart
check "a minor with its release note is ready" "ok" "$("$SHIP" docs-ready v0.2.0 2> /dev/null)"
rm app/lib/features/tour/domain/release_notes.dart
echo '| `v0.3.0` | 2026-09-04 | Faster sync; no tour | — |' >> docs/release.md
check "a minor whose row says no tour is ready" "ok" "$("$SHIP" docs-ready v0.3.0 2> /dev/null)"
echo '| `v0.3.1` | 2026-09-05 | A fix | — |' >> docs/release.md
check "a patch is never asked" "ok" "$("$SHIP" docs-ready v0.3.1 2> /dev/null)"

echo "ship.sh: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
