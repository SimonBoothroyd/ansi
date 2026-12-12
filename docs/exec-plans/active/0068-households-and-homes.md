# Exec plan: one household, many homes, and a household's own Claude key

- **Status:** active (planned, not started)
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

- [ ] `family` exists with the old cookbook ids. Household RLS (the row's
      home or family is the caller's) replaces the claim comparison, and a
      queued write made before a move lands after it (pgTAP).
- [x] Every sign-in follows a move: it notices, stops syncing down, uploads,
      then re-syncs (Dart tests on the session). The parts are
      `core/sync/follow.dart`; the order is `SessionController._follow`; the
      tests are `follow_test.dart` and `session_test.dart` → *following a
      move*, against 0062's per-sign-in claim and the household RLS.
- [x] Account shows one household, its homes as rows (a tap moves you), and
      the household's acts on the header.
- [ ] `set-claude-key` checks, seals (AES-256-GCM, the household id as
      additional data) and stores in Vault. The four functions open the key
      with the KEK. Two KEK slots, re-sealed on use, and an unreadable key
      reads *paste it again* (Deno tests).
- [x] A keyless Claude door opens the one how-to sheet; the Claude screen
      embeds the same widget (widget test: one source for the words).
- [ ] No key, no decrypted value and no Anthropic header reaches a log or an
      error body (structural test). `vault.decrypted_secrets` and the key
      columns are closed to `authenticated` and `anon` (pgTAP).
- [ ] The server's key is adopted into the owner's household, and
      `ANTHROPIC_API_KEY` and `IMPORT_ALLOWED_HOUSEHOLDS` are unset.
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

1. **The reader release** (lanes below). Migration
   `0063_households_and_homes.sql`:
   - the surviving SQL of 0063 households-equal: no owners, no start cap,
     the invite naming its home;
   - `family` and its backfill, with the foreign keys re-pointed;
   - the household RLS, which only widens;
   - the key columns, and `my_household()`.

   The streams add `family`'s status columns. The functions add
   `set-claude-key`, the sealed lookup, and the one-time adoption. The app
   adds the session's follow, the new Account, the Claude screen and the
   how-to sheet. v0.43 phones carry on.
   - **Owner gates:** set `CLAUDE_KEY_KEK` before the functions deploy;
     approve the cloud migration and stream deploy (`deploy-supabase`); and
     approve `gh workflow run` for `sim` and `ship`.
2. **The server's key moves.** There is no migration. The owner uses one
   Claude feature, and Account → *Claude* reads `set · ends in …`. Then the
   operator unsets `ANTHROPIC_API_KEY` and `IMPORT_ALLOWED_HOUSEHOLDS`.
   There is no redeploy: without the server's key the lookup has only the
   household's.
   - **Owner gate:** unsetting the two secrets.
3. **Gate: every phone runs the reader release.** The owner's word.
4. **The writer release.** Migration `0064_one_household.sql`:
   - the guard, which names anyone in two households and refuses;
   - the member merge onto one row per person, re-pointing eaters and
     ticks, with a cloud backup first;
   - `lives_in` and the one-household index;
   - the hook stamping the lived-in home;
   - `ensure_onboarded` without the automatic household;
   - Start, Join (with a home), Add a home and Delete a home.

   The streams send members by family. The functions delete the adoption
   path. The app adds the first-sign-in screen and the new doors.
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
  members: [{id, name, here}]}], key: {state, last4}}`.
- The functions' error `code`s: `no_key`, `key_refused`, `no_credit`, `busy`,
  `key_unreadable`.
- The local schema (`core/sync/schema.dart`) declares `family` with those
  three synced columns, and `household_member.lives_in` (text, the home's
  id). A phone notices a move by its own roster row (the `member_id`
  claim's): `lives_in` naming another home once the stream sends it, else
  `here` = 0. Either only makes it ask for a fresh token. It moves when that
  token's `household_id` names another home.

| Lane | Scope (files it owns) | Done when | Depends on |
|---|---|---|---|
| **A · schema** | `supabase/migrations/0063_*`; `supabase/tests/{households,onboarding,rls_household_isolation}.sql` and a new `claude_key.sql`; both stream YAMLs; `docs/generated/db-schema.md`; `docs/SECURITY.md`. Starts from the held branch's 0063 SQL (`git show plan/0067-households-equal:…`) | pgTAP green on an isolated stack (`ansiproof`); a write queued under one home's claim lands after a move to another home; Vault closed to clients; stream drift check green | — |
| **B · functions** | `supabase/functions/_shared/claude_key.ts` (seal, open, two slots, re-seal, adoption); `set-claude-key/`; the four functions switched to the lookup and the error codes; `_shared/auth.ts` keeping the allowlist only for adoption; `config.toml`; `docs/cloud-setup.md` §3b; the function READMEs | Deno tests: seal/open round trip, the wrong household's additional data refuses, a previous-slot key is re-sealed, each Anthropic status maps to its code, the no-log structural test | A's column names (the contract); lands after A |
| **C · session** | `app/lib/core/sync/` (`session.dart`, `schema.dart` gaining `family`), their tests; `docs/design-docs/errors-and-sync-health.md` if any wording moves | the follow: notices its own row's `here` or a changed claim, stops sync, uploads, clears, re-syncs; unit tests for each step and for an offline phone | — |
| **D · account and Claude UI** | `app/lib/features/account/**` (the repository on `my_household()`, homes as rows, the Claude screen); a shared how-to widget under `app/lib/shared/`; the keyless entry in the four doors (`features/import`, `features/receipts`, the label read in `features/ingredients`, `features/ask`); `docs/product-specs/product-spec.md`; `docs/product-specs/board/account.html`; `ARCHITECTURE.md` | widget tests: homes as rows, a tap moves through `SessionController` (its signature unchanged), a keyless door opens the sheet, the Claude screen embeds the same widget; Forui only | the contracts; C's `schema.dart` for the family row (lands after C) |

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

- [x] `HouseholdsRepository` on `my_household()`: `household()`, `moveTo`,
      `addHome`, `startHousehold`, `joinHousehold`, `makeInvite`. Start and
      Join call `create_household` or `join_household`, then
      `leave_household` for each old home (best-effort; a home with no row
      of the person's refuses). A code for one of the household's own homes
      leaves nothing.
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

## Decision log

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
- 2026-12-11 — **The server's key is adopted inside the functions**, so
  nobody handles it, rather than pasted in the app or moved through a
  service-role function mode.
- 2026-12-11 — **Envelope encryption**: a functions-only KEK over Vault, the
  household id as additional data, two KEK slots re-sealed on use.
- 2026-12-11 — **Sign-up stays off.** The operator keeps creating accounts.
- 2026-12-11 — **No merge logic for two households**, only a guard.

## Notes / open questions

- A keyless door opens the how-to before any function call, so step 2's
  adoption of the server's key needs one call that gets past it: either the
  owner pastes a fresh key of his own instead, or the door lets `none`
  through for the reader release. Owner's call.
- `set-claude-key`'s remove body (`{remove: true}`) and the key codes riding
  in `{error, code}` (and a streamed `error` event's `code`) are lane D's
  reading of the contract; lane B confirms or the client changes in one
  place each.

- Whether any member has rows in two homes of one household on cloud is
  unknown until a read-only check before step 4. The merge handles it either
  way.
- Health Connect's "what was sent" memory is per phone, so a phone that
  follows a move may resend or skip a meal (carried over from 0066).
- A local dev stack needs a dev KEK in the functions' uncommitted env file,
  set up by a script that then seals the developer's key through
  `set-claude-key`.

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
