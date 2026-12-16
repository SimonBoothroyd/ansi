# Security & secrets

Hobby scale, but the basics are non-negotiable.

## Secrets

- **Never commit secrets.** `.env.local` is gitignored; `.env.local.template`
  documents the shape. Client config reaches the app via `--dart-define` (see
  `app/lib/core/config/env.dart` and the `Makefile`).
- **Claude keys are server-side only** and never ship in the Flutter bundle
  (ADR-0004). Each household brings its own Anthropic key
  ([ADR-0020](./decisions/0020-one-household-many-homes.md)), held sealed in
  Vault (*A household's Claude key*, below). The functions have no key of
  their own: once the owner has pasted his household's key in the app, the
  operator unsets `ANTHROPIC_API_KEY` and `IMPORT_ALLOWED_HOUSEHOLDS`.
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
- **Households, homes and invites** (0062, 0063,
  [ADR-0020](./decisions/0020-one-household-many-homes.md)): a household is a
  `family` row and its homes are `household` rows (`household.cookbook_id`
  names the family). Members are equal: nobody owns one, and anyone may
  start another. A person enters another household only with an invite code,
  which names a home. A code is eight characters from a 32-letter alphabet
  (40 bits), drawn from `gen_random_uuid()`'s random bytes, good once and for
  two days, one live per home, and refused once that home's two seats are
  taken. Ten codes that match nothing in an hour pause that person's joins
  (`household_invite_miss`). `household_invite`, `household_invite_miss`,
  `household_session` and `family` have RLS on and **no client grant**: they
  are reached only through `create_household_invite`, `join_household`,
  `switch_household`, `create_household`, `leave_household`,
  `my_households`, `my_household`, `start_new_household` and
  `join_other_household`, which return names and member ids and never
  account ids. Start and Join each run in one transaction, so a person never
  ends half-moved between two households; Join keeps the code checks and the
  pause, and a code that matches nothing answers null rather than raising,
  so its miss is still counted. `create_household` with `p_share_from` adds a home only
  to a household the caller is a live member of. The last live member out of
  a home deletes it (soft); when it was the household's last live home, the
  household goes too, and its Claude key leaves Vault.
- **The household's food**: the nine recipe, book and ingredient tables,
  `recipe_share` and `feast_breakdown` (a recipe's cached feast breakdown)
  carry the family's id in `household_id`, with a foreign key to `family`. `cookbook_id` is set only by the server at creation and is not
  client-writable, so a home joins a household only by being made from it by
  one of its members. `ingredient_price` is a home's, and a trigger refuses a
  price naming an ingredient outside its household. `household_member.here`
  (who a new meal lists) is written only by the server when a person moves;
  the client has no grant on it.
- **Which home a request acts in**: `current_household_id()` answers the
  token's `household_id` claim while the caller is still a live member of it,
  else the sign-in's own choice (`household_session`, by the token's
  `session_id`), else the person's latest choice. It decides where the
  server's functions act (onboarding, invites, shares) and what the hook
  stamps. **RLS no longer reads it** (below).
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
- Everything is scoped to `household_id`. **Row-Level Security policies** on
  every table ask one question: **is this row in the caller's household?**
  A per-home table's row must be in a home of the caller's household
  (`household_id in (select my_home_ids())`). A shared table's row must be
  the caller's household's (`household_id in (select my_family_ids())`).
  Both read the caller's live member rows, never the claim, so a write a
  phone queued in one home still lands after its person moves to another,
  and leaving the household refuses at once. The client is untrusted. The
  sync rules are narrower: they send a phone only the claim's home and its
  household's shared rows.
- **One table narrows writes to the member, not just the household:**
  `meal_eaten` (0055, plan
  [0054](./exec-plans/active/0054-eaten-vs-planned.md)) — who said they ate a
  meal. It reads household-wide, but its insert and update policies also
  require `member_id` to be one of the caller's own live member rows
  (`my_member_ids()`, `SECURITY DEFINER`), so no phone can tick, re-time or
  untick a meal for anyone else (`supabase/tests/meal_eaten.sql`).
- **A household's Claude key** (0063, design
  [§6](./design-docs/households-and-homes.md#6-the-households-claude-key)):
  two locks. The edge functions seal the key with AES-256-GCM under a KEK
  that lives only in their secrets, in two slots, `CLAUDE_KEY_KEK_A` and
  `CLAUDE_KEY_KEK_B` (the higher `k<N>` seals, either opens, and a rotation
  writes into the slot that doesn't seal), with the family id as
  additional data, and the database stores only that ciphertext, in Vault
  (`vault.secrets`, encrypted again at rest). `family` holds four
  server-only columns: the Vault secret's id, the KEK id, the last four and
  a status. The table has **no client grant at all**. The app reads the last
  four and the status through the sync streams' explicit column list and
  `my_household()`. Neither carries the secret's id, the KEK id or the
  ciphertext. The four doors, `claude_key_sealed`, `claude_key_store`,
  `claude_key_mark` and `claude_key_clear` (`SECURITY DEFINER`), run for
  `service_role` only. `vault.secrets`, `vault.decrypted_secrets` and
  Vault's functions are unreachable by `authenticated` and `anon`
  (`supabase/tests/claude_key.sql` holds all of it). A dump, the database
  password or a read-only SQL session gets ciphertext. The function secrets
  alone get a KEK with nothing to open. One honest gap: the `powersync`
  publication carries the whole `family` row, so the PowerSync service sees
  the Vault secret's id and the KEK id (pointers, not the key). The streams
  never pass them on.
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
- **Push** (`push_device`, migration 0070, plan
  [0070](./exec-plans/active/0070-feast.md) slice 8). A device's address (an
  FCM token, or a Web Push endpoint and its keys) is written only through
  `push_device_register` (`SECURITY DEFINER`, the caller's own home and
  member; an id another sign-in owns is refused) and is never readable by a
  client: `authenticated` is granted a column list without `token` or
  `keys`, and the streams leave them out. A client may update only `rings`,
  on its own person's rows. Only `service_role` reads addresses
  (`push_devices_of`), and only for people who live in the home. The
  sender's keys (`FCM_SERVICE_ACCOUNT`, `VAPID_PRIVATE_KEY`) live only in
  the function secrets; the VAPID public key is public by design (a web
  build's define). `google-services.json` is not committed: the release
  workflow writes it from a GitHub secret. **`feast-ring` has no JWT
  check**: Postgres calls it with `FEAST_RING_SECRET`, compared in constant
  time, held in the function secrets and in Vault (`feast_ring_secret`, read
  only by `feast_rings_kick()`, `service_role`); without it every call is a
  401. A push carries a timer's words and the feast's name and ids, nothing
  else; nothing logs an address or a key (`_shared/no_secret_logs.test.ts`).
- **Standing up a real cloud project** (Supabase Cloud + PowerSync Cloud + Google
  OAuth), and the gotchas that bite — see [`cloud-setup.md`](./cloud-setup.md).

## Checklist when adding a table

- [ ] `household_id` column + FK: to `household` for a home's rows, to
      `family` for the household's shared rows
- [ ] RLS enabled with select/insert/update policies scoped to the caller's
      household: `household_id in (select my_home_ids())` for a home's rows,
      `in (select my_family_ids())` for the household's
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
