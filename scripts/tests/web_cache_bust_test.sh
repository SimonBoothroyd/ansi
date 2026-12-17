#!/usr/bin/env bash
# Fixtures for scripts/web_cache_bust.sh — the web build's script addresses.
#
# The fixtures are the two lines the real build writes (app/web/index.html's
# script tag; flutter_bootstrap.js's buildConfig), so this needs no Flutter.
#
# Run: ./scripts/tests/web_cache_bust_test.sh   (also `make scripts-test`)
set -uo pipefail
cd "$(dirname "$0")/../.."

SCRIPT=$PWD/scripts/web_cache_bust.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
pass=0
fail=0

check() {
  local name=$1
  shift
  if "$@"; then pass=$((pass + 1)); else echo "FAIL: $name"; fail=$((fail + 1)); fi
}

build() {
  rm -rf "$tmp/web" && mkdir -p "$tmp/web"
  printf '<body>\n  <script src="flutter_bootstrap.js" async></script>\n</body>\n' > "$tmp/web/index.html"
  printf '_flutter.buildConfig = {"engineRevision":"x","builds":[{"compileTarget":"dart2js","renderer":"canvaskit","mainJsPath":"main.dart.js"},{}]};\n' > "$tmp/web/flutter_bootstrap.js"
}

# The release lands in both addresses.
build
check "rewrites" "$SCRIPT" "$tmp/web" 0.48.0 >/dev/null
check "index names the bootstrap" grep -qF 'src="flutter_bootstrap.js?v=0.48.0"' "$tmp/web/index.html"
check "bootstrap names main" grep -qF '"mainJsPath":"main.dart.js?v=0.48.0"' "$tmp/web/flutter_bootstrap.js"

# A Flutter that writes the bootstrap differently fails the build.
build
printf '_flutter.buildConfig = {"builds":[{"mainJsPath": "main.dart.js"}]};\n' > "$tmp/web/flutter_bootstrap.js"
check "an unmatched bootstrap fails" bash -c "! '$SCRIPT' '$tmp/web' 0.48.0 2>/dev/null"

# No release, or a strange one, fails.
build
check "no release fails" bash -c "! '$SCRIPT' '$tmp/web' '' 2>/dev/null"
check "a strange release fails" bash -c "! '$SCRIPT' '$tmp/web' '0.48#x' 2>/dev/null"

echo "web_cache_bust: $pass passed, $fail failed"
[ "$fail" = 0 ]
