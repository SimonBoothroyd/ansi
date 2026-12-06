# Exec plan: a household of one's own, and moving between them

- **Status:** active (built on a branch, not on main, not shipped)
- **Owner:** agent
- **Roadmap step:** — (owner's ask)
- **Created:** 2026-11-29

## Goal

Each person can make one household of their own, join another with a code,
and move a phone between theirs from Account. A household started from
another shares its cookbook (one set of recipes and ingredients, edited from
either), keeps its own weeks, shopping, receipts and prices, and prints its
money in its own currency. A member can be left off new meals. The case behind
it: one of the two is moving abroad for a while and visits at Christmas.

## Acceptance criteria

- [x] A sign-up is never seated in someone else's household. One owned
      household per person.
- [x] Invite codes: one use, two days, one live per household, two seats,
      brute force paused.
- [x] Moving a phone waits for its uploads, re-syncs from empty, and never
      moves the person's other phones.
- [x] A household started from another shares its cookbook, and both
      kitchens' members read and write all of it; nothing is copied.
- [x] Base prices are per household (`ingredient_price`), and the last
      release's base-price writes still land.
- [x] A new meal lists the members who are here (the add sheet and Ask): a
      person away is off it, and moving a phone home for a visit puts them
      back on.
- [x] `household.currency`, chosen when a household is started, shown (not
      changeable) on Account, and printed everywhere a price
      is.
- [x] pgTAP (`households.sql`, `onboarding.sql`), Dart unit and widget tests
      (session, money, both repositories, the section), and the structure
      guards.
- [x] ADR-0019, the spec, SECURITY, cloud-setup, the board and the generated
      schema.
- [x] Simulator gate (`sim.yml`) on the branch, all twelve files green on
      `85e7e05` (run 47704030618). Provisioning now seats the partner by
      invite code.
- [ ] Migration `0062` on cloud, with the sync config deployed in the same
      run (the cookbook streams), then the second household's id added to
      `IMPORT_ALLOWED_HOUSEHOLDS`.
- [ ] Seen on a phone: create, move, invite, join, leave, currency.

## Approach

1. Migration `0062`: the columns, `household_session`, the invite tables,
   the six doors, the RLS anchor and the hook; the cookbook (its id, its RLS,
   the share link and the override fence); `ingredient_price`. The sync rules
   ship cookbook rows by the household's cookbook.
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
- 2026-11-29 — **A first build forked the recipes** under derived ids. Never
  shipped: replaced on 2026-12-06 (below).
- 2026-12-06 — **One cookbook, shared, never split** (owner: *"we should
  both be able to edit everything, consider i.e. same cook book. i don't
  think we'd ever want to bifurcate"*). The cookbook is a household id
  (`household.cookbook_id`), so the nine cookbook tables keep their column
  and the app files their rows under the cookbook id. No unshare.
- 2026-12-06 — **Prices move off the shared ingredient** to `ingredient_price`
  per household, because the two kitchens pay in different currencies.
- 2026-12-06 — **New meals list who is here** (owner, correcting a first
  reading: *"when she's visiting then she SHOULD be default added, not when
  abroad"*). Derived, not a setting: `household_member.here` follows the
  person's latest choice, so the phone's move is the only act. A switch
  built for an hour was taken out again.
- 2026-12-06 — **The currency is chosen once and only shown after**
  (owner: *"we shouldn't give the option to change currency, just show what
  currency is"*). The Account chips and the column's client grant are gone.
- 2026-12-06 — **No price crosses households** (owner: *"prices should not
  transfer countries, different countries will charge differently!"*).
  Already so: `ingredient_price` and receipts are per household.
- 2026-12-06 — **Sync by subquery, not a new claim.** Cookbook rows sync by
  `household_id IN (SELECT cookbook_id FROM household WHERE id = ..)`, so a
  token issued before the deploy still syncs everything. Checked on the local
  PowerSync service: Wren's Abroad phone receives Home's recipes and Abroad's
  week only.
- 2026-11-29 — **Money is one ambient value**, set only at the app root (a
  structure test holds it) and every widget below is marked dirty when it
  changes. Threading a currency through 40-odd format calls was the
  alternative.

- 2026-12-06 — **A receipt's date is read the household's way** (owner:
  *"fix the european receipt dates next"*). A slashed date whose numbers
  allow only one reading takes it; a dotted one is day-first; otherwise the
  household's currency decides (month-first in USD and CAD, day-first
  elsewhere), read by `import-receipt` with one more SELECT. Month names in
  six European languages.

## Notes / open questions

- European receipts print dates as `DD/MM` and `DD.MM`; the receipt reader
  was written for US paper. Fixed after `v0.43.0` (decision log).
- Health Connect's "what was sent" memory is per phone, not per member, so a
  phone that moves household may resend or skip a meal.
- A price set on this build is not seen by a phone still on the last release
  (it reads `ingredient.base_price_*`). Both phones update together.

## Step-done checklist

- [ ] Roadmap row updated.
- [x] `ARCHITECTURE.md`'s standing table matches reality for every area
      touched.
- [x] Simulator gate recorded here.
- [x] Tech-debt rows added for corners knowingly cut.
- [ ] Migration `0062` on cloud, with a ledger entry.
- [ ] `make ci` green.
