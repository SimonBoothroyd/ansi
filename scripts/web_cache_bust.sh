#!/usr/bin/env bash
# Puts the release in the web build's script addresses, so a reload onto a
# new release cannot run a cached main.dart.js.
#
# GitHub Pages serves every file for ten minutes (max-age=600) and Flutter
# names main.dart.js the same in every release. The app reloads onto a new
# release at `?v=<release>` (features/release), which brings a fresh
# index.html; this makes that index.html ask for flutter_bootstrap.js?v=, and
# the bootstrap for main.dart.js?v=, which no cache holds yet.
#
# Fails when either address is not rewritten: a Flutter that changes the
# line is a red build, not a silently stale one.
#
# Usage: scripts/web_cache_bust.sh <build/web dir> <release>
# Run by release.yml's web job; tested by scripts/tests/web_cache_bust_test.sh.
set -euo pipefail

dir=${1:?usage: web_cache_bust.sh <build/web dir> <release>}
release=${2:?usage: web_cache_bust.sh <build/web dir> <release>}
case $release in
  *[!0-9A-Za-z.+-]*) echo "web_cache_bust: not a release: $release" >&2; exit 1 ;;
esac

index=$dir/index.html
bootstrap=$dir/flutter_bootstrap.js
for f in "$index" "$bootstrap"; do
  [ -f "$f" ] || { echo "web_cache_bust: $f is missing" >&2; exit 1; }
done

# Portable in-place edit (GNU and BSD sed differ on -i).
rewrite() {
  local file=$1 from=$2 to=$3
  local tmp
  tmp=$(mktemp)
  sed "s#$from#$to#g" "$file" > "$tmp"
  mv "$tmp" "$file"
}

rewrite "$index" 'src="flutter_bootstrap.js"' "src=\"flutter_bootstrap.js?v=$release\""
rewrite "$bootstrap" '"mainJsPath":"main.dart.js"' "\"mainJsPath\":\"main.dart.js?v=$release\""

ok=1
grep -qF "src=\"flutter_bootstrap.js?v=$release\"" "$index" ||
  { echo "web_cache_bust: index.html does not load flutter_bootstrap.js?v=$release" >&2; ok=0; }
grep -qF "\"mainJsPath\":\"main.dart.js?v=$release\"" "$bootstrap" ||
  { echo "web_cache_bust: flutter_bootstrap.js does not name main.dart.js?v=$release" >&2; ok=0; }
[ $ok = 1 ] || exit 1
echo "web_cache_bust: index.html → flutter_bootstrap.js?v=$release → main.dart.js?v=$release"
