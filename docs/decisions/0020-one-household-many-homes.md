# ADR-0020 — A person is in one household, which shares its food across its homes; moving moves the account; each household brings its own Claude key

- **Status:** accepted (2026-12-11, Simon: *"Signed off, plan it"*).
  Supersedes [ADR-0019](./0019-a-household-is-chosen-per-sign-in.md)'s
  ownership (1), per-sign-in choice (3), claim-trusting RLS (4), the
  phone-only move (5), cookbook sharing between households (6) and `here` (8).
  Its invite codes (2), its re-sync on a move (5), its per-household prices (7)
  and its currency chosen once (9) stand, now per home.
- **Model:** [`design-docs/households-and-homes.md`](../design-docs/households-and-homes.md).
- **Plan:** [0068](../exec-plans/active/0068-households-and-homes.md).
- **Amended** (2026-12-12, Simon: *"I paste my key in the app"*): the
  server's key is not adopted by the functions (11).
  The KEK lives in two slots, `CLAUDE_KEY_KEK_A` and `CLAUDE_KEY_KEK_B` (9).

## Context

v0.43 let a person own one household, join others by code and move each
phone between them. A household started from another shared its cookbook.
The equal-members follow-up (held, never shipped) took away owners and the
start cap. Then cookbook sharing proved, in the owner's words, *"a lot more
involved"*: what does a household plan from when a person is in several
cookbooks? A design pass laid out one kitchen per household, several
cookbooks with ingredient matching, and a separate vocabulary. The owner
then reframed it:

> *"maybe the thing here isn't to 'create home', but 'extend household', and
> in that case base ingredients and cookbook are shared? you can still move
> back and forth easily between ... create household then effectively starts
> fresh with nothing shared"*

and then simplified it further:

> *"i change my mind - you can only be part of one household at a time"*

Earlier rulings that still hold:

> *"you can only ever 'live' in one."* · *"if you move abroad you create a new
> one and 'move' there. when you visit home you move there, then when you go
> back you move back."* · *"leave household means i don't want to be part of
> this household any more and is different from moving, and all user data
> for that household is deleted"* · *"if you're the only member of a
> household, rather than 'leave' you can only 'delete', and that likewise
> deletes the full household"*

## Decision

1. **A household is people, their shared food, and one or more homes.**
   Recipes, books, sections, lines, recipe measures, ingredients, aliases,
   measures, favourites and share links are the household's. A **home** holds
   weeks, meals, a week's edits, Shop, leftovers, receipts, the receipt
   memory, prices and their packs, stores, currency and week start. A
   household has no name of its own; it is shown by its homes.
2. **A person is in exactly one household** and lives in exactly one of its
   homes. Members are equal: no owners, no cap, and nobody removes another
   (*"no not currently"*).
3. **Moving moves the account** (*"the account"*). The token's claim names
   the home the person lives in. Every sign-in follows: it notices, stops
   syncing down, uploads its queue, then re-syncs.
4. **RLS asks "is this row in the caller's household?"**, not whether it
   matches the claim. A queued edit therefore lands where it was made after
   a move. The claim only decides what syncs. The one edit that can be lost
   is one still queued on another phone after its person leaves the
   household.
5. **Add a home** extends the household. **Start a household** (a fresh one,
   with the starter ingredients) and **Join with a code** (the joiner picks a
   home, defaulting to the inviter's) both take the person out of their
   current household. There is no Leave door and no Delete-household door.
   The last one out deletes the household, in an ordinary confirm.
   Everything is soft-deleted, and a rejoin starts fresh.
6. **Delete a home** is allowed only when nobody lives there and it is not
   the last home.
7. **A first sign-in chooses** *Start a household* or *Join with a code*.
   `ensure_onboarded` no longer makes one.
8. **Sign-up stays off** (*"Off, as today"*). The operator still creates each
   account.
9. **Each household brings its own Claude key**, set in the app. It is
   sealed with AES-256-GCM under a key-encryption key that lives only in the
   function secrets, with the household id as additional data, and the
   ciphertext is stored in Vault (*"i need this to be secure given how
   sensitive this is"*). It is write-only from the client and shown by its
   last four characters. The KEK lives in two slots, `CLAUDE_KEY_KEK_A` and
   `CLAUDE_KEY_KEK_B`, each with a `k<N>` id: the higher id seals, either
   opens, and a rotation writes into the slot that doesn't seal. The id
   beside each ciphertext names its KEK, and a key under the lower id is
   re-sealed as it is used.
10. **With no key, a Claude door stays visible**, opens one shared how-to
    sheet, and links to Account (*"when no key is set we can have a popup
    show how to enable, and similar on the screen where you can add the
    token"*). This replaces `IMPORT_ALLOWED_HOUSEHOLDS`.
11. **The server's key goes** (*"migrate to my household then remove it
    entirely"*, then *"I paste my key in the app"*). The owner pastes his
    key under Account → *Claude*, like any household. Then the operator
    unsets `ANTHROPIC_API_KEY` and `IMPORT_ALLOWED_HOUSEHOLDS`. The functions
    never adopt the server's key.
12. **Per-home differences stay layers on the shared food.** The Shop counts
    in the home's priced pack. A local stand-in is *Edit for this week*. A
    standing per-home version of a recipe waits until weekly swaps prove
    tiresome.

## Ruled questions

| Question | Ruling |
|---|---|
| How Account shows households | one household; homes are the rows, a tap moves; the household's acts on the header |
| Seats | no cap |
| Leave | soft-deleted; a rejoin starts fresh |
| Your only household | you always have one, so leaving happens only inside Start or Join |
| Where a joiner lives | they pick a home, defaulting to the inviter's |
| The last home | can't be deleted |
| A new household's ingredients | the starter vocabulary |
| Removing a member | no |
| Move: phone or account | the account |
| The server's Claude key | the owner pastes his key in the app, then both secrets are unset |
| Sign-up | off, as today |
| A Claude door with no key | visible, explains, links to Account, with a how-to sheet |
| Someone in two households at the migration | not the case today; a guard refuses, with no merge logic |
| Key storage | envelope: a functions-only KEK over Vault |

## Alternatives rejected

- **A cookbook as its own thing with members, full or read-only.** A
  household couldn't cook from a cookbook it could only read, and planning
  from several cookbooks breaks the Shop, prices and receipts, which key on
  one vocabulary. Sharing with another household is left for later, as
  read-only and copy-out.
- **A copy of the recipes per home.** Every fix would be made twice, and the
  copies drift apart. Homes that cook the same food are one household.
- **Many households per person.** The owner reversed it. One household
  removes the per-sign-in choice, the household picker and the Leave door.
- **Per-sign-in choice with claim-trusting RLS** (ADR-0019). A move made
  elsewhere refused another phone's queued writes.
- **Invite-gated or open sign-up.** Open is safe for cost once keys are
  per household, but not for abuse: rows, share-page spam, and custody of
  strangers' data. The owner kept sign-up off.
- **Vault alone.** The database alone could decrypt. Envelope encryption
  needs both the database and the function secrets.

## Consequences

- **Who can read a key.** Only someone who holds both the database and the
  function secrets: the operator, anything that can deploy functions
  (including the `deploy-supabase` token, so anyone who can land on `main`
  and run it), and Supabase. A dump, a database password, read-only SQL or a
  leaked secrets list gets nothing. A structural test keeps keys out of
  logs, and a pgTAP test keeps Vault and the key columns from clients.
- **Losing the KEK** makes every household paste its key again. The status
  says so, and nothing else is lost.
- **The operator's per-person steps** drop to creating the account, adding
  the Google test user, and, for Android, the Play testers list. Both
  allowlist steps and the server's key are gone, and a new secret,
  `CLAUDE_KEY_KEK_A`, is set once (`_B` only for a rotation).
- **Readers ship before writers.** The household RLS and `family` land
  first, and only widen, so v0.43 phones carry on. The claim from where you
  live, the member merge and the new doors wait until every phone runs the
  reader release.
- The tables keep their names (`household` is a home, `family` is the
  household) until no phone reads the old ones. Renaming them is debt.
