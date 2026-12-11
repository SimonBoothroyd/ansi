# Households and cookbooks: who owns what, and what each act does

**Status: proposed.** This is the design under argument with the owner, not
yet the app. It supersedes parts of
[ADR-0019](../decisions/0019-a-household-is-chosen-per-sign-in.md) and of the
held households-equal branch (§6). Owner rulings are quoted where a rule comes
from him; §7 is what is still open. Once it is ruled, the quotes and the
questions move to an ADR and a plan, and this file keeps only the model.

The model in five lines:

1. A person can be in many **households** and **lives** in one. Moving is the
   everyday act. Leaving deletes the person's own rows there.
2. A household **cooks from one cookbook**, its **kitchen**, fixed when it
   starts. Its week, Shop, prices, receipts, leftovers, import and Ask see only
   that cookbook's recipes and ingredients.
3. A **cookbook** has its own members, people, at **full** or **read-only**.
   Everyone in a household is full on its kitchen, and the server keeps it so.
4. Every other cookbook a person belongs to is a **shelf** in their Library.
   To cook from a shelf, **copy** the recipe into the kitchen. The copy moves
   its lines onto the kitchen's ingredients.
5. **Ingredients stay inside the cookbook.** Prices stay with the household.
   No owners anywhere: members at the same level are equal.

---

## 1. Nouns

| Noun | One sentence |
|---|---|
| **Person** | One Google account (`auth.users`), the only identity; their name is per household. |
| **Sign-in** | One session on one phone or browser, showing one household at a time (`household_session`). |
| **Household** | The people who eat together in one place, with their weeks, meals, Shop, leftovers, receipts, prices, currency and week start. |
| **Membership** | A person's place in a household (`household_member`): their name there, their usual portion, whether they live there. |
| **Living in a household** | The one membership marked `here`. New meals list the members who live there. *"you can be part of multiple households. you can only ever 'live' in one."* |
| **Cookbook** | Recipes, their books and sections, and the ingredient vocabulary their lines are written in. A cookbook decides **who can see**; a book decides **where it is filed**. |
| **Kitchen** | The one cookbook a household cooks from. A word for this doc and the household sheet ("Cooks from"), not a new table. |
| **Cookbook membership** | A person's access to a cookbook: **full** (read and edit) or **read-only** ("browse and copy out"). |
| **Shelf** | Any cookbook a person belongs to that is not the kitchen of the household their phone is in. |
| **Recipe** | A title, steps and lines in one cookbook. Its lines point at that cookbook's ingredients and recipes, never another's. |
| **Ingredient** | One row of a cookbook's vocabulary, with its **aliases** (other names it answers to) and **measures** (named amounts: `1 tin = 400 g`). |
| **Price** | What one household pays for one of its kitchen's ingredients (`ingredient_price`), in its currency. *"prices should not transfer countries"* |
| **Receipt** | What one household paid at a shop. Its lines point at the kitchen's ingredients. |
| **Week, meal, Shop, leftover** | The household's plan, its shopping list and ticks, and what is in its fridge and freezer. |
| **Share link** | One recipe as a public read-only page (`recipe_share`) for anyone with the link. No sign-in, no copy, no membership. |

## 2. Who owns what

Owner is **person**, **household** or **cookbook**. "Full" and "read" are
cookbook levels. A household has one level: member.

| Data | Tables | Owner | Members may |
|---|---|---|---|
| The household | `household` (name, week start, currency) | household | rename it, change the week start; currency is shown, never changed |
| A membership | `household_member` | the person, in that household | any member edits the roster's names and portions; `here` is server-written |
| A sign-in's choice | `household_session`, `chosen_at` | the person | the server writes it on Move |
| An invite code | `household_invite` (and cookbook codes, §6) | household or cookbook | any member makes one; one use, two days |
| Who ate what | `meal_eaten` | the person, in that household | only that person ticks; the household reads |
| Weeks and meals | `week_plan`, `plan_entry`, `week_recipe_line_override` | household | everything |
| Shop | `shopping_list_entry`, `shopping_list_contribution` | household | everything |
| Leftovers | `cooking`, `cooking_change`, `leftover`, `batch_leftover` | household | everything |
| Receipts | `receipt`, `receipt_line` | household | everything |
| Prices | `ingredient_price` | household | everything |
| Recipes | `recipe`, `ingredient_group`, `recipe_line_item`, `recipe_measure`, `book`, `book_section` | cookbook | **full:** everything. **read:** view, copy out |
| Vocabulary | `ingredient`, `ingredient_alias`, `ingredient_measure` | cookbook | **full:** everything. **read:** view (a recipe can't be shown without it) |
| Favourites | `recipe.favorite` | cookbook | **full** toggles, and it is everyone's; **read** sees it |
| Share links | `recipe_share` | cookbook | **full** makes and revokes; **read** none |
| The cookbook and its people | `cookbook`, `cookbook_member` (§6) | cookbook | **full:** rename, share, change or remove a shared member. **read:** leave |
| USDA reference | `usda_*` | nobody (server only) | nothing |

Two rules hold the table together:

- **A household's members are full on its kitchen.** Planning, the Shop and
  receipts write ingredients and aliases, so a household cannot cook from a
  cookbook it can only read. The server adds this membership on join and
  start, removes it on leave, and nobody edits it by hand.
- **Nothing crosses a household line except through the cookbook.** Prices,
  receipts, weeks and ticks never leave their household. A recipe reaches
  another household only by sharing its cookbook or by a copy.

## 3. Verbs

One door each. "Online" means the act needs the server, as matching does
(ADR-0004).

### Start a household
- **Who:** anyone, with no cap.
- **Door:** Account → Households → *Start a household*.
- **Data:** a household with a name and a currency (chosen once), the week
  start of the household this phone is in, and a membership for you at your
  usual portion. You live there and the phone moves there. It **cooks from**
  a cookbook you are full on (default: this phone's kitchen) or *a new
  cookbook* (§7 Q11, Q12). Weeks, Shop, receipts, leftovers and prices start
  empty. The kitchen never changes afterwards.

### Invite and join
- **Who:** any member makes a code; anyone signed in types it.
- **Door:** the household's sheet → *Invite someone*. The joiner uses Account
  → *Join with a code*, the one box for household and cookbook codes.
- **Data:** a **fresh** membership (§7 Q7), full on the kitchen, and the
  phone moves there. You live there. Your other households keep you, as away.

### Move (live here)
- **Who:** a member. Online.
- **Door:** the household's sheet → *Move here*.
- **Data:** `here` moves to this membership and off your others. This phone
  uploads its queue, then re-syncs from empty. Nothing else changes. Your
  other phones stay where they are until moved, so a desk can stay on one
  household while you live in another. *"if you move abroad you create a new
  one and 'move' there. when you visit home you move there, then when you go
  back you move back."*

### Leave
- **Who:** a member of a household that has other members, and that is not
  your only household. *"leave household means i don't want to be part of
  this household any more and is different from moving, and all user data for
  that household is deleted"*
- **Door:** the household's sheet → *Leave*. An ordinary confirm: *Leave Oak
  Road? Your name, your ticks and your place on its meals go. Its weeks,
  Shop, receipts and recipes stay with the others.* Buttons *Leave*, *Cancel*.
  Nothing says it can't be undone.
- **Data:** "all user data for that household" is every row that is **yours
  there**. Shared rows are the household's and stay.

| Goes (yours there) | Stays (the household's) |
|---|---|
| your `household_member` row: name, portion, `here` | weeks and meals you planned |
| your `meal_eaten` ticks | Shop entries and ticks you made |
| your sign-ins' `household_session` rows for it | receipts you scanned, prices you set |
| live codes you made for it | leftovers and cookings |
| your full membership of its kitchen, unless another of your households cooks from it | recipes and ingredients you wrote (the cookbook's) |

Nothing in the schema records who wrote a shared row, so there is nothing
else of yours to find. The meals you ate stay as they were bought for: an
eater the roster no longer holds counts as one portion, as it does today.
**Recommended:** soft-delete (restorable by hand on the server), and a later
rejoin gets a fresh membership, so nothing of the old one comes back in the
app (§7 Q7). If you lived there, you live where the phone lands.

### Delete (sole member)
- **Who:** the only member. *"if you're the only member of a household,
  rather than 'leave' you can only 'delete', and that likewise deletes the
  full household"*. Not your only household (§7 Q9).
- **Door:** the household's sheet → *Delete …*, in place of *Leave*. An
  ordinary confirm that names what goes and where its recipes end up: *Its
  recipes stay with Lisbon.* / *Its recipes stay with Priya, who can edit
  them.* / *Its recipes go too, and Priya, who reads them, loses them.*
- **Data:** the household and all its rows are soft-deleted (restorable by
  hand). Its kitchen **stays** while another live household cooks from it or
  anyone else is full on it, and goes with the household otherwise.

### Make a cookbook
- **Who:** anyone.
- **Door:** Account → Cookbooks → *Make a cookbook* (§7 Q4).
- **Data:** a cookbook with a name, a default book, and a vocabulary (§7
  Q12). Its members: *"default is to add all members of a household with full
  when creating new ones"*, i.e. everyone in this phone's household, at full.
  These are ordinary shared memberships, so they can be changed afterwards.
  No household cooks from it, so it is a shelf to everyone in it.

### Share a cookbook (full or read-only)
- **Who:** a full member.
- **Door:** the cookbook's sheet → *Share* → *Can edit* / *Can read* → a
  code. The other person types it in *Join with a code*.
- **Data:** a code (one use, two days) carrying the level; joining makes a
  `cookbook_member` row at that level. Their phones sync the cookbook as a
  shelf. Nobody moves.

### Unshare, change a level, leave a cookbook
- **Who:** a full member changes or removes a **shared** member (§7 Q5).
  Anyone leaves a cookbook they hold by share. Kitchen memberships are held
  by the household: you lose one only by leaving the household.
- **Door:** the cookbook's sheet → tap a person (*Can edit* / *Can read* /
  *Remove*), or → *Leave*.
- **Data:** the membership changes or is soft-deleted; their phones drop the
  cookbook at the next sync. Copies they made are theirs and stay. The last
  full member of a cookbook others read: §7 Q6.

### Copy a recipe out
- **Who:** anyone who can read the recipe, into a cookbook they are full on.
  Online.
- **Door:** the recipe page → *Copy to…*, defaulting to the kitchen. On a
  recipe you can only read it stands where *Edit* would; on one you can edit
  it lives in the `⋯` menu.
- **Data:** a new recipe in the destination's default book, with its groups,
  lines, steps and recipe measures, and every sub-recipe it uses (copied once,
  then pointed at). Each line's ingredient is matched in the destination **by
  exact name or alias**; a measure by its label. A missing ingredient is
  copied with its facts and measures (aliases that would collide are left
  behind); a missing measure is added to the matched ingredient. Nothing else
  comes: no price, share link, favourite or meal. The copy keeps no link to
  its source, and later edits to either never reach the other (§7 Q3).

### Delete a cookbook
- **Who:** its only member, when no household cooks from it.
- **Door:** the cookbook's sheet → *Delete …* (ordinary confirm).
- **Data:** the cookbook and its rows are soft-deleted. Copies made from it
  are untouched. A kitchen is never deleted on its own: it goes with its last
  household (Delete, above).

## 4. The hard part: ingredients across cookbooks

A recipe line points at an ingredient **in its own cookbook**. Everything
downstream keys on that ingredient: the Shop's lines and ticks, prices,
receipt lines, a week's line overrides, planned ingredients, the import and
receipt matchers, and Ask. So "what does a household plan from" is really
"whose ingredients does a household shop in". Three real answers:

**A. One kitchen, many shelves (recommended).** A household plans only from
its kitchen. Other cookbooks are read and copied from.

**B. Plan from several cookbooks, match at the Shop.** A meal may use any
recipe a member can read. The Shop merges `Flour` from two cookbooks by name
or by a mapping table.

**C. A vocabulary of its own.** Ingredients leave the cookbook and become a
third owned thing. Several cookbooks and several households bind to one
vocabulary, and a household plans from every cookbook on its vocabulary that
is shared with it.

| | A. One kitchen | B. Several, matched | C. Shared vocabulary |
|---|---|---|---|
| **Shop** | unchanged: one vocabulary | two `Flour` rows must merge; a wrong merge buys wrong, a missed one buys twice | unchanged within a vocabulary |
| **Prices** | unchanged | which `Flour` holds the price? both, or a map | unchanged, keyed on the vocabulary's row |
| **Receipts** | unchanged: match the kitchen | match into which cookbook? | match the vocabulary |
| **Import** | into any cookbook you can edit, matched against it | same as A | against the vocabulary |
| **Ask** | plans from the kitchen | must search several, then merge | plans from all bound cookbooks |
| **Sync** | kitchen + shelves (Q2) | every member's cookbooks, to every phone in the household | vocabulary + bound cookbooks |
| **Who sees a planned recipe** | everyone in the household (it's their kitchen) | **breaks**: a meal from Sam's private cookbook is a blank on Wren's phone | everyone, if bound cookbooks are shared with the household |
| **Copy** | needed, and re-points lines | not needed to cook | trivial within a vocabulary; still needed across |
| **New machinery** | cookbook membership, shelves, one copy function | A's plus cross-cookbook identity everywhere an ingredient is keyed | A's plus a new owned noun, a binding, and a re-key of nine tables' worth of rows |

**Recommend A.** Every part that touches money and food (Shop, prices,
receipts, leftovers, the overrides, the matchers, Ask) keeps exactly one
vocabulary per household, which is what it has today. The new work is
confined to membership, shelves and one copy act. B breaks the household's
shared view of its own week. C is a large re-key that only pays when a
household wants to plan from two cookbooks at once. If that day comes, C is
reachable from A without loss: each cookbook's vocabulary becomes a
vocabulary with the same id, as 0062 made each household its own cookbook.

The cost of A, said plainly: **a separate cookbook can't be planned from.**
To cook from it, copy into the kitchen. So a second cookbook is for sharing
with a different set of people, not for organising: a book does that.

## 5. Scenarios, in model A

**1. A couple; one starts a second household and moves between them.** Sam
and Wren live in Oak Road, which cooks from the *Oak Road* cookbook. Wren
starts *Lisbon* in euros, cooking from *Oak Road*. Wren's phone moves there:
Wren lives in Lisbon, and Oak Road's new meals list only Sam. Both
households edit the same recipes; each has its own weeks, Shop, receipts and
prices. For a weekend at Oak Road, Wren moves the phone to Oak Road (new meals
there list her again), then moves it back. No data moves; only `here` does.

**2. A flatmate leaves for good.** Oak Road has Sam, Wren and Jo. Jo leaves
from the sheet. Jo's name, ticks, sessions and codes go; Jo's place on past
meals counts as one portion, as now. Jo's full membership of *Oak Road* goes
with it. Everything Jo planned, bought, scanned or wrote stays. Jo's own
household is untouched. Copies Jo made into it from *Oak Road* stay Jo's.

**3. A friend gets read-only.** Sam shares *Oak Road* with Priya at *Can
read*. Priya types the code; her Library gains an *Oak Road* shelf. She sees
every recipe with its ingredients and measures, never Oak Road's prices,
weeks or receipts. On a recipe she taps *Copy to…* → her kitchen; `Tahini`
matches hers by name, `Pul biber` is new to her and comes with its facts.
She can't edit, favourite or make share links. Sam can remove her later; her
copies stay.

**4. A third person joins a household that shares a cookbook.** Lisbon
cooks from *Oak Road*. Ana joins Lisbon by code. **She gets *Oak Road* at
full, necessarily**: Lisbon's Shop and receipts write its ingredients. Oak
Road's members see her in the cookbook's people as *via Lisbon*, and can't
demote her. She never sees Oak Road's weeks or prices. If that is too much
reach for Sam, the answer is a separate kitchen for Lisbon, which has to be
chosen when Lisbon starts (§7 Q11).

**5. Deleting a household whose cookbook others use.** Sam is alone in Oak
Road; Lisbon cooks from *Oak Road*; Priya reads it. Sam deletes Oak Road: its
weeks, Shop, receipts, leftovers and prices go (soft). *Oak Road* the
cookbook stays, because Lisbon cooks from it; the confirm says *Its recipes
stay with Lisbon.* Priya keeps her shelf. Had no household cooked from it and
nobody else been full, the cookbook would go too, and the confirm would say
Priya loses it.

## 6. From today's schema

**Where things are.** v0.43 shipped migration 0062: `household.cookbook_id`
names a **household**, and the nine cookbook tables keep a `household_id`
column holding the cookbook's id. The held branch `plan/0067-households-equal`
adds 0063: no owners, no start cap, the household sheet.

**What the target adds.**

- `cookbook (id, name, created_at, updated_at, deleted_at)`, backfilled with
  one row per distinct `household.cookbook_id`, **the same id**, named after
  that household. No cookbook row moves.
- `cookbook_member (cookbook_id, auth_user_id, level full|read, by_household,
  timestamps)`, one live row per person and cookbook. The server writes the
  `by_household` rows on start, join and leave; nobody else may touch them.
  Backfilled from every live household member.
- `household.cookbook_id` and the nine tables' `household_id` re-point their
  foreign key from `household(id)` to `cookbook(id)`. The ids already agree.
  The column names stay, because old phones write them; renaming is debt for
  later.
- RLS on the nine tables: read where the cookbook is one you belong to, write
  where you are full. A request acting in a household still writes its
  kitchen, so v0.43 phones keep working.
- Fences: a meal's recipe or ingredient, a price's ingredient and a week's
  override measure must be in the household's kitchen (the last two exist).
- One invite table for both kinds: a household or a cookbook, plus a level.
- `copy_recipe(recipe, to_cookbook)`, server-side and online.
- A sync stream for shelves, by `cookbook_member`.

**What survives from 0067.**

| 0067 | Fate |
|---|---|
| No owners; `owns` false and unwritten; no start cap | survives |
| The household sheet replacing the dialog and the Invite row | survives, gains *Cooks from …* |
| `my_households()` with members and `here` | survives; `cookbook_shares` becomes the kitchen's name and id |
| `create_household_invite(p_household_id)` | survives, and grows a cookbook form |
| The ordinary leave confirm | survives; the sole member's door is labelled *Delete* |
| `leave_household`: the last member out deletes | the **same server call**; only the app's word changes, so v0.43 phones still work |
| `join_household` revives a returning member's old row | changes: a fresh row (if Q7 holds) |
| `create_household(p_share_from)` | changes to name a cookbook you are full on, or none for a new one |

**Ship order (readers before writers).** Today the phone's local database
holds exactly one cookbook, so not one local query of the nine tables names a
cookbook. A phone that received a shelf would show it as its own and offer to
edit it. So:

1. **Reader release.** Migration: 0067's equal members, plus the `cookbook`
   and `cookbook_member` tables, the backfill, the foreign keys and the wider
   RLS (no shelf exists yet, so nothing changes in practice). App: every read
   of the nine tables names its cookbook, held by a structural test; Account
   shows Cookbooks with the kitchen and its people; the household sheet.
   Sync is unchanged, so v0.43 phones carry on.
2. **Gate:** every phone on the reader release (the owner's word; the two
   phones update together).
3. **Writer release.** Make, share, join, leave and delete cookbooks; *Copy
   to…*; the shelf stream deployed in the same run.
4. **Later, once no phone runs a build before 1:** drop `owns` and
   `ingredient.base_price_*`, and rename the nine `household_id` columns.

Nothing here deletes or rewrites a row. Every step is additive; the only
deletes are a person's own acts, and those are soft.

## 7. Open questions for Simon

1. **What does a household plan and shop from?**
   (a) One kitchen; other cookbooks are copied from. (b) Any cookbook a member
   can read, with the Shop matching ingredients across them. (c) A shared
   ingredient vocabulary that several cookbooks use.
   **Recommend (a):** the Shop, prices and receipts stay exactly as they work
   now, and (c) can still be added later without loss.
2. **Shelves on the phone: synced or online?**
   (a) Synced: browse offline and edit a full shelf anywhere; needs the reader
   release first. (b) Online only: browse and copy with signal; much cheaper,
   but a cookbook can then only be edited from a household that cooks from it,
   so *Make a cookbook* has nothing to offer.
   **Recommend (a):** it keeps cookbooks as things with their own members, as
   ruled.
3. **How does a copy land?**
   (a) Straight in, with a toast naming any new ingredients. (b) Through the
   import review, line by line. (c) Straight in, then the editor opens on it.
   **Recommend (a):** exact name or alias matches are safe, and new ones carry
   their facts, so there is nothing to review.
4. **Where are cookbooks managed?**
   (a) Account, a *Cookbooks* section beside *Households*. (b) The Library,
   from a cookbook's header. **Recommend (a):** one place for who is in what;
   the Library stays about recipes.
5. **Who manages a cookbook's people?**
   (a) Any full member. (b) Only whoever made it. (c) Nobody: people only
   leave. **Recommend (a):** members are equal, as in households; (b) brings
   back an owner.
6. **The last full member leaves a cookbook that others read.**
   (a) Their door is *Delete*, and the confirm names who loses it. (b) Leaving
   makes the readers full. (c) Refused until someone else is full.
   **Recommend (a):** the same shape as a household's sole member.
7. **Leaving a household: how gone?**
   (a) Soft-deleted, restorable by hand, and a rejoin starts fresh. (b)
   Deleted outright. (c) Soft-deleted, and a rejoin revives the old place (as
   today). **Recommend (a):** it deletes in every sense the app shows, and
   stays recoverable, like a deleted household.
8. **How many people may a household hold?**
   (a) No cap. (b) Two, as today. (c) A small cap, such as six.
   **Recommend (a):** joining is by invite only, and members are equal.
9. **Can you delete or leave your only household?**
   (a) No: you always live somewhere. (b) Yes, and you get a fresh empty one.
   (c) Only by deleting your account, which is not built.
   **Recommend (a).**
10. **Does *Move here* move one phone or the person?**
    (a) This phone; you live where you last moved (as today). (b) All your
    phones follow. **Recommend (a):** a desk can stay on one household while
    you live in another, and nothing changes.
11. **When a household starts, what does it cook from?**
    (a) Your choice of the cookbooks you are full on, or a new one, defaulting
    to this phone's kitchen. (b) Always this phone's kitchen (as today). (c)
    Always a new cookbook. **Recommend (a):** it is the only moment the choice
    can be made.
12. **What vocabulary does a new cookbook start with?**
    (a) A copy of this phone's kitchen vocabulary. (b) The starter vocabulary.
    (c) Empty. **Recommend (a):** copies between it and the kitchen then match
    every line by name.
13. **The words.** A cookbook holds books.
    (a) Keep *cookbook* and *book*. (b) Books become *chapters*.
    **Recommend (a):** a renamed shelf costs more than an odd phrase.
