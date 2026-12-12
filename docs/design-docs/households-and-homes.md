# Households and homes: who owns what, and what each act does

**Status: accepted** ([ADR-0020](../decisions/0020-one-household-many-homes.md),
which records why and what it replaces). This is the model the app is built
to. Where the code still differs, [`ARCHITECTURE.md`](../../ARCHITECTURE.md)'s
standing table says so.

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
   can't run. The owner pastes his own key like anyone else, and then the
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
household is the `family` row (§9). **The app says household and
home, never family.** Renaming tables is later debt.

## 2. Who owns what

Every member is equal, and every member may act in **every home** of the
household. Living in a home decides what your phones show and who new meals
list. It never limits what you may edit.

| Data | Owner | Who may do what |
|---|---|---|
| Recipes, books, sections, lines, recipe measures; favourites; share links | household | every member, everything |
| Ingredients, aliases, measures | household | every member, everything |
| The member list | household | join and leave only; nobody removes another |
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
  on its own, so no account is ever seated by hand.

### Start a household
- **Who:** anyone. **Door:** the first-sign-in screen, or Account → the
  household's header → *Start a new household*. Online.
- **Data:** a household with a first home (a name, and a currency chosen
  once) and the starter ingredients. You are its only member, and
  you live there. It shares nothing. Starting from Account takes you out of
  your current household first (*Leaving*, below).

### Join with a code
- **Who:** anyone signed in, with a code a member made (Account → header → *Invite
  someone*). **Door:** the first-sign-in screen, or Account → header → *Join
  another household*. Online.
- **Data:** you become a member with a fresh row (a rejoin starts
  fresh), and you pick the home you live in, defaulting to the inviter's. Joining from Account takes you out of your current household
  first. There is no cap on members.

### Leaving, the step inside Start and Join
There is **no Leave and no Delete household door**. A person always has a
household, so leaving one only happens on the way into another. The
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

Everything is soft-deleted: it can be restored by hand on the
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
- **Who:** a member. **Door:** tap a home's row in Account (homes are
  its rows). Online.
- **Data:** where you live changes. Your phones follow (§4). Nothing else
  changes. Living somewhere else for a while is **Add a home** once, then
  Move back and forth.

### Delete a home
- **Who:** any member, when nobody lives there and it is not the last home. **Door:** a home's row → `⋯` → *Delete …*. An ordinary confirm.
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

1. **It notices.** Its own roster row says where it lives, and syncs
   (`lives_in`, which arrives null until 0064 sends it; until then the
   row's `here` going to 0). A token naming another home is the same
   signal, which ADR-0019's claim watcher already acts on.
2. **It stops syncing down**, so the new home's rows never land beside the
   old one's.
3. **It uploads its queue.** This succeeds, because the rows are in the
   caller's household.
4. **It clears and re-syncs** behind the connecting screen, as a move does
   today.

An offline phone keeps working in the old home and follows once its edits
are up. A write the server refuses for its own reasons is reported as today
([errors-and-sync-health](./errors-and-sync-health.md)).

**Leaving is different.** Start and Join are each one server call
(`start_new_household`, `join_other_household`), so leaving the old
household and arriving in the new one happen in one transaction or not at
all. Each waits for this phone's uploads, as today's switch does. Edits still queued on *another* phone for the household
you left are refused, because you are no longer in it. The confirm can't
know about them; this is the one way an edit is lost, and only by leaving.

**Old phones** (v0.43) stay correct because the server changes readers
before writers: the household RLS only widens, and an old phone already
moves when its token changes.

## 5. What differs between two homes

Sam and Wren live in Oak Road, in dollars. Wren adds Lisbon, in euros, and
moves there. She moves back when she is at Oak Road. Both homes cook the same
food, but not the same prices, brands or shops.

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

**Where it lives: two locks (envelope encryption).**

- **The key-encryption key (KEK)** is a random 256-bit key held only in the
  edge functions' secrets, in one of two equal slots, `CLAUDE_KEY_KEK_A` and
  `CLAUDE_KEY_KEK_B` (each an id `k<N>` and the key). A function secret can't
  be read back by SQL or the CLI. It is generated straight into the secret,
  so nobody sees it: `supabase secrets set
  CLAUDE_KEY_KEK_A=k1:$(openssl rand -base64 32)`. No copy is kept, because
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
memory, and call Anthropic. This replaces `IMPORT_ALLOWED_HOUSEHOLDS` and
the server's `ANTHROPIC_API_KEY` entirely: a household pays for its own calls,
and a household with no key has no Claude. Nothing falls back.

**How to get a key: one sheet, two places.**

- The text lives once, in one widget:
  - what the key is for: import, receipts, labels and Ask, paid by the
    household's own Anthropic account;
  - how to get one: sign in at the Anthropic console, make a **workspace for
    Ansi** with a **monthly spend limit**, and create a key named Ansi in
    it;
  - then paste it into Ansi under Account → *Claude*.
- **A Claude door with no key** stays visible. Tapping it opens that
  widget as a sheet, ending in *Set up in Account* (→ Account → *Claude*).
- **The Claude screen** shows the same widget beside the paste field,
  without the button. There is no second copy of the words.

**When the key fails.**

| What happens | Ansi does |
|---|---|
| Anthropic refuses the key (401 or 403) | status *refused*. Every Claude door says *Your household's Claude key was refused. Set a new one in Account.* |
| Credit balance too low, or a spend cap reached (a 429 whose `error.details.error_code` names one) | status *out of credit*, and the doors say so. The next good call clears it |
| Busy (any other 429, or 529), which may be the workspace's own monthly limit | *Claude is busy, or your Ansi workspace has reached its monthly limit. Try again in a minute, or check the limit in the Anthropic console.* The status is unchanged |
| The ciphertext won't open (the KEK is lost or was retired) | status *paste it again*. The doors say *Ansi can no longer read your household's Claude key. Paste it again in Account.* Nothing else is lost |

**Rotating the KEK: two equal slots, re-sealed as they are used.** Neither
slot name means current: whichever holds the higher `k<N>` seals, and either
opens. A secret can't be read back, so a rotation never moves a value.

1. The operator generates the next KEK (id `k2`) straight into the slot that
   does not seal (`CLAUDE_KEY_KEK_B`, say). From the next call it seals.
2. A function opens a ciphertext with whichever KEK its stored id names. If
   that is the older one, it re-seals the key with the newer KEK and writes it
   back.
3. A read-only query counts the households still on the old id. When it
   reads 0, or after a set time, the operator unsets the old slot. A
   household that didn't use Claude in that window sees *paste it again*.
   The next rotation writes `k3` into that free slot.

No operator-run bulk job is needed, so nobody handles the service-role key.

**The server's key goes.** The owner sets his household's key like any
member: he pastes it under Account → *Claude*. The operator then unsets
`ANTHROPIC_API_KEY` and `IMPORT_ALLOWED_HOUSEHOLDS`, which no function reads.
No code moves a server key into a household.

**Local dev.** A dev KEK goes into the local functions' uncommitted env file
(`.env.local`, generated without printing it). The developer then sets their
own key for the dev household through Account → *Claude*, or with one
`set-claude-key` call as the dev user, the same path the app uses. The
functions have no fallback key.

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

**Sign-up stays OFF.** The anon key is public,
and an open sign-up would let a stranger provision a household (SECURITY.md;
cloud-setup §3c). Each person's account is still created by the operator.
What changes is the first sign-in: an account with no household gets *Start
a household* or *Join with a code*, so the operator no longer seats anyone
anywhere.

| Step (cloud-setup) | After |
|---|---|
| `IMPORT_ALLOWED_HOUSEHOLDS`, and adding each new household to it (§3b) | **gone** |
| `ANTHROPIC_API_KEY` (§3b) | **gone**, once the owner has pasted his key in Account → *Claude* |
| `CLAUDE_KEY_KEK_A` / `_B` (§6) | **new, one-time**: generated straight into the secrets; again only on a rotation |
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

## 9. The schema

The tables keep their old names, because phones in the field read them.

| App word | Schema |
|---|---|
| Household | **`family (id, ai_key_secret_id, ai_key_kek_id, ai_key_last4, ai_key_state, timestamps)`**. Its id is the household's old `cookbook_id`, so `household.cookbook_id` and the nine shared tables' `household_id` point at it. Deleting a home never touches the household's anchor. No name |
| Home | a `household` row |
| Member | **one `household_member` row per person**, keyed to the family (its `household_id` holds the family id), with `lives_in` naming the home |
| One household per person | a unique index on live `household_member(auth_user_id)` |
| The claim | `household_id` = the home you live in; `member_id` = your one row |
| RLS | home tables: the row's home is in your family. Shared tables: the row is your family's. One lookup each |
| Sync streams | home rows by the claim; shared rows by `cookbook_id`; members by family; the family's key status, as an explicit column list without the secret's id or the KEK's |
| Invites | name the family. Joining asks for a home |

Moving from the per-home rows loses nothing:

- **One family per old cookbook id.**
- **Several rows in one family.** A person who had a row in each of a
  household's homes keeps one. Their plan eaters and ticks re-point to it.
- **Two households.** Nobody is in two households, so there is nothing to
  resolve. A guard refuses the migration, naming the people, if anyone ever
  is.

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
