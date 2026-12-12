# `set-claude-key` — a household sets or removes its own Claude key

Every Claude door (`import-recipe`, `import-receipt`, `read-label`, `ask`)
spends the caller's **household's own** Anthropic key. This is where a member
sets it. The model is
[`households-and-homes.md`](../../../docs/design-docs/households-and-homes.md)
§6; the why is
[ADR-0020](../../../docs/decisions/0020-one-household-many-homes.md) §9.

## Two locks

- **The ciphertext** is the key sealed with AES-256-GCM (WebCrypto), a fresh
  12-byte IV each time, and the household (family) id as additional data, so a
  ciphertext moved to another household does not open. It is stored in Vault,
  one secret per household named `claude_key:<family id>`, through migration
  0063's four `service_role` doors: `claude_key_sealed`, `claude_key_store`,
  `claude_key_mark` and `claude_key_clear`.
- **The key-encryption key (KEK)** lives only in the function secrets, in two
  equal slots, `CLAUDE_KEY_KEK_A` and `CLAUDE_KEY_KEK_B`, each
  `k<N>:<base64 of 32 bytes>`. Neither name means current: whichever slot holds
  the higher `N` seals, and either opens. A function secret cannot be read back,
  so a rotation never moves a value: it writes the next `k<N>` into the slot
  that does not seal. The stored `kek_id` names the KEK that sealed each key.
  Generating and rotating it:
  [cloud-setup §3b](../../../docs/cloud-setup.md#3b-the-edge-functions-and-their-secrets).

The database alone, a dump, or read-only SQL gets ciphertext; the secrets alone
get a KEK with nothing to open. The code is `_shared/claude_key.ts` (seal, open,
slots, re-seal), `_shared/claude_key_rest.ts` (the doors over REST) and
`_shared/claude_door.ts` (what the four doors do with it).

## The wire

`POST`, with the caller's bearer token (the gateway verifies it,
`verify_jwt = true`):

| Body                  | Does                                                                                                                                                   |
| --------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `{"key": "sk-ant-…"}` | checks it with Anthropic's free models list (`GET /v1/models?limit=1`), then seals it under the current KEK and stores it, replacing any key before it |
| `{"remove": true}`    | deletes the household's secret; the household reads `none`                                                                                             |

| Status | Body                           | When                                                                                                           |
| ------ | ------------------------------ | -------------------------------------------------------------------------------------------------------------- |
| 200    | `{key: {state, last4}}`        | set (`"set"`, its last four) or removed (`"none"`, `null`) — the shape `my_household()` returns                |
| 400    | `{error}`                      | not one of the two bodies, or not shaped like a key                                                            |
| 401    | `{error}`                      | no usable bearer token                                                                                         |
| 403    | `{error}`                      | the token names no household, or a home the caller is not a member of                                          |
| 422    | `{error, code: "key_refused"}` | Anthropic answered 401/403: _Anthropic didn't accept that key._ Nothing is stored, and a key already set stays |
| 503    | `{error, code: "busy"}`        | Anthropic did not answer, or answered anything else. Nothing is stored                                         |
| 500    | `{error}`                      | the KEK or the REST credentials are missing, or a door failed. The detail goes to the log                      |

**The household is the caller's own.** The home the token's `household_id` claim
names is read **as the caller** (their own token against `household`, whose 0063
RLS shows a home only to a live member of its household), so a token minted
before its person left finds nothing. The request names no household.

**The key goes nowhere else.** It is never returned (only its last four), never
synced, never logged. It crosses the wire once, in this POST body, which the
platform's request logs do not record. A key with no credit still passes the
check (listing models is free); the first real call marks it `no_credit`.

## What the four doors do with it

| What happens                                                                                                                                           | The household's state       | The door answers                      |
| ------------------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------- | ------------------------------------- |
| no key set                                                                                                                                             | `none`                      | `no_key` (403), before any model call |
| no KEK slot opens it                                                                                                                                   | `unreadable`                | `key_unreadable` (403)                |
| Anthropic answers 401/403                                                                                                                              | `refused`                   | `key_refused`                         |
| Anthropic says the credit balance is too low (402, `billing_error`, or the 400 that says so)                                                           | `no_credit`                 | `no_credit` (402)                     |
| Anthropic answers 429 with `error.details.error_code` `enforced_spend_limit_reached` or `contract_spend_limit_reached` (a spend cap, not a rate limit) | `no_credit`                 | `no_credit` (402)                     |
| Anthropic answers 429 or 529, or an overload mid-stream                                                                                                | unchanged                   | `busy` (503)                          |
| a call succeeds                                                                                                                                        | back to `set` if it was not | the answer                            |

On the two streaming doors a failure after the first byte arrives as the `error`
frame, `{error, code}`; before it (no key, unreadable) it is a plain JSON
status. The words are `_shared/failures.ts`'s `KEY_FAILURES`; the codes are plan
0068's fixed contract.

A key sealed under the older KEK opens, and is re-sealed under the current one
and stored before the call goes on.

## No server key

There is none. A household with no key gets `no_key`; nothing falls back to an
operator's key or an allowlist, and `_shared/no_operator_key.test.ts` fails if
any function names `ANTHROPIC_API_KEY` or `IMPORT_ALLOWED_HOUSEHOLDS`. The
adapters take the key they are given and read no environment.

## Local dev

`make functions-up` serves with `--env-file .env.local`. Put a dev KEK there
(`CLAUDE_KEY_KEK_A=k1:` followed by 32 random bytes in base64; see the
template). Then set your key through the app's Account → _Claude_, or with one
call as a signed-in user, the key read from your own shell and never typed onto
a command line:

```bash
printf '{"key":"%s"}' "$MY_ANTHROPIC_KEY" | curl -sS \
  "http://127.0.0.1:54321/functions/v1/set-claude-key" \
  -H "Authorization: Bearer $USER_JWT" -H "apikey: $ANON" \
  -H "content-type: application/json" --data-binary @-
```

`$USER_JWT` is a member's access token (`scripts/smoke_auth.sh` shows the
password grant), `$ANON` the local anon key from `supabase status`. The answer
is `{"key":{"state":"set","last4":"…"}}`.

## Tests

```
cd supabase/functions && deno task test
```

- `set-claude-key/index.test.ts` — a good key sealed and stored, a refused one
  storing nothing, busy, remove, the wrong household touching nothing, the body
  rules, a missing KEK, and the models-list check over a fake fetch.
- `_shared/claude_key.test.ts` — the round trip, a wrong KEK, another
  household's additional data, a damaged value, the two slots, re-seal on use,
  and the key no slot opens.
- `_shared/claude_door.test.ts` — opening at a door, and each Anthropic answer
  written back to the state.
- `_shared/claude_doors.test.ts` — each of the four doors: no key, refused, out
  of credit, busy, and success through a fake client.
- `_shared/failures.test.ts` — each Anthropic answer to its code, the spend-cap
  429 included.
- `_shared/no_operator_key.test.ts` — no function names the server's key or the
  allowlist.
- `_shared/claude_key_rest.test.ts` — the REST binding of the doors.
- `_shared/no_secret_logs.test.ts` — no key, header, sealed value or KEK in any
  function's log lines, error bodies or error messages.
