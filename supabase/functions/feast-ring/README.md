# feast-ring

A feast's timers, rung on every device of the home as they end, and what is due
to go in that nobody has said is
([plan 0070](../../../docs/exec-plans/active/0070-feast.md), slice 8). Called by
Postgres, never by the app, so it is deployed with no JWT check: the shared
secret is the whole door.

| Request                                   | Answer                                                                                          |
| ----------------------------------------- | ----------------------------------------------------------------------------------------------- |
| `POST {}` with `x-ring-secret`            | claims every ring due, sends each to its home, marks it sent; 200 `{rings, sent, gone, failed}` |
| a wrong or missing secret, or none is set | 401                                                                                             |
| a claim that fails                        | 503                                                                                             |
| anything but POST                         | 405                                                                                             |

## How a ring is timed (migrations 0070 and 0072)

`feast_rings_between(from, to)` reads every saved plan with its edits
(`feast_edit`) over it. A timer rings its task's minutes, and its extra ones
(each _+1 min_, `feast_extension`), after somebody started it (`feast_start`);
one ticked, or never started, does not ring. Something that goes in the oven or
on the hob and has not been started rings once at its planned time, moved by the
nudges that did not keep it, read in the kitchen's zone; when something is
heating for it, that timer's end is its ring. A new end rings again. pg_cron
runs `feast_rings_kick()` every ten seconds: when a ring is due (up to five
minutes late) and unclaimed, it posts here through pg_net with the URL and
secret from Vault. `feast_ring_claim()` takes each due ring once (again after 30
s if every device failed), and `feast_ring_sent()` closes it.

## Files

| File            |                                                                        |
| --------------- | ---------------------------------------------------------------------- |
| `index.ts`      | the pure handler, `ringMessage` and `doneTitle` (a push's words, data) |
| `live.ts`       | the Postgres pool (`SUPABASE_DB_URL`) and `_shared/push.ts`'s senders  |
| `index.test.ts` | the handler against fakes                                              |

## Secrets

`FEAST_RING_SECRET` (and the same value in Vault as `feast_ring_secret`, beside
`feast_ring_url`), plus the sender's: `FCM_SERVICE_ACCOUNT`, `VAPID_PUBLIC_KEY`,
`VAPID_PRIVATE_KEY`, optional `VAPID_SUBJECT`. Setting them:
`docs/cloud-setup.md` §3e.
