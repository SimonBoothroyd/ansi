#!/usr/bin/env bash
# Build the feast planner's server bundle, then prove it answers as the app.
#
# The bundle is the app's own Dart (app/lib/features/feast/server) compiled
# to JS: the `feast-plan` edge function checks plans, checks breakdowns,
# keys the breakdown cache and builds the first turn with it, so the server
# never keeps a second copy of a rule. Compiling is also the purity check —
# dart2js refuses a `package:flutter` import anywhere the bundle reaches.
#
# It writes two files beside the function, both committed:
#   feast_domain.js           the bundle (-O2: the VM's type checks kept)
#   testdata/parity.jsonl     inputs from the committed fixtures (the
#                             example, a recipe turn, Christmas) and their
#                             mutants, with the Dart VM's answers
# then runs the bundle in Deno over every line and fails on any answer that
# differs. CI rebuilds both and fails when the committed copies are stale.
#
#   scripts/feast_bundle.sh [dir]   default: supabase/functions/feast-plan
set -euo pipefail
cd "$(dirname "$0")/.."

dir=${1:-supabase/functions/feast-plan}
case "$dir" in /*) ;; *) dir="$PWD/$dir" ;; esac
mkdir -p "$dir/testdata"
js="$dir/feast_domain.js"
corpus="$dir/testdata/parity.jsonl"
example="$PWD/supabase/functions/_shared/prompts/__fixtures__/feast_example.json"
turn="$PWD/evals/runner/__fixtures__/feast_recipe_turn.json"
christmas="$PWD/supabase/functions/_shared/prompts/__fixtures__/feast_christmas.json"

(cd app && dart compile js -O2 --no-source-maps -o "$js" \
  lib/features/feast/server/feast_server_main.dart >/dev/null)
rm -f "$js.deps"
(cd app && dart run tool/feast_parity.dart "$example" "$turn" "$christmas" >"$corpus")

deno run --allow-read scripts/feast_bundle_smoke.ts "$js" "$corpus"
