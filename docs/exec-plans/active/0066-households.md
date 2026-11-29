# Exec plan: a household of one's own, and moving between them

- **Status:** active (built on a branch, not on main, not shipped)
- **Owner:** agent
- **Roadmap step:** — (owner's ask)
- **Created:** 2026-11-29

## Goal

Each person can make one household of their own, join another with a code,
and move a phone between theirs from Account. A new household can start as a
copy of the current one's recipes and ingredients, and prints its money in its
own currency. The case behind it: one of the two is moving abroad for a while.

## Acceptance criteria

- [x] A sign-up is never seated in someone else's household. One owned
      household per person.
- [x] Invite codes: one use, two days, one live per household, two seats,
      brute force paused.
- [x] Moving a phone waits for its uploads, re-syncs from empty, and never
      moves the person's other phones.
- [x] A new household forks recipes and vocabulary with every reference
      remapped, and drops prices when the currency differs.
- [x] `household.currency`, chosen on Account and printed everywhere a price
      is.
- [x] pgTAP (`households.sql`, `onboarding.sql`), Dart unit and widget tests
      (session, money, both repositories, the section), and the structure
      guards.
- [x] ADR-0019, the spec, SECURITY, cloud-setup, the board and the generated
      schema.
- [ ] Simulator gate (`sim.yml`) on the branch: provisioning now seats the
      partner by invite code.
- [ ] Migration `0062` on cloud, then the second household's id added to
      `IMPORT_ALLOWED_HOUSEHOLDS`.
- [ ] Seen on a phone: create, move, invite, join, leave, currency.

## Approach

1. Migration `0062`: the columns, `household_session`, the invite tables,
   the fork, the six doors, the RLS anchor and the hook.
2. The session's move (`switchHousehold`, the claim watcher, the reconcile).
3. The households door (`HouseholdsRepository`) and the Account section.
4. Currency: `core/money.dart` takes a `Currency`, the app root sets it.

## Decision log

- 2026-11-29 — **A new household is a copy of recipes and vocabulary**
  (owner). Weeks, shopping, receipts and leftovers start empty.
- 2026-11-29 — **Joining is by invite code; two seats stay** (owner).
- 2026-11-29 — **Currency per household, and shops need nothing new**
  (owner asked for both). Stores were already free words.
- 2026-11-29 — **The choice is per sign-in, not per person.** A per-person
  choice drags every phone along at its next token refresh, and PowerSync then
  syncs the new household under the old household id. Per sign-in, with the
  person's latest as the default, keeps each phone where it is.
- 2026-11-29 — **RLS trusts a member's token claim**, so a queued write lands
  where it was made rather than bouncing off a choice made elsewhere.
- 2026-11-29 — **Fork ids are derived (`md5(new household ‖ old id)`)**, so
  `recipe.steps`' ref chips remap with the same function as every foreign
  key. Tombstones are copied so no live row points at nothing. Recipes and
  recipe measures land live and are re-tombstoned after the lines, because the
  0017 and 0048 guards refuse a new line naming a retired one.
- 2026-11-29 — **Money is one ambient value**, set only at the app root (a
  structure test holds it) and every widget below is marked dirty when it
  changes. Threading a currency through 40-odd format calls was the
  alternative.

## Notes / open questions

- European receipts print dates as `DD/MM` and `DD.MM`. The receipt reader's
  date parser was written for US paper. Tracked in the tech-debt tracker.
- Health Connect's "what was sent" memory is per phone, not per member, so a
  phone that moves household may resend or skip a meal.

## Step-done checklist

- [ ] Roadmap row updated.
- [x] `ARCHITECTURE.md`'s standing table matches reality for every area
      touched.
- [ ] Simulator gate recorded here.
- [x] Tech-debt rows added for corners knowingly cut.
- [ ] Migration `0062` on cloud, with a ledger entry.
- [ ] `make ci` green.
