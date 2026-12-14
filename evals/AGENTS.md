# AGENTS.md — evals

Overrides/extends the root `AGENTS.md` for `evals/`.

The import/matching pipeline is the app's hardest correctness problem, so it gets
an eval harness (import-and-matching.md §11). The eval is a **calibration tool,
not a merge gate** — it tunes the score-band thresholds and catches regressions;
it runs on demand and nightly (`.github/workflows/evals.yml`), not on every PR.

## What gets evaluated

- **Normalization** — raw ingredient text → `match_text` (§7): exact expected output.
- **Matching** — raw line → expected ingredient (or band): precision on the
  household vocabulary; used to set the ≥0.85 / 0.55–0.85 / <0.55 bands.
- **Extraction** — page/photo fixtures → structured lines, against the blessed
  gold, with a never-invent ledger as the disqualifying dimension.
- **Ask Ansi** — a screen and a question → the model's first tool call, and
  the answer to a canned tool result, where a number found in nothing the
  model was given fails the case — or, for a case with a `then_tool`, the
  move after that result (which proposal, holding which change). Paid (`runner/run_ask_live.ts`); the
  scorers and the dataset's validity are checked keyless.

The first three are scored by `runner/run.sh`, keyless. The paid provider compares are
separate, on-demand runners.

## Structure

```
deno.json                           mirrors the functions import map (no --config needed)
datasets/normalization/cases.jsonl  raw → expect_normalized (HAND-labelled)
datasets/matching/cases.jsonl       raw → expect_match|candidates + band (GENERATED)
datasets/extraction/gold/*.json     the blessed structured gold (the oracle)
datasets/extraction/gold/_SCHEMA.md the gold contract + every owner ruling
datasets/extraction/gold/_INDEX.md  per-file confidence, rulings, what is open
datasets/extraction/images/         the 12 source photos (GITIGNORED)
datasets/ask/cases.jsonl            Ask Ansi: screen + question → first tool, answer (HAND-written)
datasets/feast/_SCHEMA.md           the feast case contract: recipes, setup, facts, cook script
datasets/feast/*.json               the feast cases, the owner's recipes copied whole (GITIGNORED)
reports/                            capture_d2_report.ts output (GITIGNORED — derived)
runs/                               persisted PAID runs (LOCAL ONLY — see runs/README.md)
runner/run.sh                       runs every keyless scorer (make evals)
runner/score_normalization.ts       scores the normalization dimension
runner/gen_matching_cases.ts        (re)builds the matching set from the vocab
runner/score_matching.ts            scores the band cascade over that set
runner/fixtures.ts                  gold loader, unit hints, gold → source text
runner/pricing.ts                   dated $/Mtok table, one row per pinned model
runner/run_store.ts                 persisted-run format + saved-response replay
runner/score_extraction.ts          extraction scorers + ledger + calibration + cost
runner/score_extraction.test.ts     the scorers' own self-tests (run in run.sh)
runner/cost_rescore.test.ts         pricing + persist→rescore self-tests (run in run.sh)
runner/run_extraction_live.ts       live provider compare (needs keys); persists runs
runner/capture_d2_report.ts         per-line Claude-vs-GPT HTML report (needs keys)
runner/score_ask.ts                 Ask Ansi scorers: first move, the move after it, no invented number
runner/score_ask.test.ts            their self-tests + the dataset's validity (run in run.sh)
runner/run_ask_live.ts              the ask door through the real model (needs a key)
runner/feast_case.ts                feast cases: the work-note rule, scaling, the validity check
runner/feast_case.test.ts           its self-tests + every local case's validity (run in run.sh)
runner/build_feast_case.ts          builds a feast case from a household's rows (read-only CLI)
runner/score_feast.ts               feast scorers: checker, night before, grouping, notes, questions, facts
runner/score_feast.test.ts          their self-tests, on a made-up meal (run in run.sh)
runner/feast_run.ts                 the subscription runs' helper: brief, tools, answers, score (deno task feast)
runner/feast_run.test.ts            its pure parts' tests (run in run.sh)
runner/feast_fixture.ts             the made-up two-dish case those tests share
runner/FEAST.md                     the runbook: a subagent plays the feast agent; runs in runs/feast/ (LOCAL ONLY)
runner/EXTRACTION.md                the extraction rubric, stages, paths, ledger, cost
```

**The extraction corpus is local-only.** The photos are cookbook pages, the
gold labels transcribe them and a saved run holds a model's verbatim reading of
them, so `images/`, `gold/*.json`, `gold/_INDEX.md` and `runs/*/` are all
gitignored. Keep them on the machine that made them: a run directory holds the
providers' verbatim responses, which is what the run *paid for*, and a scorer or
gold fix is re-scored from it (`score_extraction.ts --rescore`) instead of
re-bought. What is tracked is the contract (`gold/_SCHEMA.md`), the runner and
the READMEs; a fresh clone scores normalization and matching and reports the
extraction dimension as skipped. To build your own corpus: `../README.md`.

**The feast cases are local-only too.** A case copies a household's recipes
whole (lines, notes and method), so `datasets/feast/*.json` is gitignored and
built on the owner's machine by `runner/build_feast_case.ts`, which reads the
cloud through `supabase db query --remote --read-only` and nothing else. What is
tracked is the contract (`datasets/feast/_SCHEMA.md`), the exporter and the
validity test, which skips, saying so, where no case is present.

**Score honestly.** The scorers grade every number this harness reports, so they
are themselves tested in `run.sh`. Two standing rules, both learned the hard way
(see `runner/EXTRACTION.md`): headline field accuracies use the **gold**
denominator — a line the model dropped is a line it got wrong, never a line that
silently leaves the denominator — and a metric with nothing to measure (no
timers in gold **or** output) is reported as **n/a with coverage**, never as a
free 100%.

The two `cases.jsonl` differ on purpose. **Normalization is hand-labelled** —
its expected outputs must be written independently, since grading `normalize`
against `normalize(raw)` proves nothing. **Matching is generated** from the
curated household vocabulary (`supabase/seed/snapshot.jsonl` — the export of
the owner's live household that the seed itself is generated from), which is
the human oracle for "what should this line resolve to"; regenerate it after
re-mining or after a fresh export, or its labels go stale and the cascade takes
the blame for vocab drift.

Add a hand case whenever you hit a real mis-match — the dataset is how taste gets
captured and defended over time.

## Changing the extraction model re-opens this eval

Production extracts with one pinned model id — `CLAUDE_HAIKU_MODEL` in
`supabase/functions/_shared/adapters/claude.ts`. The id is the version: there is
no alias and no date suffix, so nothing moves the app onto a different model
except an edit to that constant.

**That edit is not a config change; it is a change to the app's hardest
correctness surface.** A newer or larger model is not automatically a better
extractor — this tier was chosen by measurement — so changing the id means
re-running the extraction dimension against the blessed gold and reading its
**never-invent ledger**, which is the disqualifying one: a model that scores
higher on field accuracy while inventing more is a worse model here. Add the new
id's `runner/pricing.ts` row in the same change, or the cost columns go quiet.
The procedure is `runner/EXTRACTION.md` § Adding a model.
