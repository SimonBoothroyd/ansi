# `feast` — the feast planner's relay

Kept for the old builds only: v0.45.0 phones plan through it. This build plans
on the server ([`feast-plan`](../feast-plan/README.md)) and never calls it; it
is deleted the release after both phones have the new build.

The fifth model door
([the Feast plan](../../../docs/exec-plans/active/0070-feast.md)). It does two
things, each one model call: it breaks one recipe into tasks, and it takes one
turn of the collation, where the agent places every dish's tasks in one kitchen.
The app sends the whole conversation; this function adds the prompt and the
tools, makes the call, and hands the assistant's blocks back. The app runs every
tool: `ask_cook` is its question sheet, `check_plan` and `submit_plan` its Dart
checker.

It shares Ask's caller gate, failure shapes and the household's own Claude key
(`_shared/claude_door.ts`, [`set-claude-key`](../set-claude-key/README.md)).
What is its own:

- **It reads and writes nothing.** The household's recipes reach the model only
  as the app sent them, and the cook's answers and the checker's verdicts only
  as tool results. There is no Postgres seam, and `no_write.test.ts` refuses a
  statement verb, the driver or the connection string's name in any file this
  door owns. The breakdown cache and the saved plan are the app's.
- **Its own model pin and effort**, `CLAUDE_FEAST_MODEL = "claude-opus-5-5"` at
  `CLAUDE_FEAST_EFFORT = "high"` (`_shared/adapters/claude_feast.ts`). The owner
  chose them from the subscription runs and the paid check
  (`evals/runner/run_feast_live.ts`): about $1 a Christmas plan. Claude Opus 5.5
  cannot turn thinking off, takes no sampling parameters and no prefill, and
  refuses forced tool use, so the request sends adaptive thinking, the effort,
  `tool_choice: auto`, and the conversation as the app sent it.
- **Blocks pass through verbatim.** A thinking block is valid only as it was
  produced and only while the history before it is unchanged, so the parse
  checks each block's `type` and nothing else, and the app keeps the
  conversation append-only. The adapter streams from Anthropic and folds every
  block back whole: `thinking` with its signature, `tool_use` with its input
  rebuilt from the `input_json_delta`s, text.
- **It streams.** An Opus turn that thinks and then writes a whole plan takes
  minutes, longer than the platform lets a function stay silent. The answer is
  `text/event-stream`, with a heartbeat on the door's own clock: Opus thinks in
  silence, so the model's output cannot be the heartbeat.

## The contract

```
POST { mode: "breakdown", recipe }      recipe: the recipe as the app sends
                                         it, with `dish` and `required_sources`
POST { mode: "collate", messages,       turns alternate from the app, and end
       round }                           on the app's turn; round is a whole
                                         number from 1 to 10, 1 when missing
                                         or null

before the stream, plain JSON:
400  a malformed request (a round out of bounds included) · 403 not this
     household · 405 not a POST
422  {error, code: "turn_cap", round}   the round's turns are used up; no
                                         model call is made, and the app shows
                                         Not quite there: its best plan, what
                                         still clashes, Keep planning
{error, code}  the household's key: no_key / key_unreadable / key_refused
               (403) · no_credit (402) · busy (503)

200  text/event-stream:
  heartbeat {elapsed_ms}                at once, then every 10 s
  result    {content, stop_reason, usage}     collate — refusal → content []
            {breakdown, stop_reason, usage}   breakdown — refusal → null
  error     {error, code?}              last, instead of result: a key code
                                         as above, or none (422 / 504 / 500
                                         words)
```

`usage` is what the call was billed: `input_tokens`, `output_tokens`,
`cache_read_tokens` (the API's `cache_read_input_tokens`) and
`cache_write_tokens` (its `cache_creation_input_tokens`). `input_tokens`
excludes both cache counts, so the four price a call exactly; a count the API
left out is null. `result` or `error` is always the last event.

**The first turn carries the setup whole.** The collation's first user message
is `collateUserTurn`'s JSON, and the app's builder must match it key for key:

```
{ title, day, servings,
  setup: { serve_at,                          "14:00", from the feast
           kitchen: { ovens: [{ id, name, shelves }], hob_rings },
                                              from the home
           cooks,                             1 to 4, from the feast; nobody named
           dishes: [{ id, title }],
           required_sources },
  breakdowns: [ … ] }
```

The setup's field names are `FeastSetup.fromJson`'s, and nothing in it is null;
the checker's own extras (`timers`, `holds`) stay in the app. `cooks` is a count
and its one use is the cap: the plan never runs more hands-on tasks at once than
there are cooks, and no plan task carries a cook.
`_shared/prompts/__fixtures__/feast_example.json`'s `collate_turn` is one. The
agent never asks about the setup.

**`ask_cook` asks only about clashes, one question a stretch.** `check_plan`
returns the clashes gathered into stretches of the day, earliest first
(`clashes`, each with its `when`). The agent drafts the day at every recipe's
own figures, then asks one question per stretch in that order, each option a
whole plan for the stretch, and replans around every answer before the next; an
earlier answer is never reopened. Every hot dish comes off the heat at serving,
after only its own rest, so no option cooks a dish early to wait. How long a
dish cooks at a temperature its recipe does not give is the cook's, shorter or
longer: the agent says what it would give it, no rule in the prompt or the
checker ties time to temperature, and the checker holds a timer's low end only
at the recipe's own oven figure.

Its `topic` is `oven` (temperatures and shelves), `timing` (a dish waiting
longer than it holds), `hands` (more hands-on work at once than there are cooks)
or `other` (any other trade-off that is the cook's); `when` is the stretch
(`12:50–14:00`); each of the 2 or 3 options has a label of a few words, a
one-sentence description and `lines`, one plain string per dish in the stretch
(`Stuffing · 13:35–14:00 · 200° for 25 min (recipe: 160° for 25–30)`). Its
result is `{answer}`: the option's label or the cook's own words, and nothing
else. The prompt asks for a friend's plain kitchen words.

**Rounds: Keep planning.** A round is `FEAST_TURN_CAP` (15) agent turns. A
collation at round `r` may have taken `r × 15` turns and carry `r × 31` messages
(`turnCapFor`, `maxMessagesFor`); at `r × 15` the door answers 422 `turn_cap`
with `round: r` and makes no call. _Keep planning_ sends the same conversation
with `round: r + 1`; _Start over_ sends a fresh one with round 1.
`FEAST_MAX_ROUNDS = 10`: round 11 is a 400, so the app offers no _Keep planning_
after a `turn_cap` at round 10. The size cap scales with the round, 2 MB a round
(`maxCollateBytesFor`): 20 MB at round 10, inside the Messages API's 32 MB
request limit. The model's 1M-token context may bind before it; the API's
refusal then arrives as an `error` event.

**The spend so far.** The app adds up each `result`'s `usage` and prices it at
the pin's rates, per million tokens: Claude Opus 5.5 (`claude-opus-5-5`) is
$4.00 input, $20.00 output, $0.20 cache read and $5.00 cache write (the 5-minute
rate, 1.25 × input; the adapter writes only 5-minute breakpoints). Thinking is
billed as output. A call that fails after the model started is billed but sends
no `usage`, so the sum can run short by that call. The rates are
`evals/runner/pricing.ts`'s row; the function serves no prices.

**Deadlines.** A breakdown has 240 s and a collation turn 300 s, retries
included (`FEAST_BREAKDOWN_DEADLINE_MS`, `FEAST_COLLATE_DEADLINE_MS`). With 15 s
of overhead the longest turn fits the platform's 400 s wall clock; the heartbeat
keeps every gap far inside its 150 s idle timeout. The app gives up after 45 s
of silence (`FEAST_APP_SILENCE_MS`, several missed heartbeats) or 360 s in all
(`FEAST_APP_TOTAL_MS`, past the door's own budget, so the door gives up first,
with a sentence). `_shared/timeouts.test.ts` asserts the order.

**Caps.** `FEAST_TURN_CAP = 15` agent turns a round (the paid runs took six or
seven). The message cap is exactly the turns' worth (31 a round), so a
conversation at the cap is told `turn_cap` rather than that it is malformed. A
collation may weigh 2 MB a round: the breakdowns are about 18 KB, a plan about
12 KB, and each turn's thinking signature carries its reasoning sealed. The
tools are `feast-plan`'s, so the prompt asks for a whole plan once and patches
after it; a phone that runs the tools itself reads only `{plan}`, answers a
patch or a submit by id with `input.plan: required`, and the model sends the
plan whole. One recipe may weigh 256 KB.

The prompts, the tools and the breakdown's schema are in
`_shared/prompts/feast.ts`; the types are `_shared/feast_types.ts`. `ask_cook`
is strict; the plan tools are not, since the checker parses every plan at the
boundary. No tool sets `eager_input_streaming`: the door hands back whole turns,
and the flag would stop the API holding `ask_cook` to its schema.

`FEAST_BREAKDOWN_SCHEMA_VERSION` names the breakdown's prompt and schema
together. The app files a cached breakdown under it (and under
`CLAUDE_FEAST_MODEL`), so it moves with any change to either: `feast.test.ts`
holds it to a fingerprint of both and fails until it does, and the app's mirror
(`feast_breakdown_key.dart`) is read back by a Dart test.

Two cache breakpoints on a collation: one on the system block (the prompt and
tools, which never vary) and the API's automatic one on the growing thread, so
each turn reads the breakdowns and the last plan back at a tenth of the input
price. A breakdown has the one on its prompt.

Each call logs one line — the call, model, effort, input, output, cache-read and
cache-write tokens, and the stop reason — so the spend can be read off the
function log.
