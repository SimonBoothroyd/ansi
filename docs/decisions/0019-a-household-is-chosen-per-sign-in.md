# ADR-0019 — A person owns one household, joins others by code, and each phone is in one

- **Status:** accepted (2026-11-29, Simon — owner's ask; supersedes
  [ADR-0006](./0006-sync-auth-and-onboarding.md)'s "join an existing household
  with room")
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

Asked, the owner chose that a new household starts as a **copy of the
recipes and the vocabulary**, that joining is by **invite code**, and that a
household keeps its **two seats**. The same answer asked for **another
currency**. Shops were already the household's own words (`receipt.store`, no
store table), so a new shop needed nothing.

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
6. **A new household is a fork.** `create_household(name, currency,
   fork_from)` copies ingredients, aliases, measures, books, sections,
   recipes, groups, lines and recipe measures, tombstones included, under ids
   derived from the new household and the old id (`md5`), so every reference
   (including a step's ref chips inside `recipe.steps`) is remapped without a
   lookup table. Weeks, shopping, receipts, leftovers and share links stay
   behind. A base price crosses only when the currency matches.
7. **Money is in the household's currency.** `household.currency` (ISO 4217,
   USD by default) is a synced column the app writes locally. Money stays
   integer minor units, so only two-decimal currencies are offered. The app
   prints every figure through one ambient value (`moneyCurrency`), set in one
   place from the household row. A change converts nothing and says so.

## Consequences

- The import allowlist (`IMPORT_ALLOWED_HOUSEHOLDS`) is per household, so a
  new household cannot import until its id is added (cloud-setup §3b).
- Switching costs a full re-sync of the household moved to. At this
  household's size that is seconds, and it is the only state the phone can be
  sure of.
- A sign-in opened before 0062 that the migration could not pin follows the
  person's latest choice at its next token. The app notices the claim change
  and moves, but writes still queued on that phone at that moment are refused
  under the new claim.
- Joining is invite-only, so the old "open a seat and sign in" route for a
  second member is gone. A member makes a code instead.
