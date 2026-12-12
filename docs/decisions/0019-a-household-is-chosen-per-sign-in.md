# ADR-0019 — A person owns one household, joins others by code, each phone is in one, and households can share a cookbook

- **Status:** **partly superseded 2026-12-11 by
  [ADR-0020](./0020-one-household-many-homes.md)**: a person is in one
  household with many homes, moving moves the account, and RLS checks the
  household rather than the claim (points 1, 3, 4, 6 and 8, and the
  phone-only move in 5). Accepted 2026-11-29 (Simon, owner's ask; supersedes
  [ADR-0006](./0006-sync-auth-and-onboarding.md)'s "join an existing household
  with room").
- **Companions:** [ADR-0006](./0006-sync-auth-and-onboarding.md) (the
  `household_id` claim, the access-token hook, onboarding as an RPC — all
  kept), [ADR-0017](./0017-a-cost-is-a-unit-price-never-an-allocation.md)
  (what a price is, now in the household's currency).

## Context

The cloud held one household with both people in it, and onboarding seated
any new sign-up in the first household with a free seat. Then one of the two
moved abroad for a while and needed a kitchen of her own, in euros, without
losing the shared one. The owner:

> *"I want the option for each user to create up to one household, the current
> only one is mine, which the other person is a member of. We should make it
> easy ish for people to swap."*

Asked, the owner chose that joining is by **invite code** and that a
household keeps its **two seats**, and asked for **another currency**. Shops
were already the household's own words (`receipt.store`, no store table), so
a new shop needed nothing. A first build copied the recipes into the new
household; the owner then ruled that the two kitchens cook the same food:

> *"we should both be able to edit everything, consider i.e. same cook book.
> i don't think we'd ever want to bifurcate"*

and that who a new meal is for follows where each person is:

> *"when she's visiting then she SHOULD be default added, not when abroad"*

> *"prices should not transfer countries, different countries will charge
> differently!"

## Decision

1. **Ownership.** `household_member.owns` marks the one live household a
   person made. A partial unique index holds "at most one". Leaving your own
   household is allowed only when nobody else is in it, and then it is
   deleted, which frees the slot.
2. **No automatic seat.** `ensure_onboarded` never seats a sign-up in
   someone else's household. A first sign-in gets a household of its own with
   the starter vocabulary. The only way into another household is
   `join_household(code)` with a code a member made
   (`create_household_invite`): eight characters from a 32-letter alphabet,
   one use, two days, one live code per household. Ten codes that match
   nothing in an hour pause that person's joins. The miss is counted by
   returning the refusal as data rather than raising, so it commits.
3. **Each sign-in is in one household.** The choice is stored per Supabase
   session (`household_session`, keyed by the token's `session_id`), with the
   person's latest choice on any device (`household_member.chosen_at`) as the
   default for a new sign-in. The access-token hook stamps the sign-in's
   household. `ensure_onboarded` pins a sign-in that has not chosen, so a
   choice made on one phone never moves another.
4. **RLS trusts the token while the caller is still a member.**
   `current_household_id()` answers the token's `household_id` claim if the
   caller is a live member there, else the sign-in's choice, else the default.
   A write a phone queued under its token therefore lands where it was made,
   whatever the person chose elsewhere since. `current_member_id()` names the
   caller's membership in that same household.
5. **The phone moves by re-syncing from empty.** `SessionController.
   switchHousehold` waits for this phone's queued writes to upload (refusing
   if they do not), lets the server record the choice, refreshes the token,
   clears the local database and takes the first-sign-in path. A token that
   arrives naming a different household than the phone holds (a sign-in that
   followed a choice made elsewhere) moves the phone the same way, and so
   does a reconcile that finds the cached household wrong. Moving is
   online-only, like the week-start flip.
6. **Households can share one cookbook.** `household.cookbook_id` names the
   household whose recipes, books, sections, groups, lines, recipe words,
   ingredients, aliases and measures a household uses: itself, or, for a
   household started from another (`create_household(.., p_share_from)`),
   that one's. It is set once and never changes, so a cookbook never splits.
   The nine cookbook tables keep their `household_id` column, which holds the
   cookbook's id, and their RLS reads `current_cookbook_id()`. Both kitchens'
   members read and write the whole cookbook. The sync rules ship cookbook
   rows by `household_id IN (SELECT cookbook_id FROM household WHERE id = ..)`,
   so no new claim is needed. The import and receipt functions match against
   `cookbook_of(household)`. Weeks, meals, shopping, leftovers, receipts,
   members and the currency stay the household's, and a week plans the
   cookbook's recipes.
7. **Prices are the household's.** Shops charge differently in different
   countries, so no price crosses between households, whatever the
   currency. A base price was a column on the ingredient, which is now
   shared. It moves to
   `ingredient_price` (household, ingredient, pack, store, `set_at`), one live
   row per household and ingredient by convention, the latest `set_at`
   winning, with no unique key (0011's doctrine). The last release still
   writes `ingredient.base_price_*`, and a trigger turns each such write into
   a price of the ingredient's own household.
8. **A new meal lists who is here.** `household_member.here` is true on the
   membership a person last chose (`choose_household`, whenever a phone
   moves, joins or starts a household) and false on their others. A new meal
   lists the members who are here, in the add sheet and in Ask's proposals.
   Someone abroad is off Home's new meals; moving a phone to Home for a visit
   puts them back on, and moving it back takes them off. It is server-written
   and no one sets it by hand. A meal planned for a visit before the visitor
   arrives lists them only if added.
9. **Money is in the household's currency, chosen once.**
   `household.currency` (ISO 4217; USD for every household made before) is
   chosen when a household is started and never changed: no client grant, no
   control. A new code would only relabel prices that were paid in the old
   one (owner: *"we shouldn't give the option to change currency, just show
   what currency is"*). Money stays integer minor units, so only two-decimal
   currencies are offered. The app prints every figure through one ambient
   value (`moneyCurrency`), set in one place from the household row.

## Consequences

- The import allowlist (`IMPORT_ALLOWED_HOUSEHOLDS`) is per household, so a
  new household cannot import until its id is added (cloud-setup §3b).
- Switching costs a full re-sync of the household moved to, cookbook
  included. At this size that is seconds, and it is the only state the phone
  can be sure of.
- A household cannot leave a shared cookbook. If the household that owns it
  is deleted, its cookbook rows stay and stay shared, because nothing reads
  the owning household's liveness.
- `ingredient.base_price_*` is read by nothing on this build and is dropped
  by a later migration, once no phone runs the last release.
- A sign-in opened before 0062 that the migration could not pin follows the
  person's latest choice at its next token. The app notices the claim change
  and moves, but writes still queued on that phone at that moment are refused
  under the new claim.
- Joining is invite-only, so the old "open a seat and sign in" route for a
  second member is gone. A member makes a code instead.
