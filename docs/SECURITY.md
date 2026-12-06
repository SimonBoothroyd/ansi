# Security & secrets

Hobby scale, but the basics are non-negotiable.

## Secrets

- **Never commit secrets.** `.env.local` is gitignored; `.env.local.template`
  documents the shape. Client config reaches the app via `--dart-define` (see
  `app/lib/core/config/env.dart` and the `Makefile`).
- **The extraction model API key is server-side only.** It's a Supabase edge
  function secret and must never ship in the Flutter bundle. (ADR-0004.)
- The Supabase **anon key** is public by design; it is *not* a secret. Real
  protection comes from Row-Level Security, below.
- **A hosted web build publishes every `--dart-define` it was compiled with.**
  They are baked into `main.dart.js`, which anyone can read: the anon key
  (public anyway) and both endpoints. The endpoints are kept as repo secrets so
  a public repo's logs never print them, and hosting hands them out, so what
  keeps it safe is the one setting that must not be relaxed — **public sign-up
  stays OFF**, or a stranger with the endpoints can provision a household.
  Trade and owed steps: [`release.md` §6.2](./release.md#62-the-trade-hosting-publishes-the-endpoints).

## Auth & data isolation

- **Sign-in** (step 7): Google OAuth via Supabase Auth (ADR-0002) is the real
  path; a dev email/password sign-in also ships for local development. The
  router gates the whole app behind a session (`/sign-in`).
- **Onboarding** (`ensure_onboarded`, migration 0007, hardened in 0008,
  invite-only since 0062): a `SECURITY DEFINER` RPC the app calls right after
  sign-in. It never seats a user in someone else's household: a first sign-in
  gets a household of its own, cloning the
  starter vocab from the **template household** (`household.is_template`, the
  seeded "Home") — never from another user's household, and excluding
  `source='manual'` ingredients and `'import_correction'` aliases (private
  typed-in data never leaves its household); no template → empty vocab, not an
  error. Template households are never joinable and stay member-less, so RLS
  and the sync rules (both membership-resolved) never expose them. Concurrent
  onboards serialise on an advisory lock (no seat-race double-joins), and
  clients can't flip `is_template` (column-level UPDATE grant). Household /
  member inserts have **no client policy** — they happen only in the
  privileged household functions.
- **Households and invites** (0062, [ADR-0019](./decisions/0019-a-household-is-chosen-per-sign-in.md)):
  a person owns at most one live household (`household_member.owns`, a
  partial unique index) and enters any other only with an invite code. A code
  is eight characters from a 32-letter alphabet (40 bits), drawn from
  `gen_random_uuid()`'s random bytes, good once and for two days, one live per
  household, and refused once both seats are taken. Ten codes that match
  nothing in an hour pause that person's joins (`household_invite_miss`).
  `household_invite`, `household_invite_miss` and `household_session` have RLS
  on and **no client grant**: they are reached only through
  `create_household_invite`, `join_household`, `switch_household`,
  `create_household`, `leave_household` and `my_households`, which return
  names and never account ids. A fork (`create_household` with
  `p_fork_from`) copies only from a household the caller is a live member of.
- **The cookbook**: the nine recipe, book and ingredient tables are scoped by
  `current_cookbook_id()` (the current household's `cookbook_id`), not the
  household. `cookbook_id` is set only by the server at creation and is not
  client-writable, so a household reaches another's cookbook only by being
  started from it by one of that household's members. `recipe_share` follows
  its recipe. `ingredient_price` is the household's, and a trigger refuses a
  price naming an ingredient outside its cookbook. `household_member.here` (who a new meal
  lists) is written only by the server when a person moves a phone; the
  client has no grant on it.
- **Which household a request acts in**: `current_household_id()` answers the
  token's `household_id` claim while the caller is still a live member of it,
  else the sign-in's own choice (`household_session`, by the token's
  `session_id`), else the person's latest choice. A claim for a household the
  caller has left is ignored, so leaving revokes access at once.
- **The `household_id` JWT claim**: an access-token hook (`add_household_claim`,
  migration 0007, registered in `config.toml`) injects the caller's
  `household_id` into every issued token. PowerSync sync rules
  (`docker/powersync.yaml` locally; its cloud twin
  `docker/powersync-cloud.streams.yaml`, kept in lockstep by
  `scripts/check_stream_drift.sh`) scope every bucket by that claim, so a
  device only ever syncs its own household's data. **The hook is load-bearing** — with no
  claim, nothing syncs. Note: Supabase local issues **ES256** tokens, verified
  by PowerSync via the Supabase **JWKS** endpoint (not a shared secret); and a
  `config.toml` hook change needs a full `supabase stop && supabase start`.
  Since 0055 the same hook also injects the caller's own **`member_id`**, from
  the same membership, so a phone knows which member it is without
  `auth_user_id` ever leaving the server.
- Everything is scoped to `household_id`. **Row-Level Security policies** on every
  table enforce that a household only ever reads/writes its own rows — the
  client is untrusted. The sync rules mirror those boundaries.
- **One table narrows writes to the member, not just the household:**
  `meal_eaten` (0055, plan
  [0054](./exec-plans/active/0054-eaten-vs-planned.md)) — who said they ate a
  meal. It reads household-wide, but its insert and update policies also
  require `member_id = current_member_id()` (`SECURITY DEFINER`, the oldest
  live membership, agreeing with `current_household_id()`), so no phone can
  tick, re-time or untick a meal for anyone else
  (`supabase/tests/meal_eaten.sql`).
- Deletes are soft-delete tombstones (spec §3), not hard deletes — the PowerSync
  connector maps even a stray CRUD delete to a `deleted_at` update.
- **A recipe's share link** (`recipe_share`, migration 0054, plan
  [0051](./exec-plans/active/0051-recipe-share-link.md)) is the one door meant
  to reach people outside the household. A link carries a 128-bit random
  token, and a public page will look it up as `service_role` and show that one
  recipe read-only. The token is **minted by the server**: members can read
  their household's shares, but only `share_recipe` / `unshare_recipe` write
  (`SECURITY DEFINER`). Each checks that the recipe is the caller's own
  household's, so a client cannot write a share pointing at another
  household's recipe, nor choose a guessable token. `anon` can call neither
  and read nothing. A revoke stamps `deleted_at`, and a revoked token is never
  reissued. Not synced.
- **The share page** (`supabase/functions/share-recipe`) is the one function
  with **no JWT check**, so it is its own boundary: GET and HEAD only, a token
  of the wrong shape refused before the database, and one query that answers
  only for a live share of a live recipe, reaching sub-recipes only inside
  that share's household. It selects what a cook needs — titles, lines,
  method, yields, the nutrition facts the macros need — and no price, book or
  household. The page carries `noindex`, a 60-second cache (so a revoke shows
  within a minute), and a content-security policy that runs only its own
  bundle; a title is escaped as text and cannot close the data block it is
  embedded in. A database failure answers a generic page and logs the
  detail.
- **The share host's Worker** (`cloudflare/share-worker`, on `getansi.app`)
  forwards exactly two shapes of path — `/r/<22-character token>` and
  `/r/share.js` — and answers everything else itself with a 404, so nothing
  else reaches the function. It passes on none of the visitor's headers (no
  cookie, no authorization), follows no redirect, never shows an origin
  error's body, and sets the page's type and security headers itself rather
  than trusting what the gateway rewrote. The function's URL is a deploy-time
  variable, not committed. Cloudflare's API token lives only in GitHub
  secrets.
- **Standing up a real cloud project** (Supabase Cloud + PowerSync Cloud + Google
  OAuth), and the gotchas that bite — see [`cloud-setup.md`](./cloud-setup.md).

## Checklist when adding a table

- [ ] `household_id` column + FK
- [ ] RLS enabled with select/insert/update policies scoped to the caller's household
- [ ] **Explicit GRANTs** matching those policies — RLS filters rows, but a role
      still needs the base grant to reach the table (local default privileges
      only auto-grant `Dxt`). Grant `authenticated` what its policies allow (no
      `delete` — deletes are soft), `grant all` to `service_role`, and grant
      server-only tables to no client role. See `migrations/0002_ingredients.sql`.
- [ ] Added to the PowerSync publication and **both** sync-rule files
      (`docker/powersync.yaml` + `docker/powersync-cloud.streams.yaml` — the
      drift check fails CI if only one is updated). A server-only *column* must
      be excluded from the rule's SELECT (an explicit column list, as
      `household_member` does for `auth_user_id`) — what a rule selects is
      exactly what ships to devices; omitting the column from the client schema
      alone does not keep it off the wire
- [ ] No secret or PII in a synced column that shouldn't leave the server
