# Households and homes: who owns what, and what each act does

**Status: proposed.** This is the model the owner chose. It is not built yet.
It supersedes parts of
[ADR-0019](../decisions/0019-a-household-is-chosen-per-sign-in.md) and of the
held households-equal branch (§7). Owner rulings are quoted where a rule
comes from him, and §9 holds what is still open. Once it is built, the quotes
and questions move to an ADR and a plan, and this file keeps only the model.

> *"maybe the thing here isn't to 'create home', but 'extend household', and
> in that case base ingredients and cookbook are shared? you can still move
> back and forth easily between ... create household then effectively starts
> fresh with nothing shared"*

The model in five lines:

1. A **household** is its people plus the food that is the same wherever it
   is cooked: recipes, books, ingredients, aliases and measures. Members are
   equal, with no cap.
2. A **home** is where a household cooks: its weeks, meals, Shop, leftovers,
   receipts, prices, stores, currency and week start. A household has one or
   more homes.
3. A person lives in exactly one home. **Move** is the everyday act. It
   moves the account, so every phone follows, and no queued edit is lost
   (§4).
4. **Add a home** extends a household and shares its food. **Create a
   household** starts fresh and shares nothing.
5. **Leave** takes you out of every home of a household and soft-deletes
   your rows there. **Delete** a home only when nobody lives there; delete a
   household only as its last member.

---

## 1. Nouns

| Noun | One sentence | In the schema today |
|---|---|---|
| **Person** | One Google account, the only identity. | `auth.users` |
| **Sign-in** | One session on one phone or browser. It shows the home its person lives in. | a Supabase session |
| **Household** | People plus their shared food: recipes, books, sections, ingredients, aliases, measures. | no row of its own: `household.cookbook_id` groups its homes |
| **Home** | Where a household cooks: weeks, meals, Shop, leftovers, receipts, prices, stores, currency, week start. | a `household` row |
| **Member** | A person in a household. Their name and usual portion are the same in every home. | one `household_member` row per home |
| **Lives in** | The one home a person lives in. New meals there list the people who live there. *"you can be part of multiple households. you can only ever 'live' in one."* | `household_member.here` |
| **Recipe** | A title, steps and lines. Its lines point at the household's ingredients and recipes. | `recipe` and its children |
| **Ingredient** | One row of the household's vocabulary, with its aliases (other names) and measures (`tin (400 g)`). | `ingredient`, `ingredient_alias`, `ingredient_measure` |
| **Price** | What one home pays for an ingredient, in that home's currency and pack. | `ingredient_price` |
| **Receipt** | What one home paid at a shop. Its lines point at the household's ingredients. | `receipt`, `receipt_line` |
| **Week, meal, Shop, leftover** | One home's plan, its shopping list and ticks, and what is in its fridge and freezer. | per `household` row |
| **Share link** | One recipe as a public read-only page for anyone with the link. | `recipe_share` |

The schema's words lag the app's: a `household` row is a home. §7 adds a
`family` row for the household, and renaming tables is later debt. **The app
says household and home, never family.**

## 2. Who owns what

| Data | Owner | Who may do what |
|---|---|---|
| Recipes, books, sections, groups, lines, recipe measures | household | every member: everything |
| Ingredients, aliases, measures | household | every member: everything |
| Favourites (`recipe.favorite`) | household | every member; a favourite is everyone's |
| Share links | household | every member makes and revokes |
| The household's name; its member list | household | every member; nobody removes another (§9 Q6) |
| A member's name and usual portion | person, within the household | edited from the roster, the same in every home |
| Where a person lives (`here`) | person | only the server writes it, on Move |
| Who ate what (`meal_eaten`) | person, within a home | only that person ticks; the home reads |
| A home's name and week start; currency (shown, never changed) | home | every member of the household |
| Weeks, meals, a week's edits (`week_recipe_line_override`) | home | every member of the household |
| Shop entries and ticks | home | every member of the household |
| Leftovers, cookings | home | every member of the household |
| Receipts, and the receipt memory read from them | home | every member of the household |
| Prices, and the pack each is for | home | every member of the household |
| Invite codes | household | every member makes one; one use, two days |
| USDA reference | nobody (server only) | nothing |

**Every member may act in every home of their household**, not only the one
they live in. Living somewhere decides what your phones show and who new
meals list. It does not decide what you may edit. §4 depends on this.

Week start is per home. It is a column on the `household` row today, and
`set_household_week_start` re-keys only that row's weeks. Two homes in two
countries may start their weeks on different days.

## 3. Verbs

There is one door for each act. "Online" means the act needs the server.

### Create a household
- **Who:** anyone. There is no cap.
- **Door:** Account → *Create a household*.
- **Data:** a household with a name, and a first home with a name and a
  currency (chosen once). You are its only member and you move there. It
  shares nothing: the recipes are empty, and the ingredients are a fresh copy
  of the starter vocabulary (§9 Q5). Your other households keep you, as
  someone living elsewhere.

### Add a home
- **Who:** any member.
- **Door:** the household's group in Account → *Add a home*.
- **Data:** a home with a name and a currency (chosen once), on the week
  start of the home you are in. Every member gets a place in it, living
  elsewhere, except you: you move there. Weeks, Shop, receipts, leftovers and
  prices start empty. Recipes and ingredients are the household's, so they
  are already there.

### Invite and join
- **Who:** any member makes a code. Anyone signed in types it.
- **Door:** the household's group → *Invite someone*. The joiner uses
  Account → *Join with a code*.
- **Data:** the joiner becomes a member with a fresh place in every home
  (ruled: a rejoin starts fresh), and picks the home they live in (§9 Q2).
  Their account moves there. There is no cap on members (ruled).

### Move (live here)
- **Who:** a member. Online.
- **Door:** tap a home → *Move here*.
- **Data:** `here` moves to your place in that home and off every other row
  you have, in any household. That is the account's move: **"the account"**,
  not the phone. This phone uploads its changes and re-syncs. Your other
  phones follow (§4). Nothing else changes. *"if you move abroad you create a
  new one and 'move' there. when you visit home you move there, then when you
  go back you move back."* Under this model, "create a new one" is **Add a
  home**.

### Leave a household
- **Who:** a member of a household with other members, if it is not your
  only household (ruled: you always live somewhere). *"leave household
  means i don't want to be part of this household any more and is different
  from moving, and all user data for that household is deleted"*
- **Door:** the household's group → *Leave*. An ordinary confirm, which
  never claims the leave can't be undone: *Leave Oak Road? Your name, your
  ticks and your place on its meals go, in every home. Its recipes, weeks,
  Shop and receipts stay with the others.*
- **Data:** your rows there are soft-deleted (ruled), and a rejoin starts
  fresh. Shared rows stay. If you lived in one of its homes, your account
  moves to a home of another household (§9 Q3).

| Goes (yours, in every home of it) | Stays (the household's or a home's) |
|---|---|
| your `household_member` rows: name, portion, `here` | recipes and ingredients you wrote |
| your `meal_eaten` ticks | weeks and meals you planned |
| live codes you made for it | Shop entries, receipts, prices and leftovers you added |

No shared row records who wrote it, so there is nothing else of yours to
find. A meal you were an eater of counts you as one portion, as an eater the
roster no longer holds does today.

### Delete a home
- **Who:** any member, when **nobody lives there**, and never the
  household's last home (§9 Q4).
- **Door:** tap a home → *Delete …*. An ordinary confirm.
- **Data:** the home and its weeks, meals, Shop, leftovers, receipts and
  prices are soft-deleted (restorable by hand). The members' places in it go
  too. The household's recipes and ingredients are untouched.

### Delete a household
- **Who:** its last member, and not if it is your only household (ruled).
  *"if you're the only member of a household, rather than 'leave' you can
  only 'delete', and that likewise deletes the full household"*
- **Door:** the household's group → *Delete …*, in place of *Leave*.
- **Data:** every home and every shared row are soft-deleted, restorable by
  hand. Your account moves as it does on Leave.

## 4. Moving moves the account

**The rule.** The token's `household_id` claim names the home the person
lives in, not a per-sign-in choice. So every sign-in shows the same home.
`household_session` falls out of use.

**The problem.** Phone B is offline with edits queued in Oak Road. On phone
A, the person moves to Lisbon. When B comes online, its next token names
Lisbon. Today, RLS checks a home row against the claim, so B's Oak Road
writes would be refused under the new claim and lost.

**The answer: writes check membership; the claim only decides what syncs.**
A home's rows may be written by any member of its household, wherever that
member lives, and the household's rows likewise. A queued write lands where
it was made, whatever the claim says now. This is §2's rule, and it widens
nothing in practice: a member could move to that home and make the edit
anyway. A person who has *left* is refused, which is right.

**How a phone follows.**

1. **It notices.** The phone syncs its home's roster, including its own row.
   When the person moves elsewhere, that row's `here` turns false and
   reaches B by sync, under B's old claim, while B is still connected. A
   token that arrives naming another home is the same signal; the claim
   watcher of ADR-0019 already acts on it.
2. **It stops syncing down** before it accepts the new claim, so the new
   home's rows never land in a database that holds the old one.
3. **It uploads its queue.** This succeeds under membership RLS, whichever
   token it uses.
4. **It clears and re-syncs** the new home behind the connecting screen, as
   a move does today.

An offline phone keeps working in the old home until it comes back. Its
edits upload, and then it follows. A write the server refuses for its own
reasons is reported as today
([errors-and-sync-health](./errors-and-sync-health.md)); a move never drops
it silently.

**Old phones** (v0.43: per-sign-in choice, claim RLS) stay correct, because
the server changes in the right order (§7):

- The membership RLS ships first. It only widens, so old phones' writes
  still land.
- When the hook later stamps the lived-in home, an old phone already moves
  on a changed claim (ADR-0019 point 5), and its queued writes now land.
- Its *Move here* calls `choose_household`, which then moves the account.
- The doors whose meaning changes (*Start your own household*, *Leave*) are
  why the writer release waits for every phone to update.

## 5. What differs between two homes

The case: Sam and Wren live in Oak Road, in dollars. Wren adds Lisbon, in
euros, and moves there. She moves back when she is at Oak Road. Both homes
cook the same food. The owner: *"i guess prices will differ, same with
brands"*.

| Thing | Belongs to | Where it is |
|---|---|---|
| Price, store, currency, a receipt's date order | home | `ingredient_price`, `receipt.store`, `household.currency` (built) |
| What a printed receipt name means (`TOMATE TRITURADO`) | home | the receipt memory reads only the home's own receipt lines and writes no alias (built) |
| Week start | home | `household.week_starts_on` (built) |
| **The pack you buy** (`tin (400 g)` vs `can (15 oz)`) | home | both are measures on the shared ingredient; which one you buy is the home's (gap 1) |
| **A local stand-in** (Mutti passata for Rao's) | home, for a week | *Edit for this week*, the week's variant (built; gap 2) |
| Names (`courgette` / `zucchini`) | household | one name, the other an alias, so search, import and matching find both |
| Density, piece weight, macros, shelf life, aisle | household | the ingredient and the recipe |
| Method, servings, yield; favourites | household | the recipe |

- **Gap 1, the pack.** The Shop counts in the pack the recipe line names, so
  Lisbon reads `1 can (15 oz) · 425 g`. A home already says which pack it
  buys when it prices one (`ingredient_price.measure_id`). The fix: the Shop
  counts in the home's priced pack when it has one. It is app-only.
- **Gap 2, the swap.** *Edit for this week* swaps a line for one week, per
  home, without touching the recipe. A standing per-home version (*Edit for
  Lisbon*, the same delta keyed by home instead of week) waits until weekly
  swaps prove tiresome.

**Nothing is duplicated.** Homes that cook the same food are one household.
Homes that don't are two households, and §8's sharing bridges them.

## 6. Scenarios

**1. A couple; one adds a home and moves between them.** Sam and Wren live
in Oak Road. Wren adds Lisbon in euros and her account moves there: her
phone and laptop show Lisbon, and Oak Road's new meals list only Sam. Both
edit the same recipes, and each home has its own weeks, Shop, receipts and
prices. When Wren is at Oak Road she moves there: her devices follow, and
Oak Road's new meals list her again. Then she moves back. No data moves;
only `here` does.

**2. A flatmate leaves for good.** Oak Road's household has Sam, Wren and
Jo. Jo leaves. Jo's places, ticks and codes go from every home. Everything
Jo planned, bought, scanned or wrote stays. Jo's account moves to their
other household.

**3. A third person joins.** Kit types Wren's code and picks Lisbon. Kit is
a member with a place in Oak Road and in Lisbon, lives in Lisbon, edits the
shared recipes, and can move to Oak Road like anyone else.

**4. A home is no longer needed.** Wren moves back to Oak Road for good.
Nobody lives in Lisbon, so any member may delete it. Lisbon's weeks,
receipts and euro prices go (soft). The recipes Wren wrote there are the
household's, so they stay.

**5. A fresh start.** Jo, before leaving, creates *Elm Street*: a new
household with nothing shared, and a fresh starter vocabulary. Oak Road's
recipes don't come along. Until §8 is built, Jo retypes or re-imports what
they want.

**6. The end of a household.** Jo is the last member of Elm Street and is
also in another household. Jo deletes Elm Street: its homes and recipes go
(soft).

## 7. From today's schema

**Where things are.** v0.43 shipped migration 0062. A `household` row
behaves as a home, and `household.cookbook_id` names the first home of its
group. The nine shared tables keep a `household_id` column that holds that
id. The held branch `plan/0067-households-equal` adds 0063: no owners, no
start cap, the household sheet.

| App word | Today | Target |
|---|---|---|
| Household | `household.cookbook_id`, with no row of its own | `family (id, name, timestamps)`, backfilled with one row per distinct `cookbook_id`, **same id**, named after that home. `household.cookbook_id` and the nine tables' `household_id` re-point their foreign key to it. Column names stay, because old phones write them |
| Home | `household` row | unchanged |
| Member | `household_member`, one per (home, person) | unchanged, plus a row for each member in each home of the family (inserted, `here` false). Name and portion are kept the same across a person's rows by the server |
| Lives in | `here`, true on the last choice | exactly one live `here` per person, held by a partial unique index |
| The claim | the sign-in's choice (`household_session`) | the home the person lives in. `household_session` unused, dropped later |
| RLS, home tables | `household_id = current_household_id()` | `household_id` is a home of a family you are in |
| RLS, shared tables | `= current_cookbook_id()` | `household_id` is a family you are in |
| Sync streams | home rows by the claim; shared rows by `cookbook_id` | **unchanged** |
| Import allowlist | per home id | **per household** (`cookbook_of`), because an import writes the household's recipes. Adding a home needs no operator step |
| Invites | name a home | join the family; the joiner picks a home |

**Backfill, with no loss:** inserts and flag flips only. A family per
cookbook id; the missing member rows; and `here` kept on each person's
latest `chosen_at`, false elsewhere.

**What survives from 0067.**

| 0067 | Fate |
|---|---|
| No owners; `owns` false and unwritten; no start cap | survives |
| `my_households()` with members and `here` | re-shaped: households, each with its homes and who lives where |
| `create_household_invite(p_household_id)` | survives, naming any home of the family; the join asks where to live |
| `create_household(.., p_share_from)` | becomes **Add a home**. A new fresh `create_household` has no share |
| `leave_household`: the last one out deletes a home | becomes leave the **household**; deleting is its own door, for an empty home or a last member |
| The household sheet | re-cut as the Account layout (§9 Q1) |
| The ordinary confirm | survives for every leave and delete |

**Ship order (readers before writers).**

1. **Reader migration and release.**
   - The migration adds `family` and the backfill, the missing member rows,
     the membership RLS (it only widens) and the per-household allowlist.
   - The app reads households and homes. It follows a move by the §4 steps.
     It shows the new Account, with the doors that change meaning still
     hidden.
   - v0.43 phones carry on: their writes still land, and the extra member
     rows show as people living elsewhere.
2. **Gate:** every phone on the reader release (the two update together).
3. **Writer migration and release.**
   - The hook stamps the lived-in home; *Move* moves the account.
   - The new doors ship: add a home, create a household, invite with a home
     to pick, leave a household, delete a home or a household.
4. **Independent:** the Shop counts in the home's priced pack (§5, gap 1).
5. **Later, once no phone predates step 1:** drop `household_session`,
   `owns` and `ingredient.base_price_*`, and rename `household` → `home` and
   `family` → `household`.

## 8. Later: sharing with another household

This is not in the first build. It is drawn here so the model leaves room
for it.

- **Read-only sharing.** A household shares its recipes with a person in
  another household, by code. Their Library gains a read-only shelf: every
  recipe, with the ingredients needed to show it, and never a home's prices,
  weeks or receipts. *Read-only means browse and copy out.*
- **Copy out.** On a shelf's recipe, *Copy to my household* makes an
  independent recipe. Each line's ingredient is matched by exact name or
  alias; a missing ingredient comes with its facts and measures. Sub-recipes
  come once. Online, with no link back.
- **What it needs:** a share table on `family`, a sync stream for shelves,
  and, first, a reader release in which every local query of the nine shared
  tables names its household. Today's phones hold exactly one household's
  rows.

## 9. Open questions for Simon

1. **How does Account show this?**
   (a) Homes are the rows, grouped under each household. A tap moves you;
   the household's acts (*Invite*, *Add a home*, *Leave*) sit at the group's
   header. (b) Households are the rows. A tap opens a sheet that lists its
   homes with *Move here*, plus its acts.
   **Recommend (a):** moving is the everyday act, so it gets the one-tap row.
2. **Where does someone who joins live?**
   (a) They pick from the household's homes after typing the code; the
   inviter's home is the default. (b) The home the code was made in; they
   move later if they want.
   **Recommend (a):** it is one question, asked at the only moment it
   matters.
3. **You leave a household you live in. Where does your account go?**
   (a) To the home you most recently lived in, in another household, named
   in the confirm. (b) The confirm asks you to pick.
   **Recommend (a):** one fewer question, and the confirm says it.
4. **Nobody lives in a household's last home. Can it be deleted?**
   (a) No: a household always has a home; to end it, members leave until the
   last deletes it. (b) Yes, and the household's recipes stay with nowhere to
   cook them.
   **Recommend (a).**
5. **What does a new household start with?**
   (a) The starter vocabulary, like a first sign-in. (b) Nothing at all.
   (c) A copy of this household's ingredients, but no recipes.
   **Recommend (a):** it is a fresh start that is still usable, and it shares
   nothing.
6. **Can a member remove another member?**
   (a) No: people only leave (as today). (b) Yes, any member can remove
   anyone.
   **Recommend (a):** members are equal, and nobody is put out of a
   household by someone else.
7. **Does a household have its own name, apart from its homes?**
   (a) Yes, set when it is created, defaulting to the first home's name.
   (b) No: it is shown by its homes' names (`Oak Road · Lisbon`).
   **Recommend (a):** the Leave and Delete confirms, and §8's shelves, need
   one name.
