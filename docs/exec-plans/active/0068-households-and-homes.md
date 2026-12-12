# Exec plan: one household, many homes, and a household's own Claude key

- **Status:** active (the reader release is integrated on `plan/0068-reader`, not landed)
- **Owner:** agent (lanes), owner gates
- **Roadmap step:** — (owner's ask)
- **Created:** 2026-12-11
- **Model:** [`households-and-homes.md`](../../design-docs/households-and-homes.md) ·
  **Why:** [ADR-0020](../../decisions/0020-one-household-many-homes.md)

## Goal

A person is in one household and lives in one of its homes. Every phone
follows a move, and no queued edit is lost. A first sign-in starts a
household or joins one. Each household brings its own Claude key, sealed
under a functions-only KEK. The operator's allowlist and server key are
gone.

## Acceptance criteria

- [x] `family` exists with the old cookbook ids. Household RLS (the row's
      home or family is the caller's) replaces the claim comparison, and a
      queued write made before a move lands after it (pgTAP).
- [x] Every sign-in follows a move: it notices, stops syncing down, uploads,
      then re-syncs (Dart tests on the session). The parts are
      `core/sync/follow.dart`; the order is `SessionController._follow`; the
      tests are `follow_test.dart` and `session_test.dart` → *following a
      move*, against 0062's per-sign-in claim and the household RLS.
- [x] Account shows one household, its homes as rows (a tap moves you), and
      the household's acts on the header.
- [x] `set-claude-key` checks, seals (AES-256-GCM, the household id as
      additional data) and stores in Vault. The four functions open the key
      with the KEK. Two KEK slots, re-sealed on use, and an unreadable key
      reads *paste it again* (Deno tests).
- [x] A keyless Claude door opens the one how-to sheet; the Claude screen
      embeds the same widget (widget test: one source for the words).
- [x] No key, no decrypted value and no Anthropic header reaches a log or an
      error body (structural test). `vault.decrypted_secrets` and the key
      columns are closed to `authenticated` and `anon` (pgTAP).
- [ ] The owner's key is set in his household (pasted in Account →
      *Claude*), and `ANTHROPIC_API_KEY` and `IMPORT_ALLOWED_HOUSEHOLDS` are
      unset.
- [ ] The writer release:
  - [ ] the two-household guard;
  - [ ] one member row per person, with `lives_in`;
  - [ ] the claim from where you live;
  - [ ] the first-sign-in screen;
  - [ ] Start and Join with the leaving step, Add a home, Delete a home.
- [ ] The Shop counts in the home's priced pack.
- [ ] Docs: the spec, SECURITY, cloud-setup (§3b, §3c and a ledger entry per
      cloud run), ARCHITECTURE, the board's `account.html`, and the
      generated schema.
- [ ] The simulator gate (`sim.yml`) green on each release's branch.

## Approach: the ship order

Migration numbers are this plan's: **0063** (reader) and **0064** (writer),
then the next free number for the cleanup. 0063 is free on `origin/main`,
because the held branch's `0063_households_equal.sql` never landed or
reached cloud. Check `origin/main` before landing. If another plan has taken
a number, renumber here and in the lanes.

1. **The reader release** (lanes below). It is held untagged until [plan
   0069](./0069-tour-and-whats-new.md)'s tour is built, and ships with it, so
   homes arrives with its own tour (owner). Migration
   `0063_households_and_homes.sql`:
   - the surviving SQL of 0063 households-equal: no owners, no start cap,
     the invite naming its home;
   - `family` and its backfill, with the foreign keys re-pointed;
   - the household RLS, which only widens;
   - the key columns, and `my_household()`.

   The streams add `family`'s status columns. The functions add
   `set-claude-key` and the sealed lookup, and stop reading the server's key
   and the allowlist. The app
   adds the session's follow, the new Account, the Claude screen and the
   how-to sheet. v0.43 phones carry on.
   - **Owner gates:** set `CLAUDE_KEY_KEK_A` before the functions deploy;
     approve the cloud migration and stream deploy (`deploy-supabase`); and
     approve `gh workflow run` for `sim` and `ship`.
2. **The owner's key goes in; the server's goes.** There is no migration.
   Simon pastes his key in Account → *Claude*, which then reads `set · ends
   in …`. Then the operator unsets `ANTHROPIC_API_KEY` and
   `IMPORT_ALLOWED_HOUSEHOLDS`. There is no redeploy: no function reads
   either. Between the step-1 deploy and the paste, his household's Claude
   doors answer `no_key`.
   - **Owner gates:** pasting the key; unsetting the two secrets.
3. **Gate: every phone runs the reader release.** The owner's word.
4. **The writer release.** Migration `0064_one_household.sql`:
   - the guard, which names anyone in two households and refuses;
   - the member merge onto one row per person, re-pointing eaters and
     ticks, with a cloud backup first;
   - `lives_in` and the one-household index;
   - the hook stamping the lived-in home;
   - `ensure_onboarded` without the automatic household;
   - Start, Join (with a home), Add a home and Delete a home.

   The streams send members by family. The app adds the first-sign-in
   screen and the new doors.
   - **Owner gates:** the same as step 1, minus the KEK.
5. **Independent, after step 1:** the Shop counts in the home's priced pack.
   It is app-only.
6. **Cleanup, once no phone predates step 4.** Migration: drop
   `household_session`, `here`, `owns` and `ingredient.base_price_*`. The
   table renames are tech debt.

## Lanes for the reader release (step 1)

Parallel Opus lanes, each in its own worktree off `origin/main`. Fresh
worktrees run `make powersync-core` and `flutter pub get` first. The
contracts below are fixed up front, so lanes don't wait on each other's code.

**Contracts:**

- `family(id, ai_key_secret_id, ai_key_kek_id, ai_key_last4, ai_key_state,
  created_at, updated_at, deleted_at)`, where `ai_key_state` is one of
  `none | set | refused | no_credit | unreadable`. It syncs `id`,
  `ai_key_last4`, `ai_key_state` and `updated_at`.
- `my_household()` returns `{homes: [{id, name, currency, week_starts_on,
  members: [{id, name, here, me}]}], key: {state, last4}}`, where `me`
  marks the caller's own rows.
- Start and Join are one atomic call each: `start_new_household(name,
  currency)` and `join_other_household(code)`, each returning the home to
  move to.
- The functions' error `code`s: `no_key`, `key_refused`, `no_credit`, `busy`,
  `key_unreadable`.
- The local schema (`core/sync/schema.dart`) declares `family` with those
  three synced columns, and `household_member.lives_in` (text, the home's
  id), which arrives null until 0064 adds the server column and its stream
  entry. A phone notices a move by its own roster row (the `member_id`
  claim's): `lives_in` naming another home once the stream sends it, else
  `here` = 0. Either only makes it ask for a fresh token. It moves when that
  token's `household_id` names another home.

| Lane | Scope (files it owns) | Done when | Depends on |
|---|---|---|---|
| **A · schema** | `supabase/migrations/0063_*`; `supabase/tests/{households,onboarding,rls_household_isolation}.sql` and a new `claude_key.sql`; both stream YAMLs; `docs/generated/db-schema.md`; `docs/SECURITY.md`. Starts from the held branch's 0063 SQL (`git show plan/0067-households-equal:…`) | pgTAP green on an isolated stack (`ansiproof`); a write queued under one home's claim lands after a move to another home; Vault closed to clients; stream drift check green | — |
| **B · functions** | `supabase/functions/_shared/claude_key.ts` (seal, open, two slots, re-seal); `set-claude-key/`; the four functions switched to the lookup and the error codes; `_shared/auth.ts` without the allowlist; `config.toml`; `docs/cloud-setup.md` §3b; the function READMEs | Deno tests: seal/open round trip, the wrong household's additional data refuses, a previous-slot key is re-sealed, each Anthropic status maps to its code, the no-log structural test | A's column names (the contract); lands after A |
| **C · session** | `app/lib/core/sync/` (`session.dart`, `schema.dart` gaining `family`), their tests; `docs/design-docs/errors-and-sync-health.md` if any wording moves | the follow: notices its own row's `here` or a changed claim, stops sync, uploads, clears, re-syncs; unit tests for each step and for an offline phone | — |
| **D · account and Claude UI** | `app/lib/features/account/**` (the repository on `my_household()`, homes as rows, the Claude screen); a shared how-to widget under `app/lib/shared/`; the keyless entry in the four doors (`features/import`, `features/receipts`, the label read in `features/ingredients`, `features/ask`); `docs/product-specs/product-spec.md`; `docs/product-specs/board/account.html`; `ARCHITECTURE.md` | widget tests: homes as rows, a tap moves through `SessionController` (its signature unchanged), a keyless door opens the sheet, the Claude screen embeds the same widget; Forui only | the contracts; C's `schema.dart` for the family row (lands after C) |

**Lane A, as built** (on its branch, not yet on `main`):

- [x] `0063_households_and_homes.sql`: no owners and no start cap; the
      invite names its home; `family` backfilled one per cookbook id, with
      `household.cookbook_id` and the ten shared tables' foreign keys on it;
      every policy on `my_home_ids()`, `my_family_ids()` and, for
      `meal_eaten`'s writes, `my_member_ids()`; the four key columns;
      `my_household()`, whose members carry `me`; `start_new_household(name,
      currency)` and `join_other_household(code)`, each one transaction that
      leaves every home of the old household (a code for a home of one's own
      household leaves nothing; a code that matches nothing is counted and
      answers null); and four `service_role`-only doors for lane B:
      `claude_key_sealed(family)` → `(sealed, kek_id, state, last4)`,
      `claude_key_store(family, sealed, kek_id, last4)`,
      `claude_key_mark(family, state)` and `claude_key_clear(family)`.
- [x] pgTAP green from zero on `ansiproof`: every suite, with
      `claude_key.sql` and `start_and_join.sql` new and `households.sql`, `onboarding.sql` and
      `rls_household_isolation.sql` grown. `supabase db lint` is clean.
- [x] The upgrade over 0062-shaped data, built through v0.43's own calls on
      `ansiproof` and replayed with `ON_ERROR_STOP`. It covers a person with
      member rows in two homes of one household, a person in two households,
      and a deleted home. Then v0.43's calls over PostgREST:
      `ensure_onboarded`, `my_households` (`owns` false), `switch_household`,
      `create_household_invite` with no arguments, `create_household`,
      `join_household`, `leave_household`, `set_household_week_start`,
      `share_recipe`, `unshare_recipe` and the `recipe_share` read. An upsert
      queued in Lisbon lands after its person moves to Home, which 0062
      refused. An outsider and a tick as someone else are refused. `family`
      and the key doors answer 401/403 to `anon` and `authenticated`.
- [x] Vault and the key columns are closed to clients (pgTAP).
- [x] Both stream files send `family (id, ai_key_last4, ai_key_state,
      updated_at)`, and the drift check is green. A throwaway PowerSync on
      `ansiproof` served exactly those four columns, and the change after a
      store.
- [x] `docs/SECURITY.md` and `docs/generated/db-schema.md`.
- [ ] Landed on `main`.

**Lane B, as built** (on `plan/0068-b-functions`, based on lane A's branch;
not yet on `main`):

- [x] `_shared/claude_key.ts`: AES-256-GCM through WebCrypto, a fresh IV per
      seal, the family id as additional data; two equal KEK slots,
      `CLAUDE_KEY_KEK_A` and `CLAUDE_KEY_KEK_B`, each `k<N>:<base64>`, where
      **the higher `N` seals** and either opens (a secret cannot be read
      back, so a rotation writes the next KEK into the slot that does not
      seal rather than moving the old one); a key under the older KEK is
      re-sealed on use; a key no slot opens is marked `unreadable`. A
      missing KEK is a 500, never a mark.
- [x] `_shared/claude_key_rest.ts`: lane A's four doors over PostgREST as the
      service role, and the caller's household read **as the caller**
      (`household?id=eq.<claim>` under 0063's RLS), so `read-label` and `ask`
      gain no database seam.
- [x] `set-claude-key`: `{key}` checks with the free models list, then seals
      and stores (refused → 422 `key_refused`, nothing stored; busy → 503);
      `{remove: true}` clears. Answers `{key: {state, last4}}`. In
      `config.toml` and `deploy-supabase.yml` by name.
- [x] The four doors open the household's key in `_shared/claude_door.ts`:
      `no_key` and `key_unreadable` (403) before any model call; Anthropic's
      401/403 → `key_refused`, credit too low or a spend cap (a 429 whose
      `error.details.error_code` is `enforced_spend_limit_reached` or
      `contract_spend_limit_reached`) → `no_credit` (402), any other
      429/529 → `busy` (503), each a `code` beside `error` in the JSON body
      or the SSE
      `error` frame; the state is marked, and a later good call clears it.
      The key is blanked out of anything thrown.
- [x] No server key and no allowlist: no function reads
      `ANTHROPIC_API_KEY` or `IMPORT_ALLOWED_HOUSEHOLDS`
      (`_shared/no_operator_key.test.ts`), the Claude adapters take the key
      they are given and read no environment, and the per-door `auth.ts`
      files are gone. Only the eval runners' factory (`adapters/mod.ts`,
      imported by no function) reads the runner's own key.
- [x] `_shared/no_secret_logs.test.ts` (source) and
      `_shared/claude_doors.test.ts` (runtime, sentinel secrets through the
      real adapters over a fake fetch).
- [x] Docs: `cloud-setup.md` §3b, the function READMEs, `supabase/AGENTS.md`,
      `release.md` and `.env.local.template`.
- [ ] A run against a real stack (the REST doors and RLS read): not done in
      the lane; Docker was not running.
- [x] Local dev: a dev KEK in `.env.local` (the template shows how, without
      printing it), then Account → *Claude* or the one-line `set-claude-key`
      call in its README. No setup script.

**Lane C, as built** (on `plan/0068-c-session`, carried by lane D's
branch; not yet on `main`):

- [x] Every sign-in follows a move: a token naming another home, or its
      own roster row (`lives_in`, else `here` = 0) prompting a fresh token.
      It stops syncing down, uploads its queue by hand through the
      connector, confirms with a fresh token, then clears and re-syncs. A
      phone that cannot upload keeps working in the old home and retries;
      a refused write is dropped and reported as before.
- [x] The local schema gains `family` and `household_member.lives_in`; sync
      health runs a stall clock for a follow whose upload keeps failing.

**Owed to 0064** (the reader release does not do these):

- **A rejoin starts fresh.** In the reader, rejoining a home restores the
  old member row (`household_member` is unique on home and person).
- **No seat cap.** The reader keeps two seats per home.
- **The person merge**: one member row per person, re-pointing eaters and
  ticks, with `lives_in` and its stream entry (until then the phone reads
  `lives_in` as null and follows `here`).
- **The two-household guard**, which names anyone in two households and
  refuses.

**Must not run in parallel, or must not cross:**

- Only **A** writes a migration, a stream YAML or the generated schema.
- Only **C** edits `app/lib/core/sync/`. D calls the session and never
  edits it.
- Only **B** edits `supabase/functions/`.
- Each lane owns the doc files listed against it. Nobody else touches them.
- **Landing order:** A, then B and C in either order, then D. Each lane
  rebases on `origin/main` before it pushes `branch:main`. The simulator
  gate runs once, on the integrated `main`, before `ship`.

**Lane D, as built** (on `plan/0068-d-ui`, not yet on `main`):

- [x] `HouseholdsRepository` on `my_household()` (its members' `me` names
      the caller's rows): `household()`, `moveTo`, `addHome`,
      `startHousehold` (`start_new_household`), `joinHousehold`
      (`join_other_household`) and `makeInvite`. Start and Join are one
      atomic call each, then the session's move to the home it returns.
- [x] Account: the homes as rows (`you live here`, `Move here`; a tap goes
      through `SessionController.switchHousehold`, its signature unchanged),
      the household's four acts behind the header's `⋯`, and the ordinary
      leave confirm inside Start and Join, naming the deletion for the last
      one out.
- [x] `ClaudeKeyRepository`: the status from the local `family` row (null
      until it syncs), and `set-claude-key` with `{key}` or `{remove: true}`.
      Account's *Claude key* row and Account → Claude (`/account/claude`):
      status, an obscured write-only field, Remove, and the how-to.
- [x] `shared/claude_how_to.dart`: the one how-to widget, its sheet ending in
      *Set up in Account*, and `openClaudeDoor`, used by the four doors
      (the three import doors, *Scan a receipt*, *Read a label*,
      `showAskSheet`). A door opens as usual while the key is unknown.
- [x] The four remote repositories turn the five key codes, in a JSON
      refusal or a streamed `error` event, into the same sentences.
- [x] Widget and repository tests; the structure guards, `make analyze` and
      `make test` green.
- [ ] Landed on `main`, after A, B and C.

**Integration, as built** (`plan/0068-reader`: lane A's branch with B, then
D, merged in; not yet on `main`):

- [x] `make ci` green but for `scripts/tests/ship_test.sh`'s one case, which
      fails the same way on `origin/main` under macOS's BSD `sed`.
- [x] From zero on `ansiproof`: every migration, all pgTAP, and `supabase db
      lint` clean.
- [x] End to end on `ansiproof` with the functions served and a throwaway
      KEK: the four Claude doors answer `no_key`; `set-claude-key` over the
      real key doors, with Anthropic's models list stubbed, refuses a bad
      key and stores a good one (`family` reads `set` and its last four);
      the key opens from Vault, a 401 marks it `refused`, a spend-cap 429
      `no_credit`, a 529 leaves it, a good call clears it, a second slot
      re-seals it and a lost KEK reads `unreadable`; Start and Join over
      PostgREST leave the old household in one call; v0.43's RPCs answer.
- [x] A throwaway PowerSync on `ansiproof` sent a phone its `family` row
      with exactly the four columns, and the change after a store.
- [ ] The app against this server, and the simulator gate.

## Decision log

- 2026-12-12 — **The sim's import files read their household as keyed.**
  The first `sim` run of the reader (49015295225) failed `import` and
  `peanut_stir_fry` at their first step: a provisioned household has no key,
  so *import one* opened the how-to sheet. No function runs in the sim and
  the import repository is already the local canned one, so the key is
  stood in for at the same seam (`claudeKeyProvider` reads `set`) rather
  than with a KEK and a sealed key nothing would open. Replay is untouched:
  the sim never reaches it.
- 2026-12-11 — **One household per person, many homes** (owner; ADR-0020).
  A design pass on cookbook ownership came first. It covered a kitchen per
  household, cookbooks with their own members, and per-home layers, and the
  owner chose "extend household", then one household at a time.
- 2026-12-11 — **The held 0067 plan is folded in, and its branch retired.**
  Its surviving SQL (no owners, no start cap, the invite naming its home)
  seeds lane A's 0063. Its Account sheet is replaced by homes-as-rows, so
  rebasing its app half would build a screen only to re-cut it. After lane A
  lands, delete `plan/0067-households-equal` and its worktree. Its plan file
  never reached `main`.
- 2026-12-11 — **RLS checks the household, not the claim**, so a move never
  refuses another phone's queued writes.
- 2026-12-12 — **The owner pastes his key in the app** (owner's ruling: "I
  paste my key in the app"). No adoption path is built: the functions never
  read the server's key, and it is unset after the paste.
- 2026-12-12 — **The KEK slots are `CLAUDE_KEY_KEK_A` and `_B`**, equal
  names, because a secret cannot be read back and so cannot be moved: the
  higher id seals, whichever slot holds it.
- 2026-12-11 — **Envelope encryption**: a functions-only KEK over Vault, the
  household id as additional data, two KEK slots re-sealed on use.
- 2026-12-11 — **Sign-up stays off.** The operator keeps creating accounts.
- 2026-12-11 — **No merge logic for two households**, only a guard.
- 2026-12-11 — **The key's database half is four `service_role` doors**
  (lane A). Only lane A writes SQL, so the store, read, mark and clear live
  in 0063, and lane B calls them rather than touching Vault directly.
- 2026-12-11 — **The reader keeps two seats per home** (lane A). ADR-0020
  drops the cap, which belongs with *Join with a home* in 0064.
- 2026-12-11 — **The last live home out takes the household and its key**
  (lane A). `leave_household` soft-deletes the `family` row and deletes its
  Vault secret, so no key outlives the people who set it.
- 2026-12-11 — **`family` is published whole** (lane A). The streams' column
  list keeps the Vault secret's id and the KEK id off phones. The PowerSync
  service still sees both, as pointers that open nothing (SECURITY.md).

## Notes / open questions

- Whether any member has rows in two homes of one household on cloud is
  unknown until a read-only check before step 4. The merge handles it either
  way.
- Health Connect's "what was sent" memory is per phone, so a phone that
  follows a move may resend or skip a meal (carried over from 0066).
- A local dev stack needs a dev KEK in the functions' uncommitted env file;
  the developer then sets their key through Account → *Claude* or one
  `set-claude-key` call. There is no setup script.

## Step-done checklist

- [ ] Roadmap row updated.
- [ ] `ARCHITECTURE.md`'s standing table matches reality for every area
      touched.
- [ ] `app/AGENTS.md` "Current focus" and command list still true.
- [ ] Simulator gate (`sim.yml`) recorded here for each release.
- [ ] Tech-debt rows added: the table renames, and dropping
      `household_session`, `here`, `owns` and `ingredient.base_price_*`.
- [ ] Migrations 0063 and 0064 on cloud, each with a `cloud-setup.md`
      ledger entry, and the KEK set and both old secrets unset, recorded
      there.
- [ ] `make ci` green.
