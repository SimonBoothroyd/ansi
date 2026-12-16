#!/usr/bin/env bash
# Runs a smoke command with the screenshot receiver up beside it:
#
#   scripts/with_shot_sink.sh <dir> flutter test integration_test/feast_test.dart …
#
# Starts app/tool/shot_sink.dart writing to <dir>, waits until it listens,
# then runs the command with --dart-define=SMOKE_SHOTS=<its address> added,
# so integration_test/support/shots.dart sends each shot there. Exits with
# the command's status and stops the receiver whatever happens.
# SHOTS_PORT picks the port (8099 by default); on an Android emulator it
# needs an `adb reverse` of the same port (scripts/sim_ci.sh does it).
set -euo pipefail

dir="${1:?usage: $0 <dir> <command…>}"
shift
[ "$#" -gt 0 ] || { echo "usage: $0 <dir> <command…>" >&2; exit 2; }
port="${SHOTS_PORT:-8099}"
sink="$(cd "$(dirname "$0")/.." && pwd)/app/tool/shot_sink.dart"

mkdir -p "$dir"
dart "$sink" "$dir" "$port" &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT INT TERM

for _ in $(seq 100); do
  (exec 3<> "/dev/tcp/127.0.0.1/$port") 2>/dev/null && break
  kill -0 "$pid" 2>/dev/null || { echo "the shot sink did not start" >&2; exit 1; }
  sleep 0.2
done

"$@" "--dart-define=SMOKE_SHOTS=http://127.0.0.1:$port"
