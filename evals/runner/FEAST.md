# Feast subscription runs — the runbook

The feast agent's model, effort and turn cap are chosen from measurements
(the Feast exec plan). The first measurements are **subscription runs**: a
Claude Code subagent plays the feast agent, on the owner's subscription, with
the real prompts and tool descriptions. The **paid check**
(`runner/run_feast_live.ts`, below) comes after: the `feast` function's own
adapter on the API, to compare the billed tokens with these.

## What makes a run honest

- **The real prompts and tools.** The brief a subagent gets is rendered from
  `supabase/functions/_shared/prompts/feast.ts`: the breakdown and collation
  system prompts, the breakdown's output schema, and every tool's description
  and input schema, verbatim. `run.json` records a hash of them
  (`prompt_sha`). Compare only runs with the same hash.
- **The app's own checker.** `check_plan` and `submit_plan` run
  `app/tool/feast_check.dart`, the same Dart the app checks a plan with. The
  setup it checks against is the case's, whole, and the holds from the run's
  own `breakdowns/` (each breakdown task's hold by its id), so a plan can
  shorten a recipe's hold but never lengthen it. `score` builds the setup the
  same way. A patch, a submit by id and an option's check are read as the
  server reads them (`_shared/feast_checks.ts`), the checks rebuilt from
  `draft.json` and the transcript's `check_plan` calls.
- **Code writes the first draft.** `meal` builds the first turn with the
  bundle's own drafter (`feast-plan/feast_domain.js`, `ansiFeastDraft`),
  checked as `c1`, exactly as the server's first turn carries it.
- **The setup arrives whole.** The collation's first turn (`meal`) carries the
  kitchen, the cooks and the time to eat, as the app sends them, so the agent
  asks only about clashes.
- **The helper keeps the record.** Every tool call goes through
  `runner/feast_run.ts`, which validates the input and logs the call and its
  result to `transcript.json` itself. The agent never writes its own
  transcript.
- **The cook's answers come from outside the agent.** For a scripted case they
  come from the case's `cook_script`, which the agent never sees. For
  Christmas they come live from the owner.
- **The cook decides.** A scripted answer is the cook's own choice, and one
  about the oven or the timing names the temperatures it settles on. It never
  hands the decision back ("go with the option you would recommend"): an
  agent told to choose settles the clash itself, which the owner's ruling
  forbids. The case check refuses such an answer.

## Before the first run

- The cases are local only (`datasets/feast/*.json`). Build or rebuild them
  with `runner/build_feast_case.ts` (`datasets/feast/_SCHEMA.md`).
- `cd app && flutter pub get` once in a fresh worktree, so `dart run
  tool/feast_check.dart` resolves. Nothing else in the app is needed.
- `bash runner/run.sh` is green: the cases keep the contract and the scorers
  pass their own tests.

## One run

All commands run from `evals/`. `deno task feast` is the helper with its
permissions (it shells out to `dart` and `git`).

1. **Start.**

   ```
   deno task feast start <case> --model <pricing id> --effort <level>
   ```

   `<pricing id>` is a `runner/pricing.ts` key (`claude-opus-5-5`,
   `claude-sonnet-5-5`). It prints the run directory and writes `brief.md`
   there.

2. **Spawn the subagent** with the Agent tool. Set its `model` to the family
   of the pricing id (`opus`, `sonnet`) and its `effort` to the run's. Check
   the family still maps to that id; if not, the run is mislabelled. The
   prompt is only:

   > Read `<run dir>brief.md` and follow it exactly.

   Do not read `brief.md` into the orchestrating session: it holds the
   recipes whole.

3. **A question for a person.** For a scripted case `ask_cook` answers from
   the script and the agent carries on. When no script entry fits (always,
   for Christmas), the helper exits 3 and the subagent ends its turn with
   `ASK_COOK <input JSON>`. Then:
   - Put the question to the owner as asked: the agent's options as choices,
     with *Other* for his own words. Change nothing in it.
   - Record his answer:

     ```
     deno task feast answer <run dir> "<the option's label, or his words>"
     ```
   - Resume the same subagent (SendMessage) with: `ask_cook result: <the JSON
     the answer command printed>. Carry on.`

4. **Score.** When the subagent ends (`SUBMITTED` or `GAVE UP: …`), take the
   usage its result reports and run:

   ```
   deno task feast score <run dir> --total-tokens <n> \
     [--input-tokens <n> --output-tokens <n>] [--tool-uses <n>] [--duration-ms <n>]
   ```

   When a run was resumed, add up the usage each leg reported. It runs the
   checker on the submitted plan (or, when none was submitted, the last one
   checked), scores it, prices the tokens and prints a summary.

Christmas runs are serial: the owner answers one agent at a time. Scripted
runs may run side by side, since each has its own directory.

## Where a run is saved

`runs/feast/<case>/<model>-<effort>-<n>/`, gitignored with the rest of
`runs/` (it holds the case's recipes):

```
brief.md          what the subagent was given
run.json          case, model, effort, n, git rev, prompt_sha, times,
                  the reported usage and its price
transcript.json   every tool call and its result, in order (breakdowns too)
draft.json        code's draft, check c1, as the first turn carried it
breakdowns/       each saved breakdown, by dish
plan.json         the plan submit_plan accepted (absent if none was)
check.json        feast_check's output on the scored plan
scores.json       score_feast.ts's scores
work/             the agent's scratch files: its tool inputs
```

The scores (`runner/score_feast.ts`, self-tested in `run.sh`): the checker
passing and which rules broke; nothing the night before, in a task's words or
a question's; prep grouped across dishes where two dishes' notes share a work
word; every working line note covered, and covered as prep; the clash
questions, by topic, 2 or 3 options each, and asked whole: two on one topic
whose stretches overlap (`ASKED IN PAIRS`), one starting before the question
asked before it (`OUT OF TIME ORDER`) and one with no `when` are counted (a
question on the setup, which only a run from before the setup came whole
asked, is counted apart and flagged); the case's facts that carry a check
(the rest are reported as needing a judge); turns (collation tool calls) and
breakdowns. An oven fact yields only to a temperature the cook's answers
name (`200°C`, `200 C`, `200 degrees`), the picked option's description and
lines included: a figure the cook never named is the agent's own call and is
scored.

To re-score a saved run (after a checker or scorer change), run `score` again
with the usage its `run.json` already records, so the price stays put. A run
from when cooks were named still reads: the setup comes from the case (now a
count), and its plan tasks' `cook` is ignored by the checker and the scorer. A
plan that kept one hands-on task per named cook keeps the count too, so its
verdict holds; only its questions were asked with names in view.

## Reading the tokens

A subagent's count includes Claude Code's own system prompt, tools and
instructions, so it **overstates input**. Output, thinking included, is the
closer guide, and output is most of the cost. Each count is priced through
`runner/pricing.ts` at the run's model. When only a total is reported, the
price is a range: the low end prices it all as input, the high end all as
output. Say the overstatement beside every figure quoted from these runs. The
paid check is what turns them into a bill.

## How a run differs from the app

- One subagent writes every breakdown in one context; the app makes one call
  per recipe, cached, that sees nothing of the meal.
- Claude Code's own instructions and tools sit beside the feast prompt.
- A subagent's effort setting and the API's `output_config.effort` are not
  known to be the same dial.
- A turn here is one logged tool call. In the app each tool round is one
  model call, so a run's turns are the collation's calls, near enough, for
  setting the turn cap.

## The paid check

PAID: it spends real money on the API key in `ANTHROPIC_API_KEY`, and never
runs in `run.sh`. One run is a whole feast through the `feast` function's own
adapter and prompts (`_shared/adapters/claude_feast.ts`): a breakdown per
recipe, then the collation loop, with `ask_cook` answered from the case's
script and `check_plan` and `submit_plan` by the Dart checker, through the
helper's own `callTool`. Each collation turn is the request the app sends,
`{mode: "collate", messages, round}`, held to the door's own parse first (its
round bound and its caps for the round), so a turn the door would refuse ends
the run with that reason. A question the script cannot answer ends the run
(`needs_person`). It stops after a submit passes, at a round's turn cap with
no *Keep planning* left, or once the priced spend of the whole invocation
passes `--max-usd`. `--keep-planning N` taps *Keep planning* up to N times
(at most 9, the door's ten rounds): each carries the same conversation into
the next round, as the app does. `--turn-cap` may lower the turns a round
below the door's 15, never raise them.

```
cd evals
deno run --allow-read --allow-write --allow-env=ANTHROPIC_API_KEY \
  --allow-net=api.anthropic.com --allow-run=dart,git \
  runner/run_feast_live.ts --case <case> [--case <case> …] \
  [--model claude-opus-5-5] [--effort high] [--runs 1] [--max-usd 5] \
  [--turn-cap 15] [--keep-planning 0]
```

The defaults are the function's own pin, effort and turn cap, and no *Keep
planning*. Each run is
saved as `runs/feast/<case>/<model>-<effort>-live-<n>/`, numbered apart from
the subscription runs, with the same files (no `brief.md`) and:

```
calls.json        every call: its pass, dish or turn, billed usage (input,
                  output, cache read, cache write), latency, stop, price
messages.json     the collation as the app would hold it, thinking blocks too
run.json          also `live`, and `billed`: the outcome, the round it ended
                  in, the turns, the caps, the largest request in bytes, and
                  the usage and price per pass
```

It prints each call as it is billed, then the run's scores, the cost per pass
(breakdown, collate, total), the largest output one call produced (what
`max_tokens` must hold), the subscription runs of the same case, model and
effort as priced (overstated), and, for Christmas at Opus 5.5 high, the plan's
estimate. A call that fails after the model started is billed and not
counted, so the printed total can run short of the bill by that call.

## After the Christmas runs

Write Christmas's `cook_script` from what the owner chose: one entry per clash
topic he answered, in order, and no `stand_in`. Then Christmas can be re-run
without him like the smaller cases.
