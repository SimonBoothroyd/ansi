# Households and homes: who owns what, and what each act does

**Status: proposed.** This is the model the owner chose. It is not built yet.
It supersedes parts of
[ADR-0019](../decisions/0019-a-household-is-chosen-per-sign-in.md) and of the
held households-equal branch (§9). Owner rulings are quoted where a rule
comes from him, and §11 says what is still open. Once it is built, the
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
   encrypted on the server. With no key, the Claude features say why they
   can't run. The operator's key moves to his household once, and then the
   allowlist and the server's key are gone.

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
- **Who:** anyone signed in, with a code a member made (Account → header → *Invite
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
can do securely, and disable claude if not set"* · *"i need this to be secure
given how sensitive this is"*

**Where it lives: two locks (envelope encryption).**

- **The key-encryption key (KEK)** is a random 256-bit key held only in the
  edge functions' secrets, as `CLAUDE_KEY_KEK` (an id and the key). A
  function secret can't be read back by SQL or the CLI. It is generated
  straight into the secret, so nobody sees it: `supabase secrets set
  CLAUDE_KEY_KEK=k1:$(openssl rand -base64 32)`. No copy is kept, because
  losing it costs only a re-entry (below).
- **The ciphertext** is the Anthropic key sealed with AES-256-GCM (WebCrypto
  in Deno), with a fresh 12-byte IV. The household's id is the additional
  data, so a ciphertext moved to another household won't open. It is stored
  in **Supabase Vault** (`supabase_vault` 0.3.1, on the local stack and
  hosted), which adds Supabase's own encryption at rest.
- **The household row** holds four server-only columns: the Vault secret's
  id, the KEK id that sealed it, the key's last four characters, and a
  status. Only the status and the last four sync, through an explicit column
  list: `set · ends in ab12`, `refused by Anthropic`, `out of credit`, `paste
  it again`, or `none`.

So the database alone, a dump, or the deploy token's SQL access gets only
ciphertext. The function secrets alone get a KEK with nothing to open.
Decrypting needs both.

**Setting it.**

1. A member pastes a key under Account → *Claude*.
2. `set-claude-key` checks it with a free Anthropic call (listing models).
   - A refusal stores nothing: *Anthropic didn't accept that key.*
   - A good key is sealed with the current KEK, written to Vault, and
     replaces the old one.
3. The key is never synced, never returned, and never logged.

*Remove* deletes the secret.

**Using it.** The four functions (`import-recipe`, `import-receipt`,
`read-label`, `ask`) read the caller's household from the verified token,
read its ciphertext from Vault as the service role, open it with the KEK in
memory, and call Anthropic. This replaces `IMPORT_ALLOWED_HOUSEHOLDS`
entirely: a household pays for its own calls.

**How to get a key: one sheet, two places** (ruled: *"when no key is set we
can have a popup show how to enable, and similar on the screen where you can
add the token"*).

- The text lives once, in one widget:
  - what the key is for: import, receipts, labels and Ask, paid by the
    household's own Anthropic account;
  - how to get one: sign in at the Anthropic console, then *API keys* →
    *Create key*;
  - the advice: make a **separate key named Ansi**, and set a **monthly spend
    limit** for it in the console.
- **A Claude door with no key** stays visible (ruled). Tapping it opens that
  widget as a sheet, ending in *Set up in Account* (→ Account → *Claude*).
- **The Claude screen** shows the same widget beside the paste field,
  without the button. There is no second copy of the words.

**When the key fails.**

| What happens | Ansi does |
|---|---|
| Anthropic refuses the key (401 or 403) | status *refused*. Every Claude door says *Your household's Claude key was refused. Set a new one in Account.* |
| Credit balance too low | status *out of credit*, and the doors say so. The next good call clears it |
| Busy (429 or 529) | *Claude is busy. Try again in a minute.* The status is unchanged |
| The ciphertext won't open (the KEK is lost or was retired) | status *paste it again*. The doors say *Ansi can no longer read your household's Claude key. Paste it again in Account.* Nothing else is lost |

**Rotating the KEK: two slots, re-sealed as they are used.**

1. The operator moves the current value to `CLAUDE_KEY_KEK_PREVIOUS` and
   generates a new `CLAUDE_KEY_KEK` (id `k2`), both straight into the
   secrets.
2. A function opens a ciphertext with whichever KEK its stored id names. If
   that is the previous one, it re-seals the key with the current KEK and
   writes it back.
3. A read-only query counts the households still on the old id. When it
   reads 0, or after a set time, the operator unsets the previous KEK. A
   household that didn't use Claude in that window sees *paste it again*.

No operator-run bulk job is needed, so nobody handles the service-role key.

**The server's key moves to the owner's household, then goes** (ruled:
*"migrate to my household then remove it entirely"*). A function secret
can't be read back, so the move happens inside the functions, and nobody
handles the key.

- For one release, the key lookup adopts the server's key when three things
  hold: the caller's household has no key, `ANTHROPIC_API_KEY` is set, and
  the household is on `IMPORT_ALLOWED_HOUSEHOLDS`. It seals the server's key
  with the KEK, exactly as `set-claude-key` does, stores it, and uses it.
  The allowlist names only the owner's household, so no other household can
  take it.
- The owner uses one Claude feature. Account → *Claude* then reads `set ·
  ends in …`.
- The operator unsets both secrets. The adoption path can never fire again,
  and the next release deletes it.

**Local dev.** A setup script generates a dev KEK into the local functions'
uncommitted env file. It then seals the developer's own key for the dev
household by calling `set-claude-key` as the dev user, the same path the app
uses. The functions have no fallback key.

**The honest limits.**

- **Someone holding both locks can read every key.** That is anyone who can
  run SQL as the service role *and* run code with the function secrets. In
  practice:
  - **the operator**, who can deploy a function that prints the KEK and also
    query the database;
  - **anything that can deploy**: the `deploy-supabase` workflow's access
    token, and so anyone who can land a change on `main` and run that
    workflow;
  - **Supabase itself**, which holds both under its own terms.

  The two locks stop a leaked dump, a leaked database password, a read-only
  SQL session, or a leaked list of secrets. They don't stop the people who
  run the server, and the Claude screen says so in one line.
- **A running function holds the plain key** in memory for one call. A
  structural test keeps every Anthropic call's headers, and every decrypted
  value, out of logs and error bodies.
- **The key crosses the wire once**, over TLS to `set-claude-key`, in a POST
  body, which platform request logs don't record. The function logs nothing
  of it.
- **Any member can spend the key.** They can't read it back, but they can
  burn through it. The spend limit in the how-to sheet is the control, and
  it is Anthropic's.
- **The repo is public, and that is fine.** The code holds no secret, and the
  KEK is never committed or printed.
- `vault.decrypted_secrets` and the four key columns are never granted to
  `authenticated` or `anon`. A pgTAP test holds that.

## 7. Sign-up, and what the operator still does

**Sign-up stays OFF** (ruled: *"Off, as today"*). The anon key is public,
and an open sign-up would let a stranger provision a household (SECURITY.md;
cloud-setup §3c). Each person's account is still created by the operator.
What changes is the first sign-in: an account with no household gets *Start
a household* or *Join with a code*, so the operator no longer seats anyone
anywhere.

| Step (cloud-setup) | After |
|---|---|
| `IMPORT_ALLOWED_HOUSEHOLDS`, and adding each new household to it (§3b) | **gone** |
| `ANTHROPIC_API_KEY` (§3b) | **gone**, after the move above |
| `CLAUDE_KEY_KEK` (§6) | **new, one-time**: generated straight into the secrets; again only on a rotation |
| Seating a new account in a household, or provisioning a partner | **gone**: the first sign-in chooses |
| Creating each person's account (Authentication → Users), sign-up staying off (§3c) | **stays, per person** |
| Adding each person as a Google OAuth test user (§1.5) | **stays, per person**: the consent screen stays in *Testing* |
| Adding a person to the Play internal-testing list | **stays, per person**, for the Android build only |
| `cloud_verify.sh` checking that sign-up is off; `smoke_auth.sh` flipping it for a run | unchanged |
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

**3. A friend joins.** The operator creates Kit's account. Sam makes a
code. Kit signs in for the first time, picks *Join with a code*, and chooses
Lisbon. Kit edits the shared recipes and can move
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
| Invites | name the family. Joining asks for a home |

**Backfill, without loss.**

- One family per cookbook id, an insert.
- People with **several rows in one family** (only someone who started a home
  on v0.43) are merged onto one row. Their plan eaters and ticks re-point to
  it, so nothing is dropped. The cloud is backed up first.
- **Nobody is in two households today** (ruled: *"not the case today"*), so
  there is no logic to resolve it. The writer migration opens with a guard:
  if any person is a live member of two families, it raises an error that
  names them, and changes nothing.

**What survives from 0067.**

| 0067 | Fate |
|---|---|
| No owners; `owns` unwritten; no start cap | survives |
| `my_households()` with members | becomes *my household*: its homes, who lives where, the key status |
| `create_household_invite(p_household_id)` | survives |
| `create_household(.., p_share_from)` | splits: **Add a home** (the share), and a fresh **Start a household** that leaves your current one |
| `leave_household` and the last-leave delete | folded into Start and Join; no door of its own |
| The household sheet and the ordinary confirm | the sheet becomes Account's header; the confirm survives as the leaving step |

**Ship order (readers before writers).**

1. **Reader migration and release.**
   - Migration: `family` and its backfill, the household RLS (it only
     widens), and the key columns.
   - Before the functions deploy, the operator sets `CLAUDE_KEY_KEK` (§6).
   - Functions: `set-claude-key`, the key lookup with the household's sealed
     key first, then the one-time adoption of the server's key, sealed the
     same way.
   - App: reads homes and `lives_in`, follows a move by §4's steps, shows
     Account with homes as rows, and has the Claude screen with its how-to
     sheet.
   - v0.43 phones carry on.
2. **The server's key moves.**
   - The owner uses one Claude feature; Account → *Claude* reads `set · ends
     in …`.
   - The operator unsets `ANTHROPIC_API_KEY` and `IMPORT_ALLOWED_HOUSEHOLDS`.
   - Every function now reads only the household's key, and a household
     without one is told so.
3. **Gate:** every phone on the reader release.
4. **Writer migration and release.**
   - The two-household guard, the member merge, `lives_in`, the
     one-household index, and the claim from where you live.
   - Functions: the adoption path deleted.
   - The first-sign-in screen, Start and Join with the leaving step, Add a
     home, Delete a home.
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

None are open. Every question this doc has asked has been ruled, and the
rulings are quoted where they apply. The doc stays *proposed* until the owner
signs off the whole.
