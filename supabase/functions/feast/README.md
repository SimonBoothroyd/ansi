# `feast` — the feast planner's relay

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
POST { mode: "collate", messages }      turns alternate from the app, and end
                                         on the app's turn

before the stream, plain JSON:
400  a malformed request · 403 not this household · 405 not a POST
422  {error, code: "turn_cap"}          the agent has had its turns; no model
                                         call is made, and the app shows its
                                         best plan with what still clashes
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
`cache_read_tokens`, `cache_write_tokens`. `result` or `error` is always the
last event.

**Deadlines.** A breakdown has 240 s and a collation turn 300 s, retries
included (`FEAST_BREAKDOWN_DEADLINE_MS`, `FEAST_COLLATE_DEADLINE_MS`). With 15 s
of overhead the longest turn fits the platform's 400 s wall clock; the heartbeat
keeps every gap far inside its 150 s idle timeout. The app gives up after 45 s
of silence (`FEAST_APP_SILENCE_MS`, several missed heartbeats) or 360 s in all
(`FEAST_APP_TOTAL_MS`, past the door's own budget, so the door gives up first,
with a sentence). `_shared/timeouts.test.ts` asserts the order.

**Caps.** `FEAST_TURN_CAP = 15` agent turns (the paid runs took six or seven).
The message cap is exactly the turn cap's worth (31), so a conversation at the
cap is told `turn_cap` rather than that it is malformed. A collation may weigh 2
MB: the breakdowns are about 18 KB, a plan about 12 KB sent twice a turn
(`check_plan`, `submit_plan`), and each turn's thinking signature carries its
reasoning sealed. One recipe may weigh 256 KB.

The prompts, the tools and the breakdown's schema are in
`_shared/prompts/feast.ts`; the types are `_shared/feast_types.ts`. `ask_cook`
is strict; the plan tools are not, since the checker parses every plan at the
boundary. No tool sets `eager_input_streaming`: the door hands back whole turns,
and the flag would stop the API holding `ask_cook` to its schema.

`FEAST_BREAKDOWN_SCHEMA_VERSION` names the breakdown's prompt and schema
together. The app files a cached breakdown under it (and under
`CLAUDE_FEAST_MODEL`), so it moves with any change to either: `feast.test.ts`
holds it to a fingerprint of both and fails until it does, and the app's
mirror (`feast_breakdown_key.dart`) is read back by a Dart test.

Two cache breakpoints on a collation: one on the system block (the prompt and
tools, which never vary) and the API's automatic one on the growing thread, so
each turn reads the breakdowns and the last plan back at a tenth of the input
price. A breakdown has the one on its prompt.

Each call logs one line — the call, model, effort, input, output, cache-read and
cache-write tokens, and the stop reason — so the spend can be read off the
function log.
