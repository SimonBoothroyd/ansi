# Households and homes: who owns what, and what each act does

**Status: proposed.** This is the model the owner chose. It is not built yet.
It supersedes parts of
[ADR-0019](../decisions/0019-a-household-is-chosen-per-sign-in.md) and of the
held households-equal branch (§9). Owner rulings are quoted where a rule
comes from him, and §11 holds what is still open. Once it is built, the
quotes and questions move to an ADR and a plan, and this file keeps only the
model.

> *"maybe the thing here isn't to 'create home', but 'extend household', and
> in that case base ingredients and cookbook are shared? you can still move
> back and forth easily between ... create household then effectively starts
> fresh with nothing shared"* · *"you can only be part of one household at a
> time"*

The model in five lines:

1. A person is in exactly **one household**: its people, its shared food
   (recipes, books, ingredients, aliases, measures) and its **homes**. A
   home holds where they cook: weeks, meals, Shop, leftovers, receipts,
   prices, stores, currency and week start.
2. A person **lives in** one of the household's homes. **Move** is the
   everyday act, and it moves the account, so every phone follows without
   losing an edit.
3. **Add a home** extends the household. **Start a household** and **Join
   with a code** take you out of your current one; the last one out deletes
   it. There is no separate Leave or Delete.
4. A first sign-in chooses **Start a household** or **Join with a code**.
5. Each household brings its **own Claude key**, set in the app and held
   encrypted on the server. With no key, the Claude features are off. This
   removes the operator's allowlist, his key, and every per-person setup
   step but one.

---

## 1. Nouns

| Noun | One sentence | In the schema today |
|---|---|---|
| **Person** | One Google account, the only identity. | `auth.users` |
| **Sign-in** | One session on one phone or browser. It shows the home its person lives in. | a Supabase session |
| **Household** | The people, their shared food, and their homes. A person is in exactly one. It has no name of its own: it is shown by its homes (`Oak Road · Lisbon`). | no row: `household.cookbook_id` groups its homes |
| **Home** | Where the household cooks: weeks, meals, Shop, leftovers, receipts, prices, stores, currency, week start. A household has one or more. | a `household` row |
| **Member** | A person in the household. One name and one usual portion, wherever they are. | `household_member`, today one row per home |
| **Lives in** | The one home a person lives in. New meals there list the people who live there. | `household_member.here` |
| **Recipe** | A title, steps and lines. Its lines point at the household's ingredients and recipes. | `recipe` and its children |
| **Ingredient** | One row of the household's vocabulary, with its aliases (other names) and measures (`tin (400 g)`). | `ingredient`, `ingredient_alias`, `ingredient_measure` |
| **Price** | What one home pays for an ingredient, in that home's currency and pack. | `ingredient_price` |
| **Receipt** | What one home paid at a shop. | `receipt`, `receipt_line` |
| **Claude key** | The household's own Anthropic API key. It pays for import, receipts, labels and Ask. | new (§6) |
| **Share link** | One recipe as a public read-only page. | `recipe_share` |

The schema's words lag the app's: a `household` row is a home, and the
household is the `family` row added in §9. **The app says household and
home, never family.** Renaming tables is later debt.

## 2. Who owns what

Every member is equal, and every member may act in **every home** of the
household. Living in a home decides what your phones show and who new meals
list. It never limits what you may edit.

| Data | Owner | Who may do what |
|---|---|---|
| Recipes, books, sections, lines, recipe measures; favourites; share links | household | every member, everything |
| Ingredients, aliases, measures | household | every member, everything |
| The member list | household | join and leave only; *"no not currently"* to removing someone |
| A member's name and usual portion | the person | edited from the roster |
| Where a person lives | the person | the server writes it, on Move |
| The Claude key | household | any member sets, replaces or clears; nobody reads it back |
| A home's name and week start; its currency (shown, never changed) | home | every member |
| Weeks, meals, a week's edits; Shop; leftovers | home | every member |
| Receipts, the receipt memory, prices and the pack each is for | home | every member |
| Who ate what (`meal_eaten`) | the person, in a home | only that person ticks |
| Invite codes | household | every member makes one; one use, two days |

## 3. Verbs

There is one door for each act. "Online" means the act needs the server.

### First sign-in
- A person with no household sees one screen: **Start a household** or
  **Join with a code**. This replaces `ensure_onboarded` making a household
  on its own. *"new users either need to create a new household, or enter an
  invite code and wire it up so we don't need to manually set this up any
  more"*

### Start a household
- **Who:** anyone. **Door:** the first-sign-in screen, or Account → the
  household's header → *Start a new household*. Online.
- **Data:** a household with a first home (a name, and a currency chosen
  once) and the starter ingredients (ruled). You are its only member, and
  you live there. It shares nothing. Starting from Account takes you out of
  your current household first (*Leaving*, below).

### Join with a code
- **Who:** anyone, with a code a member made (Account → header → *Invite
  someone*). **Door:** the first-sign-in screen, or Account → header → *Join
  another household*. Online.
- **Data:** you become a member with a fresh row (ruled: a rejoin starts
  fresh), and you pick the home you live in, defaulting to the inviter's
  (ruled). Joining from Account takes you out of your current household
  first. There is no cap on members (ruled).

### Leaving, the step inside Start and Join
There is **no Leave and no Delete household door**. A person always has a
household (ruled), so leaving one only happens on the way into another. The
confirm is ordinary and never claims the step can't be undone:

- **Others remain:** *Leave Oak Road · Lisbon? Your name, your ticks and your
  place on its meals go. Its recipes, weeks, Shop and receipts stay with Sam
  and Kit.*
- **You are the last:** *Oak Road · Lisbon will be deleted, with its homes,
  recipes, weeks, Shop, receipts and prices.*

| Goes when you leave | Stays (the household's) |
|---|---|
| your member row: name, portion, where you live | recipes and ingredients you wrote |
| your `meal_eaten` ticks | weeks, meals, Shop, receipts, prices, leftovers |
| live codes you made | |

Everything is soft-deleted (ruled): it can be restored by hand on the
server. No shared row records who wrote it, so nothing else is yours. A meal
you were an eater of counts you as one portion, as it does for any eater who
has gone.

### Add a home
- **Who:** any member. **Door:** Account → header → *Add a home*. Online.
- **Data:** a home with a name and a currency (chosen once), on the week
  start of the home you are in. You move there. Weeks, Shop, receipts,
  leftovers and prices start empty; the recipes and ingredients are already
  the household's.

### Move (live here)
- **Who:** a member. **Door:** tap a home's row in Account (ruled: homes are
  the rows). Online.
- **Data:** where you live changes. Your phones follow (§4). Nothing else
  changes. *"if you move abroad you create a new one and 'move' there. when
  you visit home you move there, then when you go back you move back."*
  Here, "create a new one" is **Add a home**.

### Delete a home
- **Who:** any member, when nobody lives there and it is not the last home
  (ruled). **Door:** a home's row → `⋯` → *Delete …*. An ordinary confirm.
- **Data:** the home and its weeks, meals, Shop, leftovers, receipts and
  prices are soft-deleted. The recipes and ingredients are untouched.

### Set or clear the Claude key
- **Who:** any member. **Door:** Account → *Claude* → paste a key, or
  *Remove*. Online. Details in §6.

## 4. Moving moves the account

**The rule.** The token's `household_id` claim names the home the person
lives in. Every sign-in shows that home. `household_session`, the
per-sign-in choice of ADR-0019, falls away.

**No queued edit is lost.** Phone B is offline with edits queued in Oak
Road. On phone A, the person moves to Lisbon. When B is back online its
token names Lisbon. RLS no longer compares a row with the claim. Instead it
asks **is this row in the caller's household?** A person has exactly one
household, so that is one lookup, and B's Oak Road edits land where they were
made. The claim only decides what syncs down.

**How a phone follows:**

1. **It notices.** Its own roster row says where it lives, and syncs. A
   token naming another home is the same signal, which ADR-0019's claim
   watcher already acts on.
2. **It stops syncing down**, so the new home's rows never land beside the
   old one's.
3. **It uploads its queue.** This succeeds, because the rows are in the
   caller's household.
4. **It clears and re-syncs** behind the connecting screen, as a move does
   today.

An offline phone keeps working in the old home and follows once its edits
are up. A write the server refuses for its own reasons is reported as today
([errors-and-sync-health](./errors-and-sync-health.md)).

**Leaving is different.** Start or Join waits for this phone's uploads, as
today's switch does. Edits still queued on *another* phone for the household
you left are refused, because you are no longer in it. The confirm can't
know about them; this is the one way an edit is lost, and only by leaving.

**Old phones** (v0.43) stay correct because the server changes in order (§9):
the household RLS only widens, and an old phone already moves when its token
changes.

## 5. What differs between two homes

Sam and Wren live in Oak Road, in dollars. Wren adds Lisbon, in euros, and
moves there. She moves back when she is at Oak Road. Both homes cook the same
food. *"i guess prices will differ, same with brands"*

| Thing | Belongs to | Where |
|---|---|---|
| Price, store, currency, a receipt's date order | home | built |
| What a printed receipt name means | home | built: the receipt memory reads only the home's receipts |
| Week start | home | built: `set_household_week_start` re-keys one row's weeks |
| **The pack you buy** (`tin (400 g)` vs `can (15 oz)`) | home | gap 1 |
| **A local stand-in** (Mutti passata for Rao's) | home, for a week | *Edit for this week*, built |
| Names (`courgette` / `zucchini`) | household | one name, the other an alias |
| Density, piece weight, macros, shelf life, aisle; method, servings, favourites | household | the ingredient and the recipe |

- **Gap 1, the pack.** The Shop counts in the pack the recipe line names, so
  Lisbon reads `1 can (15 oz) · 425 g`. A home already says which pack it
  buys when it prices one (`ingredient_price.measure_id`). The fix: the Shop
  counts in the home's priced pack when it has one. It is app-only.
- **A standing per-home version** of a recipe (*Edit for Lisbon*) waits
  until weekly swaps prove tiresome.

## 6. The household's Claude key

*"maybe we should add the ability to set the claude token in the app if we
can do securely, and disable claude if not set"*

**Where it lives.** In **Supabase Vault** (`supabase_vault` 0.3.1, present on
the local stack and standard on hosted projects). Vault encrypts a secret
with a key Supabase keeps outside the database, so dumps and backups hold
ciphertext. On the local stack, only `postgres` and `service_role` may
select `vault.decrypted_secrets`. pgsodium is not needed and is on its way
out. The household gets two server-only columns, the Vault secret's id and
the key's last four characters, plus a synced status line for the app:
`set · ends in ab12`, `refused by Anthropic`, `out of credit`, or `none`.

**Setting it.**

1. The member pastes a key under Account → *Claude*.
2. One edge function, `set-claude-key`, checks it with a free call to
   Anthropic (listing models).
   - A refusal stores nothing: *Anthropic didn't accept that key.*
   - A good key goes into Vault, and the old key is replaced.
3. The key is never synced, never returned, and never logged.

*Remove* deletes the secret.

**Using it.** The four functions (`import-recipe`, `import-receipt`,
`read-label`, `ask`) read the caller's household from the verified token,
decrypt its key as the service role, and call Anthropic with it. **With no
key, every Claude door stays visible and says why it can't run:** *Import
reads recipes with Claude. Add your household's Claude key in Account.* This
replaces `IMPORT_ALLOWED_HOUSEHOLDS` entirely: a household pays for its own
calls, so there is nothing left to fence.

**When the key fails.**

| Anthropic says | Ansi does |
|---|---|
| 401 or 403: key refused | The status becomes *refused*, and every Claude door says *Your household's Claude key was refused. Set a new one in Account.* |
| Credit balance too low | The status becomes *out of credit*, and the doors say so. The next good call clears it. |
| 429 or 529: busy | *Claude is busy. Try again in a minute.* The status is unchanged. |

**The operator's key goes entirely** (§11 Q1). The owner's household sets
the same key in the app, and then `ANTHROPIC_API_KEY` is unset. A local dev
stack gets its key from a seeding script that writes the developer's key
into the dev household's Vault. That is a setup step, not a fallback in the
functions.

**The honest limits.**

- **The operator can read every key.** The service role and the database
  owner can decrypt Vault, by design, because the functions must. So can
  Supabase under its own terms. A household trusts whoever runs the server,
  and the Claude screen says so in one line.
- **The repo is public, and that is fine.** The code holds no secret. A leak
  would come from a running function that logs a key or an error carrying
  one. A structural test keeps every Anthropic call's headers out of logs and
  error bodies.
- **Any member can spend the key.** They can't read it back, but they can
  burn through it. The Claude screen suggests a monthly spend limit in the
  household's Anthropic console. That is Anthropic's control, not Ansi's.
- **The key crosses the wire once**, over TLS to the edge function, in a
  POST body, which platform request logs don't record. Ansi's own function
  must not log it either.
- `vault.decrypted_secrets` must never be granted to `authenticated` or
  `anon`. A pgTAP test holds that.

## 7. Sign-up, and what the operator still does

**Today, sign-up is OFF** on cloud. The anon key is public, so open sign-up
would let anyone provision a household and spend the operator's Claude key
(SECURITY.md; cloud-setup §3c).

**What open sign-up would still risk**, once AI costs are each household's
own:

- **Rows and sync.** A stranger's household clones the starter ingredients
  (a few hundred rows) and holds sync connections, all on the free tier's
  limits.
- **Public pages.** A share link serves a member's own text under the share
  host. Spam hosting is the realistic abuse.
- **Custody.** Strangers' data and keys, with no *delete my account* built.

So **open sign-up is safe for cost, and not yet for abuse.** The proposal is
**invite-gated sign-up** (§11 Q2): every code is made for an email address,
and a Supabase *before user created* auth hook lets an account be created
only for an email that holds a live code. Every new account is then vouched
for by a member, and no operator step is involved. Someone who wants their
own household is invited by anyone, and picks *Start a household*.

**The operator steps, after this:**

| Step (cloud-setup) | After |
|---|---|
| `IMPORT_ALLOWED_HOUSEHOLDS`, and adding each new household to it (§3b) | **gone** |
| `ANTHROPIC_API_KEY` (§3b) | **gone** once the owner's household holds its key |
| Inviting a person from the dashboard, or opening sign-up for them (§3c) | **gone** |
| Adding each person as a Google OAuth test user (§1.5) | **gone after one step:** publish the consent screen *In production*. The basic scopes need no Google review, but a logo may trigger brand verification |
| The sign-up toggle (§3c) | **one-time:** ON, with the hook configured. `cloud_verify.sh` checks that the hook is set instead of that sign-up is off |
| `smoke_auth.sh` flipping sign-up | **changes:** it seeds a live code for its throwaway email |
| Adding a person to the Play internal-testing list | **left, per person**, for the Android build only. The web app needs nothing |
| Function, migration and stream deploys | unchanged; per release, not per person |

## 8. Scenarios

**1. A couple and a second home.** Sam and Wren live in Oak Road. Wren adds
Lisbon, in euros, and her account moves there: her phone and laptop show
Lisbon, and Oak Road's new meals list only Sam. Both edit the same recipes;
each home has its own weeks, Shop, receipts and prices. When Wren is at Oak
Road she taps it: her devices follow, and Oak Road's new meals list her
again.

**2. A flatmate leaves for good.** Jo, in Sam's household, wants a place of
their own and taps *Start a new household*. The confirm says Jo's name,
ticks and place on meals go, and everything else stays with Sam and Wren.
Jo gets a fresh household with the starter ingredients.

**3. A friend joins.** Sam invites `kit@…` and gets a code. Kit signs in
with Google for the first time (the hook lets that email in), picks *Join
with a code*, and chooses Lisbon. Kit edits the shared recipes and can move
to Oak Road like anyone else.

**4. A home is no longer needed.** Wren moves back to Oak Road for good.
Nobody lives in Lisbon, so any member may delete it. Its weeks, receipts and
euro prices go (soft). Its recipes were always the household's.

**5. A household ends.** Jo, alone in their household, joins Kit's. The
confirm says Jo's household will be deleted with everything in it. It is
deleted (soft), and Jo is in Kit's household.

**6. No key yet.** Jo's new household has no Claude key. Import, receipt
scanning, labels and Ask each say why they can't run, and point to Account.
Jo pastes a key, and they work.

## 9. From today's schema

**Where things are.** v0.43 shipped 0062:

- a `household` row behaves as a home;
- `household.cookbook_id` names the first home of its group;
- the nine shared tables hold that id in their `household_id`;
- `household_member` has a row per (home, person) with `here`;
- the claim is a per-sign-in choice.

The held branch `plan/0067-households-equal` adds 0063.

| App word | Target |
|---|---|
| Household | **`family (id, ai_key_secret_id, ai_key_last4, ai_key_state, timestamps)`**, one row per distinct `cookbook_id`, **the same id**. `household.cookbook_id` and the nine tables' `household_id` re-point their foreign key to it, so deleting a home never touches the household's anchor. No name |
| Home | `household` row, unchanged |
| Member | **one `household_member` row per person**, keyed to the family (its `household_id` holds the family id, which for a one-home household is the value it has today) and `lives_in` naming the home. `here` retires |
| One household per person | a unique index on live `household_member(auth_user_id)` |
| The claim | `household_id` = the home you live in; `member_id` = your one row. `household_session` unused, dropped later |
| RLS | home tables: the row's home is in your family. Shared tables: the row is your family's. One lookup each |
| Sync streams | home rows by the claim, unchanged. Shared rows by `cookbook_id`, unchanged. Members by family. The family's key status, as an explicit column list without the secret id |
| Import allowlist | gone (§6) |
| Invites | name the family and an email. Joining asks for a home |

**Backfill, without loss.**

- One family per cookbook id, an insert.
- People with **several rows in one family** (only someone who started a home
  on v0.43) are merged onto one row. Their plan eaters and ticks re-point to
  it, so nothing is dropped. The cloud is backed up first.
- People in **two families** can't be merged by rule, because leaving one is
  lossy. The migration refuses while any exist. A read-only query lists them
  for the owner's call.

**What survives from 0067.**

| 0067 | Fate |
|---|---|
| No owners; `owns` unwritten; no start cap | survives |
| `my_households()` with members | becomes *my household*: its homes, who lives where, the key status |
| `create_household_invite(p_household_id)` | survives, plus the email |
| `create_household(.., p_share_from)` | splits: **Add a home** (the share), and a fresh **Start a household** that leaves your current one |
| `leave_household` and the last-leave delete | folded into Start and Join; no door of its own |
| The household sheet and the ordinary confirm | the sheet becomes Account's header; the confirm survives as the leaving step |

**Ship order (readers before writers).**

1. **Reader migration and release.**
   - Migration: `family` and its backfill, the household RLS (it only
     widens), and the key columns and `set-claude-key`, with the functions
     preferring a household key when present.
   - App: reads homes and `lives_in`, follows a move by §4's steps, shows
     Account with homes as rows, and has the Claude screen.
   - v0.43 phones carry on.
2. **The owner sets his household's key in the app.** Then
   `ANTHROPIC_API_KEY` and `IMPORT_ALLOWED_HOUSEHOLDS` are unset, and the
   functions require a household key.
3. **Gate:** every phone on the reader release.
4. **Writer migration and release.**
   - The member merge, `lives_in`, the one-household index, and the claim
     from where you live.
   - The first-sign-in screen, Start and Join with the leaving step, Add a
     home, Delete a home, and email invites with the hook.
   - The consent screen published and sign-up turned on, in that order.
5. **Independent:** the Shop counts in the home's priced pack (§5).
6. **Later:** drop `household_session`, `here`, `owns` and
   `ingredient.base_price_*`, and rename `household` → `home` and `family` →
   `household`.

## 10. Later: sharing with another household

This is not in the first build.

- **Read-only.** A household shares its recipes with another household. The
  other household's Library gains a read-only shelf: every recipe and the
  ingredients it needs, never a home's prices, weeks or receipts. *Read-only
  means browse and copy out.*
- **Copy out.** *Copy to my household* makes an independent recipe. Each
  line's ingredient is matched by exact name or alias, and a missing one
  comes with its facts and measures. Online, with no link back.
- **It needs** a share table on `family`, a stream for shelves, and first a
  reader release in which every local query of the nine shared tables names
  its household.

## 11. Open questions for Simon

1. **The operator's own Claude key.**
   (a) It goes entirely: your household sets the same key in the app, as
   everyone does. (b) It stays as the fallback for households with no key of
   their own. (c) It stays for your household only.
   **Recommend (a):** one path, no allowlist, and nothing on the server
   that a new household could fall back to by mistake.
2. **Sign-up.**
   (a) Invite-gated: a code is made for an email, and only that email can
   sign up. (b) Open to any Google account; strangers can start a
   household, paying for their own Claude. (c) Off, as today, with the
   operator adding each person.
   **Recommend (a):** no operator step, every account is vouched for by a
   member, and the abuse risks in §7 stay closed.
3. **A Claude door with no key.**
   (a) It stays visible and says why, with a way to Account. (b) It is
   hidden until a key is set.
   **Recommend (a):** a hidden feature is one nobody learns exists.
4. **A person found in two households when the writer migration runs.**
   (a) The migration refuses, and the owner decides each case by hand. (b)
   They stay in the household they live in and leave the other (soft).
   **Recommend (a):** it is a lossy step, so it is the owner's call. On
   cloud it is likely nobody.
