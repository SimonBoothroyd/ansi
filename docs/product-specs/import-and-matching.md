**Status:** Shipped (step 8) · **Scope:** Ansi v1 · **Supersedes:** spec §5 (Import) mechanics
**One-liner:** Imports run online, so matching is a server-side job — the phone never fuzzy-matches. Extraction proposes, a human confirms, and corrections quietly grow the vocabulary.

> §3, §4, §6, §8 and §9 were rewritten at the step-8 close-out to describe **what
> shipped**, not what was planned. The pipeline that landed differs from the
> original draft in four ways worth knowing before you read on: there is **one
> forced LLM path** (JSON-LD is a cheaper *input*, never an LLM-free bypass);
> extraction is **ingredient-blind but unit-aware**; there is **no silent
> auto-stub** (a no-match surfaces to the user); and reconciliation is **one
> merged editable screen**, not the three-state triage the draft described.
> §5, §7 and §10 stand as written. The build is recorded in exec plans
> [0014](../exec-plans/completed/0014-import-foundation.md)–[0019](../exec-plans/completed/0019-import-integration.md).

---

## 1. Scope

This doc details two things the main spec left open: how ingredients are stored for matching, and how imported recipe lines are reconciled against them. It covers the full path from "paste a link / take a photo" to "recipe committed with every line resolved to a known ingredient."

**In scope:** intake, extraction, normalization, the match cascade, the reconciliation screen's data contract, create-new at review and the stub lifecycle, and the offline story.
**Out of scope:** the recipe page/cook mode UI, meal planning, the batch cook plan, and the shopping list (all covered elsewhere). The chip *rendering* lives with the recipe page, but the step storage model and the import-time alignment that feed it are specified here (§4.6). The unit system is assumed to exist already — it does not, everything here depends on it (spec §4, "build FIRST").

---

## 2. Key architectural decision — matching is online-only

Matching only ever happens at **import time**, and import is **always online** (we're either calling a vision model or fetching a webpage). Nothing offline needs to fuzzy-match: browse, cook, plan, and shop all operate on data that was already resolved at import.

This single observation removes the two hardest problems:

- No on-device embedding model.
- No shipping an 8,000-row reference vocabulary to the phone.

**Consequence:** the entire match engine lives server-side (Supabase Edge Function or Postgres RPC). PowerSync syncs only the human-readable, already-resolved ingredient rows down to the device for browse/cook. The match index and the large USDA reference set stay on the server.

Keep two paths mentally separate; they are different problems (see §10):

- **Machine proposes → human confirms** = import reconciliation. Online. Fuzzy.
- **Human picks directly** = the "Add ingredient" search screen during manual recipe editing. Offline. Exact/prefix lookup over a small synced set.

### ADR-0004, reaffirmed by the step-8 build

Step 8 changed the *shape* of extraction — one forced LLM path, and the LLM now
also does within-recipe step→line alignment — which touches ADR-0004's wording
closely enough to be worth stating explicitly:

**[ADR-0004](../decisions/0004-matching-is-online-only.md) stands, unamended.**
Matching is still deterministic and still server-side; the model still never sees
the ingredient vocabulary and still never matches. What it gained is *unit*
awareness (`UnitHints` — the canonical unit catalog, accepted imprecise words,
size adjectives, and generic count-measure nouns; never the ingredient vocab and
never the per-ingredient measure table) and *within-recipe* alignment (which line
of **this same extraction** a step word points at, by index — no vocabulary is
consulted, so the rule holds).

Per the knowledge-base rule that decisions are immutable, this is deliberately a
**note in the spec, not a new ADR and not an edit to ADR-0004**: nothing was
reversed or superseded, so there is no decision to record. A new ADR becomes
warranted only if the back-pocket option in
[0014](../exec-plans/completed/0014-import-foundation.md)'s decision log is ever
taken — putting an LLM over the household vocab to close a synonym gap — because
*that* would reverse ADR-0004's core claim.

---

## 3. Pipeline overview

Webpage and photo diverge only at **intake**. From the `RawBlob` on, every source
runs the identical path — including the LLM stage. **JSON-LD is a cheaper input,
not a bypass**: it feeds better text into the same sanitize call.

```mermaid
flowchart TD
    A1[Webpage URL] --> B1{JSON-LD present?}
    B1 -->|yes| C[RawBlob source=jsonld]
    B1 -->|no| C2[RawBlob source=page_text]
    A2[Photos] --> B3[Vision transcribe] --> C3[RawBlob source=transcription]
    C --> D
    C2 --> D
    C3 --> D
    D["① sanitize · structure · align<br/>LLM — ingredient-blind, unit-aware"] --> E[ExtractionResult]
    E --> F[normalize each ingredient_text §7]
    F --> G[match cascade vs household vocab §6]
    G --> H[ReconciliationPayload → the app]
    H --> I["Review recipe — one editable screen §8"]
    I -->|Save| J[Commit through PowerSync]
    I -.create-new.-> K[flesh-out form at /ingredients/new?name=… → one Save → back; the line resolves to the row §9]
    J -.correction.-> L[Raw string written back as an alias]
    K -.a person picks.-> M[USDA search fills the draft — the row is written by that same Save, still a stub]
```

The stages, and who owns each:

| # | Stage | Where | Deterministic? |
|---|---|---|---|
| 1 | **Intake** — URL → JSON-LD or page text; photos → a faithful vision transcription | `_shared/jsonld.ts`, the adapter's `transcribe` | fetch/parse yes; transcribe no (LLM) |
| 2 | **① sanitize · structure · align** — `RawBlob` → `ExtractionResult` (§4) | the `ExtractAdapter` (Claude Haiku 5.5, thinking off) | no — always an LLM |
| 3 | **Normalize** — `ingredient_text` → `match_text` (§7) | `_shared/normalize.ts`, called **inside** `match.ts` | yes |
| 4 | **Match** — the cascade, bands + candidates (§6) | `_shared/match.ts` + the Postgres seam `match_db.ts` | yes |
| 5 | **Reconcile** — one merged editable review screen (§8) | `app/lib/features/import` | human |
| 6 | **Commit** — recipe, groups, lines, aliases in one local transaction; step refs remapped index → `line_item_id`; creates no ingredient (§9) | `SqliteImportRepository.commit` | yes |

Stages 1–4 are the `import-recipe` edge function; 5–6 are the app. The boundary
between them is the `ReconciliationPayload` — the frozen contract in
`supabase/functions/_shared/types.ts`, mirrored in Dart and pinned by a golden
payload test on both sides.

**The invariant that runs through all six: never invent.** No fabricated
ingredient, quantity, unit, time, serving count or step. Absent or ambiguous ⇒
flagged (`parse_warnings`, low `confidence`, a preserved range the user resolves)
— never guessed. This is why a human sits in the loop at stage 5, and it is a
scored, disqualifying dimension of the provider benchmark.

---

## 4. Extraction

**One forced LLM path.** Every import — JSON-LD, page text, or photo — runs through
the same single LLM stage, **① sanitize · structure · align**. The original design
had JSON-LD skip the model entirely; that was dropped in
[0014](../exec-plans/completed/0014-import-foundation.md) for three reasons: it
halved the code paths to test, it removed the awkward gap where a JSON-LD import
had no step→ingredient chips (nothing had aligned them), and import was
online-only anyway (§2), so a "no-LLM" path bought no capability. JSON-LD's real
value survives intact — it is *much better input*, so extraction quality is
higher and the token bill lower.

### 4.1 Webpage

Fetch the URL and parse **every** `schema.org/Recipe` JSON-LD block →
`RawBlob{source: "jsonld"}`. Absent or malformed ⇒ fall back to the page's text →
`RawBlob{source: "page_text"}`. Both are inputs to ①, not outputs. The parser is
ported from the seed pipeline's `mine_recipes.ts`, which already did this job.

### 4.2 Photo (incl. multi-page)

Photos go through a **faithful-transcription** vision call first (image bytes →
`RawBlob{source: "transcription", text}`), then the *same* ① as everything else.
Two calls, deliberately: transcription and structuring are different skills with
different failure modes, and splitting them lets the transcription model change
without touching the structuring prompt. Multi-page is in scope — all page images
go in a single vision call and the model merges them into one transcription.

The phone downscales each page to a longest edge of ~1,568 px and re-encodes as
JPEG before upload (off the UI isolate; any decode failure passes the original
bytes through rather than failing the import). The server repeats the downscale as
a safety net. A raw 12 MP photo is wasted tokens and risks the edge payload limit.

### 4.3 Model choice

**Claude Haiku 5.5** (`claude-haiku-5-5`) **with thinking off**, chosen by
measurement, not taste. Lane D ([0018](../exec-plans/completed/0018-import-benchmark.md))
first picked Claude Haiku over GPT and Gemini on the human-blessed gold labels,
because GPT's recall collapses on dense recipes. Haiku 5.5 then replaced Haiku 4.5
on the same gold: line-F1 about 99% against 98%, fewer dangerous errors, chips
that read word for word more often, and about $0.0024 an import against $0.017.
It runs adaptive thinking by default; the adapter sends `thinking: {type:
"disabled"}`, which the prompt is tuned for and which keeps a call inside its
budgets (thinking tripled the output and timed out a third of the gold). It
takes no `temperature`, so a run is not deterministic; the eval reads several
samples, not one. Prompt caching on the static instruction block keeps repeat
imports cheap.

**The model does not see the ingredient vocabulary and does not match** (ADR-0004,
§2). It *is* unit-aware: `UnitHints` hands ① the canonical unit catalog, accepted
imprecise words (`pinch`, `dash`, `handful`, `to taste`), size adjectives, and the
generic count-measure **nouns** (`clove · head · sprig · loaf · block · slice ·
can · bunch · stalk`) — so "2 garlic cloves" lands as `unit: "clove"` instead of
being force-fit onto `piece`. Those nouns are counting words. The per-ingredient
gram/ml basis that rides on *one* ingredient (a garlic clove ≈ 3 g, a 400 g can)
is **not** in the hints and never reaches the model.

Use the provider's **native structured-output / JSON-schema mode**, not a "please
reply in JSON" instruction — the review screen needs guaranteed-parseable output.

**The id is the pin.** `claude-haiku-5-5` is the complete identifier — no alias,
no `-latest`, no date suffix to append — so the provider cannot move the app onto
a different model; only an edit to `CLAUDE_IMPORT_MODEL`
(`supabase/functions/_shared/adapters/claude.ts`) can. That constant is also what
a run record's `model` field reports, so the id in `evals/runs/` is the id that
was on the wire. Changing it is a change to the app's hardest correctness
surface, not a config tweak: it means re-running the extraction eval against the
blessed gold and reading the never-invent ledger before it ships
([`evals/AGENTS.md`](../../evals/AGENTS.md)).

### 4.4 Extraction output contract

The authoritative definition is `supabase/functions/_shared/types.ts`
(`ExtractionResult`); this is that shape, annotated. The
`ReconciliationPayload` the app receives is the same object with each line
wrapped as `{raw, band, candidates}` (§6).

```jsonc
{
  "title": "Weeknight Chicken Curry",

  // --- Servings & yield: attempt a number, flag when genuinely unclear -------
  "servings_base": 4,                 // number | null — null ⇒ SERVES stays empty
  "servings_raw": "Serves 4–6",       // string | null — the printed text, verbatim
  "yield_raw": null,                  // "Makes 1 cup" — a yield that ISN'T portions

  // --- Printed times. A single value is a number; a printed range is a pair --
  "total_time_seconds": 3600,         // number | {low_seconds, high_seconds} | null
  "cook_time_seconds": { "low_seconds": 900, "high_seconds": 1200 },

  // --- Shelf life of the FINISHED dish, only as the source prints it ---------
  "keeps_for_days": 3,                // fridge days | null; a range's low end
  "freezable": true,                  // true only when the source says it freezes
  "freezer_days": 90,                 // printed freezer window | null (1 month = 30)

  // --- Honesty flags (never-invent) -----------------------------------------
  "truncated": false,                 // the SOURCE was deliberately incomplete
  "image_quality": "ok",              // ok | degraded | poor
  "parse_warnings": [],               // e.g. "text cut off at bottom"

  "groups": [
    {
      "name": "for the curry",        // string | null when the recipe isn't grouped
      "line_items": [
        {
          "qty": 900,                 // number | null — null when a range, below
          "qty_low": null,            // "4 to 6" → 4
          "qty_high": null,           // "4 to 6" → 6   (never collapsed to one number)
          "unit": "g",                // catalog unit id when it maps; else the printed word
          "unit_mappable": true,      // false ⇒ `unit` holds a raw phrase for the UI to resolve
          "ingredient_text": "chicken thighs, boneless",  // identity, AS WRITTEN
          "notes": null,              // non-identity prep/usage: "juiced" | "zested"
          "raw_amount": "900g",       // the full printed amount, verbatim — never lost
          "optional": false,
          "confidence": 0.97          // model self-reported, per line
        }
      ]
    }
  ],

  // --- Tokenized method; refs are by FLATTENED LINE INDEX here (§4.6) --------
  "steps": [
    { "tokens": [
        { "t": "text", "s": "Dice the " },
        { "t": "ref", "refs": [3], "label": "onion",
          "mention": "new",           // new | rementioned | fraction
          "portion": null },          // optional sub-amount, transcribed from the step
        { "t": "text", "s": " and soften for " },
        { "t": "timer", "low_seconds": 600, "high_seconds": 900 }
      ] }
  ]
}
```

Import emits only `text`, `ref` and `timer`. A step's own amount (the
`amount` token, product-spec §"A step's own amount scales") is marked by the
cook in the method editor, never by the model: the models marked far more than
the cook would, and a phone older than the step-amount build cannot read one.

These fields carry the never-invent invariant, and they are the ones to preserve if
this contract is ever touched:

- **`qty_low`/`qty_high`** — a printed range is kept as a range. The *user* picks
  the number at review; nothing auto-picks.
- **`unit_mappable: false`** — the printed amount didn't map to our catalog, so
  `unit` holds the raw phrase and the UI resolves it. Better an honest "needs you"
  than a force-fit unit.
- **`raw_amount`** — always the full printed amount, verbatim. Whatever ① decides
  about `qty`/`unit`, the source text survives, and the review screen shows it
  beneath the line ("from source: …").
- **`servings_base: null` + `servings_raw`** — "Makes 1 cup" is a real null, not a
  guessed 4 and not a 1: the recipe is saved saying no servings.
- **`keeps_for_days` / `freezable` / `freezer_days`** — read from wherever the
  source states how the finished dish keeps (a "Fridge life" banner, the intro,
  a step, a note), never inferred from the kind of dish. A range takes its low
  end, a week is 7 days and a month 30. Room-temperature storage and a
  component kept on its own ("the dressing keeps a week") set nothing, and the
  sentence stays in the step or line text as printed. The review's header form
  starts from these values; with nothing printed it starts unset.
- **`truncated`**, **`image_quality`**, **`parse_warnings`**, per-line
  `confidence` — the shaky-import signals, asked of the model in the same call.
  They are rendered at the top of the review screen, never swallowed.

**The page itself rides along, for the screen that has room to show it.** Two
additive fields carry it: `source_text`, the fetched page's visible text —
bounded at `SOURCE_TEXT_MAX_CHARS` (20,000 characters, far under the 120,000 the
prompt may read, because this copy crosses the wire on every import and is read
by a person) — and, per line, `source_span` `{start, end}` into that exact
string. Both are **omitted when there is nothing to say**: a photo import
carries neither (its pages are files the phone already holds), and so does a
link whose intake produced no text, so those payloads are byte-identical to the
ones before the fields existed. The span is **located, never guessed**
(`_shared/source_span.ts`): the line's own verbatim printed words are looked for
in the string the payload is about to carry, and a range is emitted only where
they can be pointed at unambiguously — the model emits no offsets and is never
asked for any. A line nobody can place simply has no span, and the wide review
(`design-docs/wide-screen.md`) then draws the plain page. A lit range on the
wrong words would tell a reader the page said something it did not, which is the
never-invent rule in its smallest form.

Two more shape notes: `notes` splits non-identity prep off the identity string
("Juice of 1 lemon" → the **lemon** is the ingredient, `notes: "juiced"` — so
shopping buys a lemon and never invents a juice volume); and **timers are tokens,
not a step field**, because one step can print three of them.

### 4.5 Cross-model consensus — deferred, with conditions

We considered running two models and comparing outputs to flag hard-to-parse cases. **Deferred**, because:

- Outputs are rarely textually identical even when both are correct ("2 garlic cloves" vs "2 cloves garlic"), so a naive string diff false-positives constantly and forces a semantic diff engine — the actual work, and its own source of bugs.
- The failure mode we care about (blurry photo) is exactly where two models can **agree and both be wrong** — correlated errors defeat the premise.
- There's already a human in the loop at reconciliation, so a disagreement flag gates nothing; it's a nice-to-have, not load-bearing.

**Cheaper flags we get first:** the model's self-reported `image_quality`/`confidence` (§4.4), and a high no-match rate at reconciliation (half the lines unmatched ≈ a parse that went sideways).

**If** the calibration eval (§11) shows bad images still slipping through unflagged, add a **coarse, document-level** consensus check between two *different* models: same ingredient count? same step count? quantities within ~10%? If those broad strokes disagree, flag the whole import "review carefully" and float it to the top of the queue. Never do per-line reconciliation between the two models — that's where effort-to-value collapses.

### 4.6 Step ↔ ingredient references ("chips")

Steps render with inline ingredient chips, and cook mode highlights the same references larger. The feature is easy *only* if the link from a step word to an ingredient is stored as **data**, not detected at render time. Runtime free-text detection would drag the exiled matching problem back onto the device (and it runs offline) — don't.

**Storage — tokenized steps, not strings.** A step is an ordered list of tokens: plain-text spans interleaved with ref tokens. A ref carries the line item(s) it points at and the surface label to show; it never stores a quantity.

```jsonc
{
  "tokens": [
    { "t": "text", "s": "Combine the " },
    { "t": "ref",  "refs": ["<line_item_id>", "<line_item_id>"], "label": "dry ingredients" },
    { "t": "text", "s": " in a bowl. Dice the " },
    { "t": "ref",  "refs": ["<line_item_id>"], "label": "onion" },
    { "t": "text", "s": " and soften." }
  ],
  "timer_seconds": 600
}
```

**The LLM only ever chooses a reference, never a number.** Chip quantities are looked up live from the referenced line item and scaled with everything else. The model picks *which* line item a word refers to; it never supplies the amount — so a chip can't invent or drift from a wrong quantity, and numbers can never contradict the ingredient list. The worst failure is a chip pointing at the wrong ingredient: visible on the page, one tap to fix.

**Alignment is by index, not vocabulary.** In the extraction call the model already has both the steps and the recipe's own ingredient lines, so it grounds each mention to a line item **by index into that same extraction** (§4.4). This is *not* vocabulary matching — it never touches the household vocab, so the §4.3 rule holds. On commit, indices remap to real `line_item_id`s. Because refs point at line items, chips inherit vocabulary resolution for free: once a line item resolves to "Yellow onion" at reconciliation, every chip referencing it shows that; a stub line item still chips fine (name only, no macros — consistent with the honest-numbers rule).

**Collective references — the "dry ingredients" case.** A ref may point at a *set* of line items. Two render rules keep this safe:

- **Quantity shows only on a single-ingredient chip.** A collective chip ("the dry ingredients") is a highlight aid with no number — you can't meaningfully sum flour + baking soda across units anyway, so the risky wrong-quantity mode simply doesn't exist for collectives. A wrong *member* is low-stakes and editable.
- **`mention` decides whether a chip shows a number, and the model classifies it.**
  The draft's heuristic — "the first reference carries the number" — turned out to
  be brittle (recipes reorder, and a first mention is often the incidental one), so
  the shipped contract asks the model directly:
  `mention: "new" | "rementioned" | "fraction"`. A `new` mention renders the line's
  scaled quantity; a `rementioned` one renders quantity-less ("add the rest of the
  stock"); `fraction` marks a partial use. **The model still never emits a number** —
  it classifies the phrase, and the chip derives its amount live from the line item.

- **A ref may carry an optional `portion`** — the sub-amount the step itself names
  (`{qty, qty_low, qty_high, unit, qualifier}`). This was a deferred extension in
  the draft; the parsley case ("2 tbsp + ½ cup parsley" used across three steps)
  forced it into the frozen contract. It stays inside never-invent because the
  number is **transcribed from the step text**, never computed: a relative word
  ("half", "the rest", "for garnish") lands in `qualifier` and renders relative,
  with no made-up amount. If the step portions don't sum to the line total, that is
  **flagged**, never reconciled by inventing.

  A ref's displayed number is therefore a three-step fallback: `portion` if the
  step named one → else the line's scaled quantity on a `new` mention → else
  quantity-less. `portion: null` (the common case) behaves exactly as the draft
  described.

  *Worked example — split usage.* With 200 ml cream in the list and no portion
  tagged, "Add half of the **cream `200 ml`**" then "Add the rest of the
  **cream**". The number reflects the ingredient list and scales cleanly (double →
  400 ml, "half" still reads "half"), at the cost of slightly overstating the first
  mention — which a `portion` now fixes when the step spells the amount out.

- **Rendering is a structured token fold, never a text match.** The recipe page
  folds `text` / `ref` / `timer` tokens into widgets. Detecting ingredient names in
  prose at render time would drag the exiled matching problem back onto the device,
  offline — precisely what ADR-0004 forbids.

**Degradation.** Any mention the model won't confidently link stays plain text. A step with zero refs is still a good step; a recipe with zero chips is still a good recipe. Prompt the model to link only when confident. Two cases lean on this deliberately: a "pinch of salt" with no matching line stays text (never fabricate a line for it), and a **sub-recipe reference in a method step** ("add the aioli") stays text — the step-token `ref`-to-a-recipe variant is future work ([tech-debt tracker](../exec-plans/tech-debt-tracker.md)). An ingredient-**line** sub-recipe reference ("¼ cup Romesco Aioli (page 38)") is different since step 8.6: extraction still emits it as a plain line (unchanged, never fabricated into a link), but matching may return a household recipe title as a `recipe_candidates` offer (§6.1) that the review screen renders as a chip — a human links it, or it commits as plain text exactly as before.

**Editing — shipped (0022).** The manual editor was to get an @-mention picker; it stayed stretch in [0017](../exec-plans/completed/0017-import-client.md) and was then **dropped rather than built** — the convention needed teaching, and it competed with a real `@` in prose. What shipped instead: a step is a card, its prose is a real editable sentence, and a chip is a **highlighted word inside it**; you make one by selecting a run of text and saying what it is. An imported method opens editable with every chip and timer intact, and the editor now writes this tokenized shape for **every** recipe. The contract above is untouched — no new token variant, no new field, no server change. Detail: [product-spec.md](./product-spec.md) "The method".

*Naming note:* the Dart mirror calls this field `MethodRef.amountRule` with the values `showAmount` / `hideAmount` / `partial` — plain language for the same three JSON values, which are unchanged. The wire format here is the contract; the Dart name is not.

### 4.7 The wait — what bounds it, and what the person sees

Behind one call to `import-recipe` the server runs intake → extract → match in
sequence. From photos it runs the model **twice** (transcribe the pages, then
write the recipe out), which is why the photo door is the slow one and the one
every deadline has to be sized for.

**The answer is a stream.** `import-recipe` responds `text/event-stream` and
emits an event as each stage lands, so the phone is *told* where the server has
got to rather than guessing from a clock:

| Event | Data | When |
|---|---|---|
| `plan` | `{stages}` | first, before any work — the ids this import will walk |
| `stage` | `{stage, elapsed_ms}` | as each one completes; `elapsed_ms` is the server's clock from the moment the request arrived, so `received` covers the upload |
| `heartbeat` | `{elapsed_ms}` | at most every 10 s *during* a model call, and only because the model produced output since the last frame |
| `result` | the `ReconciliationPayload` | last, on success |
| `error` | `{error}` | last, instead, on failure |

The stage ids are the contract — `received`, then `fetched` (link) or
`transcribed` (photos), then `sanitised`, then `matched`. The **wording is the
app's** (`app/lib/features/import/domain/import_stage.dart`), because copy
belongs where the screen is, and a stage id a build does not recognise is
ignored rather than drawn as a blank row. An *event* id a build does not
recognise is ignored the same way — which is the property that let `heartbeat`
be added without shipping a client first, and the reason the reader restarts
its silence clock on **every** frame, known or not.

A heartbeat carries nothing to show, and it is deliberately not a clock tick:
it is sent because the model emitted text, so it means "still working", not
"still connected". That keeps silence meaning what it always meant — something
is wrong — rather than "the model is being slow".

One consequence is load-bearing: **the HTTP status is committed before the work
runs**. A failure after the first byte therefore arrives as an `error` event
carrying the same sentence the JSON status path used to carry, not as a 4xx/5xx.
Everything knowable *before* the pipeline starts — the method, a malformed body,
an unusable request — is still a plain JSON status, because nothing has been
promised yet.

**The model calls stream.** Both of them ask the provider for `stream: true`
and reassemble the deltas into the same response object a non-streaming call
returns, so nothing downstream — the decoders, the usage parsing, the saved
responses in `evals/runs/` — can tell the difference. It is not about showing
text as it arrives; nobody reads a JSON payload being typed. It buys three
things a buffered call cannot have: a **silence** timer instead of a wall clock
(20 s with nothing on the wire ends an attempt; a slow-but-flowing answer is
left alone), **no retry once generation has started** (the aborted attempt was
fully generated and billed upstream, so a second copy is pure waste), and **no
retry started into a budget too small to finish in**. Those three are what a
real import hit: a 45 s per-attempt cap aborted a sanitise that was working,
retried into the 13 s left, and aborted again — two paid answers, a 504 on the
phone, and nothing saved.

**The timeout ladder.** The stream and its heartbeats move what each rung
measures. The platform's idle timeout bounds the longest **silence** inside the
call rather than the call itself — and since a model call now heartbeats, a
model budget is not a silence at all, which is what lets it be sized by what
the model needs instead of by what the platform tolerates. The client holds two
deadlines because there are two different ways for this to go wrong and only
one of them is a duration. The numbers are written out in full where the
client's live (`app/lib/features/import/data/remote_import_repository.dart`):

| Rung | Budget | Where |
|---|---|---|
| client, longest silence | 90 s | `edgeSilenceTimeout` — the gap between events, restarted by every one of them |
| platform idle timeout | 150 s | Supabase's own cut-off for a response that has sent **nothing** |
| client, total | 240 s | `edgeInvokeTimeout` |
| platform wall clock | 400 s | Supabase's ceiling on one whole invocation |
| heartbeat interval | 10 s | `HEARTBEAT_INTERVAL_MS` (`import-recipe/index.ts`) |
| intake, whole (all redirect hops) | 25 s | `FETCH_TOTAL_TIMEOUT_MS` (`_shared/jsonld.ts`) |
| one sanitise call, all retries | 120 s | `SANITIZE_DEADLINE_MS` (`_shared/adapters/claude.ts`) |
| one transcribe call, all retries | 60 s | `TRANSCRIBE_DEADLINE_MS` |
| silence inside one model attempt | 20 s | `DEFAULT_IDLE_TIMEOUT_MS` (`_shared/adapters/http.ts`) |
| smallest budget worth a retry | 30 s | `DEFAULT_MIN_ATTEMPT_MS` |

The model budgets come from `evals/runs/`, not from the platform: the corpus's
biggest structured answer is 4,962 output tokens and its slowest generation ran
at 92 tok/s, so a bad day is ~54 s for sanitise — 120 s is a little over twice
the longest answer ever measured, and the old 60 s was *under* it. No
transcribe run exists in the corpus, so its 60 s is reasoned from what it
emits: the page text, 280–1,190 tokens for a one- to two-page recipe, ~5k at
the eight-page cap, ~54 s at the same floor.

Bytes arriving prove the server is alive, so an import must never be abandoned
merely for taking a while: the silence rung sits above the widest gap the
pipeline can now produce and below the platform's 150 s, so the app is what
gives up, with a sentence, rather than a gateway cutting in. That widest gap is
*not* the heartbeat interval, and saying so would be the flattering version.
Three things can be quiet and the worst of them wins: intake (25 s — the one
stage with nothing to report until it is done); a model call that **is**
producing (a delta landing just under one interval after the last frame, then
the idle timer ending the attempt — 10 + 20 s); and a model call that **never**
produces, which has nothing to heartbeat about and so spends every one of its
three idle windows, plus the backoff between them, as a single gap — ~64 s.
That last one is the bound, and it is what would break first if the idle timer
were raised. The total rung still exists
because a stream that dribbles forever would never trip the silence one, and it
stays above the pipeline's worst case (~160 s from a link, ~195 s from photos)
— which is itself now *larger* than the idle timeout, and fits only because the
heartbeats keep the connection warm through it. The arithmetic is a test on
both sides (`supabase/functions/_shared/timeouts.test.ts` and
`app/test/features/import/edge_import_failures_test.dart`), because the numbers
live in files nobody edits together and the failure is silent.

**Four failures, four different sentences.** A person needs to know which thing
went wrong, because the remedies differ: a site that will not serve the page
wants the *photo* door ("that site blocked the fetch … — try the photo import
instead"); a model that ran long wants the *same button* again ("the model took
too long … nothing has been saved, so it is safe to try again"); a stream that
went quiet says so ("stopped answering part way through"); and a stream that
ended without a recipe says that instead of showing a blank review screen. Every
one is safe to repeat: the import writes nothing until Save at review (§8).

**The screen is a checklist.** The reading screen draws one row per planned
stage — name, `m:ss`, and a done / running / pending mark — with each finished
row frozen at the elapsed time the server reported for it and the running one
ticking. Nothing on it is estimated, which is the point: before the `plan`
arrives it claims no stages at all. It is drawn on the board's Import review
view. A frozen "Reading the recipe…" for two minutes reads as a hang; a list
that fills in reads as work, and says *where the time went*.

---

## 5. Ingredient storage

### 5.1 Two-tier vocabulary — the biggest quality lever

Separate the thing you **match against** from the thing you **search when creating**:

- **`ingredient`** — the household's curated, lean vocabulary (a few hundred rows — the seeded template's exact counts are computed into `supabase/seed/counts.json`, never typed by hand). This is the match target and the only ingredient data that syncs to devices. Seeded small; grows through the one add flow — the **flesh-out form** at `/ingredients/new`, wherever it is opened, the import review included (§9).
- **`usda_food`** — the full USDA FoodData Central reference (Foundation Foods + SR Legacy, CC0), read-only, **server-side only**. Reached by one read-only function, `probe_usda`, when a person opens the form's USDA search (§9). Nothing reads it in the background, and it is **never matched against during import.**

Matching against 8,000 SR Legacy rows — where "chicken thigh" appears fifteen ways — produces constant wrong matches. Matching against the couple hundred ingredients the household actually uses is high-precision and easy. USDA is a lookup for *creation*, not a match target.

### 5.2 Data model

Extends spec §4's `ingredient`. Aliases become their own table (not the `aliases[]` array) so they can be trigram-indexed and so corrections write back cleanly.

The columns of record are generated from the migrations into
[`../generated/db-schema.md`](../generated/db-schema.md) (`make docs`, diffed
by `make docs-check`); what matters here is the shape:

- **`ingredient`** carries the household's own row — its name, category,
  default unit, density, macros and `macros_basis`, its explicit
  `allowed_units`, its `piece_basis_amount` (what one of it weighs, ADR-0015)
  with the `piece_source` that number came from, its `status`
  (`complete` | `stub`) and its `match_text`. `source` is provenance: `seed` · `manual` ·
  `usda_fdc:<id>` · `off:<barcode>` · `usda_declined` (a USDA fill a person
  unlinked) · `import_stub` on rows minted before plan 0025 D3. `source_label`
  is the **name** behind whichever stamp the row wears — the picked food's
  description, or a scanned pack's brand and product name — and it is what
  surfaces print, never the key inside `source`. `source_score` belongs to a
  USDA pick alone: how much of the typed name the matched description covered.
- **`ingredient_alias`** is the alias table (`alias_text` as originally seen,
  `match_text` normalized, `source` one of `seed` · `import_correction` ·
  `manual`), trigram-indexed so corrections write back cleanly.
- **`usda_food`** is the read-only reference — `fdc_id`, `description`,
  category, density, macros, `match_text` — not synced and not matched at
  import. Since plan 0029 it is searched through the BM25 index tables
  (`usda_search_token` / `_term` / `_doc` / `_stats`), which are server-only
  in the same way.
- Trigram GIN indexes on `ingredient.match_text` and
  `ingredient_alias.match_text` power the fuzzy cascade. **No embedding
  column exists**, and §6 says why none is planned.

`match_text` is computed by the normalization function on write (§7), not a pure generated column — normalization is more than lowercasing.

### 5.3 What syncs vs what stays server-side

| Data | Syncs to device? | Purpose |
|---|---|---|
| `ingredient` (resolved rows) | Yes | Browse, cook, manual "Add ingredient" search |
| `ingredient_alias` | Yes | Improves offline typo-tolerant search; small |
| `usda_food` (+ the `usda_search_*` index tables) | No | Server-only reference, read only by `probe_usda` for the create-a-new-ingredient search |
| Match indexes | No | Server-only; matching is online |

---

## 6. The matching cascade

Server-side (`_shared/match.ts`), called once per import with all lines batched,
**scoped to the caller's household** — the `household_id` claim the auth hook
stamps into the JWT, never a value from the request body. Runs cheap-to-expensive
and stops when confident.

1. **Exact normalized** — `match_text` equality against `ingredient` +
   `ingredient_alias` (§7 `normalize` runs here, inside the cascade — the
   orchestrator delegates rather than double-normalizing). → `auto`.
2. **Trigram** — `pg_trgm similarity()` over `match_text`, best-per-ingredient,
   top-3. High → `auto`; mid → `suggest`.
3. **No match** → band `none`, **empty candidates**.

**Two queries, not two per line.** "Batched" is literal: each tier takes the
whole set of distinct identities as one `text[]` and answers for all of them
(`unnest($2::text[]) … join`), so a 35-line recipe costs one exact query, one
trigram query over whatever exact did not answer, and one read of the household's
recipe titles — three round trips, whatever the recipe's length. Nothing about
the SQL grows with the line count, and a repeated identity (a long recipe naming
`tamari` three times) is asked about once, which is sound because the cascade is
a pure function of the identity text. The tiers still run in order and the
rulings are unchanged; it is only the fan-out underneath them that is gone.

**There is no embedding tier**, and that is a decision, not an omission: with
well-seeded aliases plus the learning loop (§8), trigram covers the synonym cases
we actually hit. It stays back-pocket — if the eval ever shows a real synonym gap
trigram and learned aliases can't close, that is the moment to revisit (and, per
§2, to write a new ADR).

**There is also no silent auto-stub.** The draft had step 4 mint a stub from the
raw string automatically. It doesn't: `none` surfaces to the *user*, who searches
or creates. Auto-stubbing quietly grows the vocabulary with the model's phrasing
and takes the decision away from the human the whole design puts in the loop.

### Score bands → review-screen behaviour

The band no longer decides which *screen* a line lands on (there is one screen —
§8). It decides how the line **starts**.

| Band | Score | The line starts… |
|---|---|---|
| `auto` | exact hit, or trigram ≥ **0.85** | resolved to the top candidate, collapsed, editable |
| `suggest` | trigram **0.55 – 0.85** | unresolved, with the top-3 as "did you mean" chips |
| `none` | < 0.55 | unresolved and open — search the vocab, or create-new |

Constants live in `match.ts` (`BAND_AUTO_MIN`, `BAND_SUGGEST_MIN`, `TOP_N`).
Retrieval prunes below pg_trgm's default `%` floor (0.3) so the GIN index is used;
that floor is safely under `BAND_SUGGEST_MIN`, so it can never hide a candidate we
would have surfaced. The thresholds are calibration knobs for the eval, **not** a
merge gate — and note that a band is only the starting state: a line's *validity*
(matched · range picked · unit admitted) is recomputed independently, so an
auto-matched line can still be flagged and still block Save (§8).

### 6.1 The sub-recipe tier — offered, never chosen (step 8.6)

A printed component line reads `"¼ cup Romesco Aioli (page 38)"`, and extraction
has no idea it names a recipe rather than an ingredient — deliberately: the flag
would add nothing matching can't see, and changing the contract would churn the
gold set and the benchmark (exec plan 0021 D6; ADR-0004 intact).

So matching does it. Alongside the vocab cascade, each line's `ingredient_text`
runs through the **same §7 normalizer** against the household's **live recipe
titles**, with parenthetical cross-references dropped first
(`stripParentheticals` — `"(page 38)"` is noise no title carries). Titles have no
stored `match_text` column, so the household's titles are read **once per import**
and normalized in TypeScript: one normalizer, never a SQL mirror of it.

The result is an **additive** field on the line, `recipe_candidates`
(`{recipe_id, title, score}`), **omitted entirely when empty** — a client that
predates 8.6 decodes exactly the bytes it did before, and the golden payload
fixture pins that. It is independent of `band`/`candidates`: a line may match a
vocab row *and* a recipe, and the review card offers **"↪ your recipe · Romesco
Aioli"** as a chip beside the ingredient ones.

Two fences. The tier is **stricter** than the ingredient cascade — only exact
normalized-title hits, or trigram at or above `BAND_SUGGEST_MIN`, because a stray
suggestion on a plain ingredient line is pure noise while a missed one costs one
tap in the editor's picker. And it **never auto-links**: a human taps the chip,
or the line stays plain text and commits exactly as it does today.

---

## 7. Normalization — where match quality actually lives

Applied to both the incoming `ingredient_text` and, at write time, to every `canonical_name`/`alias_text` (producing `match_text`). Symmetric normalization is what makes the cascade work.

Rules:

- **Lowercase.**
- **Singularize** — "onions" → "onion". High value. Conservative on purpose: a word that only *looks* plural is left alone — the `-ss/-us/-is/-ous` endings (boneless, asparagus, hummus, couscous) by rule, and an explicit invariant-word set (`molasses`) for the endings the rule cannot see. The set is a list, not a pattern, so `radishes` → "radish" and `peaches` → "peach" keep working; adding a word to it changes what is stored and ships with a `match_text` rewrite migration (`0022` is the model).
- **Drop leading quantity, container, and size words** — "2", "a can", "large": amount, not identity.
- **Strip prep verbs that never change identity** — chopped, diced, minced, sliced, grated — whether space- or comma-separated ("onions, diced" → "onion").
- **…EXCEPT a cut word inside a canned/tinned phrase, where it IS the product** — "canned diced tomatoes" → "tomato canned diced", but "2 diced tomatoes" → "tomato" (the fresh one). A can of diced and a can of crushed are different things on the shelf, which the gold conventions already rule (`evals/.../gold/_SCHEMA.md`: "Chopped/crushed/diced tomatoes (tinned) are DIFFERENT PRODUCTS") and the extraction prompt already honours; without this the matcher flattened them onto one row. Same shape as the `clove`/allium and `stick`/cinnamon carve-outs: the word's class depends on a noun sharing the phrase. The marker is the STATE word canned/tinned, never the measure "can" — "1 (28-oz) can chopped tomatoes" is unaffected. The active set is chopped + diced; "crushed" is held back only because it already holds the generic `tomato canned` key the seeded measures hang off — admitting it re-keys that row, which is a vocabulary move (rename, re-export, regenerate the seed), not a normalizer tweak.
- **KEEP a comma modifier when it's a form/state word** — "chicken thighs, boneless" → "chicken thigh boneless". Only prep modifiers are stripped; a form/state modifier stays (it changes what the thing is).
- **KEEP form/state words that do change identity** — this is the common own-goal. "fresh ginger" ≠ "ground ginger"; "coconut milk, canned" ≠ "coconut cream". Over-aggressive stripping collapses distinct ingredients.
- **Canonical word order: noun first, state words trailing** — so "fresh ginger" and "ginger, fresh" both land on "ginger fresh".

Worked examples:

| Raw | Normalized `match_text` |
|---|---|
| "2 large Onions, diced" | "onion" |
| "Chicken thighs, boneless" | "chicken thigh boneless" |
| "1 can coconut milk" | "coconut milk" |
| "fresh ginger, grated" | "ginger fresh" |

Implemented in `supabase/functions/_shared/normalize.ts` — the single shared
normalizer the cascade, the row writer, and the seed generator all call
(one source, or symmetry breaks). Its word sets are the strip/keep lists above;
the eval harness scores it against `evals/datasets/matching/cases.jsonl`.

**The app has a twin** (step 8.5, plan 0020 D6):
`app/lib/features/ingredients/domain/normalize.dart` ports the same phrase rules
to Dart, because the client writes `match_text` too — the picker's add-new, a
rename in the manager, and a new alias. Before the port those paths applied the
*character*-level rules only, so a locally created stub carried a `match_text`
the server would never have written and the next import's cascade missed it. The
two are pinned together by shared vectors
(`app/test/features/ingredients/normalize_vectors.json`, copied from
`normalize.test.ts`) — change one, change both, and extend the vectors, the same
habit `default_allowed_units()` and `defaultAllowedUnitSet` already keep. Since
the 8.5 close-out **every** client writer calls it, import's own commit
included — `SqliteImportRepository.commit` writes `normalizeMatchText` for the
correction alias, and a row created at review is written by the same
`saveForm` the manager's form uses (§9), so it lands the same `match_text`
the server would have written.

---

## 8. Review & the learning loop

**One screen: "Review recipe".** The draft (and the design board's v3 frames)
described a triage screen showing only the lines that need you, then a preview,
then commit. Driving it for real, that split read as ceremony — what the user
wants is to *see the recipe* and fix it in place — so it merged. The shipped
screen is a single, always-editable surface: the honest-import warnings at the
top, every line a card, the read-only method fold below rendering the same recipe
a save would write, and Save at the bottom.

- **Cards are compact by default and expand in place.** Collapsed, a line reads as
  the three-part `amount · ingredient · notes` it will be stored as, plus a plain
  "why this needs you" label — "Match an ingredient", "Pick a supported unit", "Set
  the amount" — rather than a bare dot. Tapping anywhere opens the full edit card.
- **The amount slot prints what the source printed, while that still reads as an
  amount** — an unpicked range reads `2–3 cloves`, an imprecise amount reads
  `pinch` — **except on a line whose unit the matched row cannot carry, where it
  prints nothing at all.** "1 whole lime", "1 can chopped tomatoes": the word is
  the page's and not the kitchen's — `whole` is no unit, and a `can` on a row
  measured in `400 g can` is a word the picker would never hand back — so a slot
  reading "1 whole" looks *filled* while the line is still held up. It shows its
  unset state instead, "Pick a supported unit" says what is owed, and the source
  line keeps the page's words on that row. **The parsed number is kept on the
  line**, not discarded: the amount sheet opens on it, so one chip tap resolves
  the line.
- **The source line is always visible** — `raw_amount` + `ingredient_text` as
  written, beneath the resolved values on the expanded card and on a compact row
  whose amount slot the unsupported-unit flag left blank. From a photo you would
  otherwise have no way to check what the page actually said.
- **Amount editing reuses the 7.7 quantity + unit-chip sheet**, seeded from the
  raw line — so imported lines and hand-authored lines are edited by the same
  component, with the same guardrails.
- **Unit "did you mean" chips** appear inline when the current unit isn't one the
  matched ingredient admits (ADR-0008 `allowed_units` + its measures + the
  always-admitted imprecise words `pinch`/`dash`/`handful`/`to taste`).
- **A counted line with no printed unit is validated as `piece`**
  ([ADR-0015](../decisions/0015-piece-weight-is-a-row-fact.md)), so "2 dragon
  fruit" meets the same gate as any other unit: clean where the matched row
  admits `piece` — a `piece` default carrying a piece weight — and flagged
  "Pick a supported unit" where it does not. **The review never enters a piece
  weight**: what one of a thing weighs is the ingredient's property, so the fix
  is the row's own form, opened from the chosen-ingredient row on the card, or
  another unit or measure chip. No card annotates what a count "counted as".
- **A counted line lands on the row's whole measure**
  ([ADR-0016](../decisions/0016-a-measure-that-weighs-a-piece-is-its-word.md)):
  where the matched row carries a measure that weighs what a piece weighs
  (within 1 %), a printed `piece` or a bare number becomes that measure's
  label at the moment the match resolves — arrival and re-match alike —
  exactly as a tapped chip would, and commits to the measure's id. A weighed
  row without one keeps `piece`, an unweighed row keeps the gate above, and a
  unit somebody chose is never overruled. The extraction still prints
  `piece`; the review decides.
- **Save is gated on all-valid.** A line is done when it is matched, any printed
  range has a picked number, and its unit is admitted. Until every line clears,
  Save is disabled and says how many still need you. `buildCommit` re-asserts this
  at the seam and throws rather than let a partial import reach PowerSync.
  **"Matched" means matched to a row this device can still find**: the
  per-line validation is where the server's ids meet the local vocabulary, and
  a match at a row retired since the server answered reads as *unmatched*
  there — needs a pick, holds Save, refused by `buildCommit` — because a
  tombstone has no name to print, no allowed set to validate against, and
  nothing honest to commit onto a line.
- **Never-invent flags are shown, not hidden**: parse warnings, a degraded image, a
  truncated source, and each line's own flags.

On Save, one local transaction writes the recipe (filed into the default book —
the Library renders books, so a book-less recipe would save into a place nothing
shows it), its groups and line items, and any correction aliases; step refs are
remapped from `line_index` to the created `line_item_id`s (§4.6). It creates no
ingredient: a line that needed a new one got it at review, on the flesh-out
form (§9). Local PowerSync tables are
SQLite **views**, so every write is a plain INSERT — never `ON CONFLICT`.

**The learning loop — nearly free, and the highest-value low-effort feature in the
pipeline.** When a user corrects a match (rejects an auto-match and picks another,
or accepts a suggestion), the original raw string is written back as a new
`ingredient_alias` (`source = 'import_correction'`) on the chosen ingredient. Over
a few weeks the vocabulary absorbs the household's actual phrasing ("coco milk" →
Coconut milk, canned) and matching improves with zero ML.

**Only a NAME is learned — never a line, and never a decision.** The candidate
answers for itself on two counts, because it is the only thing the loop has to
go on (below). First, a candidate carrying a **comma**, the word ***or***, a
**slash** or a **bracket** is doing more than naming one thing — "Olive oil, for
frying", "stone-ground mustard or Creole mustard" — and no future line will
print that sentence again. Second, a candidate carrying a word that points at
the **cook** rather than at the food names a *decision* rather than a thing:
"your favourite pasta", "desired berries", "any plant milk", "pasta of choice".
The next cook's favourite pasta is a different pasta, so those can no more match
a future line than a sentence can, and the marks cannot see them — "your
favourite pasta" is punctuated exactly like "brown onions". A small closed set
of words answers it, in three groups none of which appears in the name of any
food: second person and possessive (*your*, *my*, *our*), open choice (*any*,
*either*, *whatever*, *whichever*, *some*) and preference (*favourite*,
*choice*, *preferred*, *desired*, *liking*, *taste*, *optional*, *ideally*).
Either way the loop skips silently, exactly as it skips a taken name; the line
still commits against the row that was picked.

The rule is structural, not semantic
(`app/lib/features/import/domain/learnable_alias.dart`), it is asked of the
*raw* text — normalization strips commas and drops *or* and *desired* as filler,
erasing half of what gives a phrase away — and beyond those two questions it
refuses nothing: "sweet white sorghum flour" is still learned, long or not, and
so is "cooking oil spray", which a shop sells and a page can print again.

**It judges the phrase, not the phrase's relation to the printed line**, because
there is no line here to judge it against. What reaches the loop is the
extractor's `ingredient_text`, with the amount already split off it — "1 lb your
favourite pasta" arrives as "your favourite pasta" — and the printed line is
never persisted: `source_span` is additive and omitted whenever the words cannot
be pointed at unambiguously (§4.4). A comparison against the whole line, before
or after amount stripping, was never available to make.

**An alias is a name, so it lands in the household's one namespace or not at
all.** Names and aliases share `match_text` (the app's *One namespace* rule —
[`app/lib/features/ingredients/README.md`](../../app/lib/features/ingredients/README.md)),
and the commit asks the same question the flesh-out form's save asks, inside
the same transaction: does a live row already carry this text as its name or as
one of its aliases? If one does, **nothing is learned and nothing is said** —
the line has already resolved to the row the person picked, which is all they
asked for, so there is no failure to report and no decision left to make.
Two ways to get there, one answer: another row holds the text (correcting
"extra-firm tofu" onto *Super Firm Tofu* would learn *Extra Firm Tofu*'s own
name, making every later exact match between those two rows a coin toss), or
the picked row holds it already — its own name printed on the page, or an alias
it has, which is also why the loop is find-or-create rather than a blind
insert: correcting "yellow onion" onto Onion on every import must not pile up
an identically matching alias per import.

> Two shipped details beyond the bullets above: the review header's zero-state reads
> **"looks good"** (not "0 to review"), and the Save button carries a third
> label — **"Nothing left to save"** — when every line has been dropped; each
> line also shows a `low confidence NN%` badge when the extractor's own
> confidence is low.

---

## 9. Create-new at review, and the stub lifecycle

```
band `none` line
   │
   ▼
the USER chooses "create new"        ← no silent auto-stub (§6)
   │
   ▼
the flesh-out form at `/ingredients/new?name=…`, name prefilled from the
line's text — the SAME door the manager's ＋ opens
   │  · nothing is written yet, and nothing is probed at birth: the form
   │    holds a draft, and USDA is reached only through
   │    *Fill it in from ▸ Look up in USDA*, where a pick fills the draft
   ▼
one Save writes the row and its children in a single transaction
   │  · `saveForm(null, …)`: status='stub', source='manual' (or
   │    `usda_fdc:<id>` / `off:<barcode>` when the draft was filled in),
   │    match_text by the server's phrase rules
   │  · back is the only exit; confirming is optional and human (D5)
   ▼
the line resolves to that row — the ordinary matched state, by id
   │  · a second line printing the same thing finds the row in the
   │    search; nothing is created twice, and the commit mints nothing
   │  · syncs up like any other local write
   │
   ├──► surfaces in the ingredients manager (step 8.5): a stub BAND on top
   │    of the whole vocabulary at `/ingredients` — not a separate queue
   │    screen, and no table (`status='stub'` is the whole mechanism)
   │
   └──► NOTHING fills it on arrival. A stub reaches USDA only through
        *Fill it in from ▸ Look up in USDA* on the flesh-out form, where a
        person picks from the short-list. It STAYS 'stub' either way —
        confirming is a human act (D5), and so is matching.
   │
   ▼
user opens the stub in the manager → edits/fills density + macros →
  presses Confirm → status='complete'
```

**No path creates an ingredient without landing on the flesh-out form**
(owner ruling, plan 0025 D3: "move away from allowing stubs; ideally only the
seeded rows are stubs"). **The commit mints nothing.** A line resolution
carries an ingredient id or nothing, so there is neither a stub to coalesce
nor a row for the commit to create. What a person backing out of the form
unconfirmed leaves behind is a `stub`, honestly badged and named by the macro
panel — D3 forbids minting one *as a side effect*, not a human leaving a form
early. `import_stub` survives only as a legacy `source` value on rows minted
before that ruling.

**What fills a row in, precisely.** Nothing does on its own. `usda_food`
never syncs (ADR-0005), so the reference set is reached by one read-only
server function, `probe_usda`, and only when a person opens the form's
*Look up in USDA*: it ranks candidates with BM25 over the `usda_search_*`
index tables (plan 0029) and returns a short list to pick from. A pick fills
the **draft** — description, density, macros — and the form's one Save writes
it, stamping `source = usda_fdc:<id>` with `source_label` and `source_score`
([ADR-0011](../decisions/0011-one-save-one-write.md)). A barcode scan fills
the draft the same way from Open Food Facts.

**The lookup door is on every row the form opens**, not only on a stub — it
closes only where the provenance card already carries `Choose another ›` for
the food that filled the row, because that door opens the same search. A
complete row whose numbers came off a pack, and a row whose match was refused,
are both re-sourceable. The *scan* door stays a stub's: a draft fills what is
empty, and nothing on a complete row is.

One server-side companion survives from the trigger era and still matters:

- **A landed density extends `allowed_units`** through the
  `ingredient_density_unlocks_units` trigger
  ([ADR-0009](../decisions/0009-density-unlocks-both-families.md)), so the
  unlocked family is not left locked by a list materialized before the density
  existed. It fires wherever the density came from.

**Confirming is a human act** (plan 0020 D5). Nothing promotes a row to
`complete` on its own — not a trigram hit, not a barcode scan. **Macros are the
gate; density is not**: the `Mark complete` CTA is disabled without macros and the
repository refuses the same call, while a row with macros and no density
confirms fine (density controls what units are *sayable*, not whether the
numbers are honest). The reverse is available too — a `complete` row can be
un-confirmed back to `stub`.

**Why the row is written by the client, not the server.** Both surfaces were
designed ([0019](../exec-plans/completed/0019-import-integration.md)'s coordination
ledger) and both wrote the identical row. The client won because the decision to
create is the *user's*, taken at review — and since D3 it is taken *on the form*,
one row at a time, through the same repository write the manager uses. A
server-side create would mean a round trip mid-review and two places that can
mint the same row. The server writes nothing to `ingredient` at all: its half
is the read-only `probe_usda` search and the density trigger above.

Until a stub is complete it is left out of unit conversions and macro totals (the
spec's "honest numbers" rule) — a stub line is a real, plannable, shoppable line
that simply reports `incomplete` instead of a fabricated number.

---

## 10. Offline vs online search — two jobs, one underlying tool

The dividing line is **not fuzzy vs. exact** — both sides tolerate typos. It's **who acts on the result**:

- **Retrieval for a human to pick** (offline, easy). The manual "Add ingredient" screen. Typo tolerance is welcome — "chikn" should surface "Chicken thigh" in the list. It only has to rank the right row into a short, visible set; the human filters, so nothing needs calibration. Over the few hundred synced household rows this is trivial: SQLite FTS5 with the trigram tokenizer, or even an in-memory edit-distance pass in Dart. Works offline.
- **Automated matching that commits a decision** (online, hard). Import reconciliation. Auto-accepts above a threshold, produces confidence bands, and runs against the larger/ambiguous corpus (exact → trigram → none; there is no embedding tier). This is the part that must stay server-side.

| | Human picks (manual add) | Machine proposes (import) |
|---|---|---|
| **When** | Manual recipe editing | Import reconciliation |
| **Online?** | Works offline | Always online |
| **Approx. matching?** | Yes — the shared `searchRank` typo tier, guarded per token and run only when exact/prefix find nothing | Yes — full ranked cascade |
| **Acts unattended?** | No — human picks from a list | Starts a line resolved above the `auto` threshold, but a human still confirms every import |
| **Corpus** | The few hundred synced household `ingredient` + `ingredient_alias` rows | The same household vocab, server-side (`usda_food` is never a match target — ADR-0005) |
| **Where** | `features/ingredients` picker, over local SQLite | `_shared/match.ts` + `match_db.ts`, over Postgres `pg_trgm` |

The shipped `none` path shortens the distance between the two columns: an
unmatched import line drops the user into the *same* vocab search the manual
picker uses, seeded with the raw text. One retrieval idea, two calibrations.

**The line that governs the phone's half** — three tiers, the guard values, and
why the server's cascade is deliberately unchanged — is
[`../design-docs/search-and-matching.md`](../design-docs/search-and-matching.md).
Its most important sentence belongs here too: **tier 2 is retrieval for a human
to pick, never a resolution.** The import's own re-match seam
(`_findVocabRow`, which re-resolves a candidate name at commit time with nobody
looking) therefore gets the exact and prefix tiers and never the typo tier —
the one caller of the shared rule that is deliberately given less of it.

---

## 11. Calibration & evals

The band thresholds, the extraction prompts, and the provider choice are all
calibrated in `evals/`, not argued about:

- `evals/datasets/extraction/gold/` — 11 human-blessed labels over real cookbook
  photos, the `ExtractionResult` oracle. **Never mutated by a scorer.**
- `evals/datasets/matching/cases.jsonl` — the cascade's cases, regenerated from
  the current `supabase/seed/snapshot.jsonl` when the vocabulary moves (label
  drift otherwise reads as cascade defects).
- `evals/runner/score_extraction.ts` — programmatic scorers (line P/R after fuzzy
  align, qty/unit correctness, servings, §7 normalize-agreement, JSON-valid rate,
  the **hallucination / force-fit ledger**, confidence calibration) plus an
  LLM-judge for prose fidelity only. Reported per-stage (transcribe / sanitize on
  gold text / end-to-end) and per-path (jsonld / page_text / photo).

It is a **calibration tool, not a merge gate** — a benchmark that blocks merges
gets gamed, and these numbers move whenever a prompt does. Run outputs are not
committed; the datasets and gold are.
---

## 12. Receipts — the same pipeline, a different document

A photographed till receipt runs through a **second edge function**,
[`import-receipt`](../../supabase/functions/import-receipt/README.md): the same
household gate and allowlist, streaming transport, budgets, SSE
stage events and failure shapes as `import-recipe`. A receipt is smaller and
more regular than a cookbook page, and it has a printed subtotal the reading
can be checked against.

It is a separate function, not a mode of `import-recipe`, because the two
produce different contracts; everything shareable is shared (`_shared/auth.ts`,
`_shared/http_edge.ts`, `_shared/failures.ts`, the adapters, the cascade).

### 12.1 The stages

```
photos → ① transcribe (vision)  → one transcription PER PHOTO
       → join by position        → one strip + its seams
       → ② structure             → what the paper printed
       → ⑥ match the item lines  → the same cascade as §6
       → ReceiptPayload
```

Four stage ids on the wire, in order — `received`, `read`, `written`,
`matched` — carried by exactly the frames §4.7 describes (`plan`, `stage`,
`heartbeat`, `result`, `error`). The **wording is the app's**: the board's
reading checklist says "Photos received", "Photos read", "Writing the receipt
out…", "Lines matched" — the recipe reader's four rows, the third renamed for
what it writes.

The budgets are the recipe pipeline's constants, imported rather than
re-chosen: both receipt calls are strictly smaller than the calls those numbers
were sized for, so the ladder in `_shared/timeouts.test.ts` covers this function
without a second set of rungs to keep in step.

### 12.2 The join is positional, and never by identity

The photos are consecutive segments of one strip, top to bottom, overlapping a
few lines — the camera door says so, in one line of guidance. The seam between
photo *n* and photo *n+1* is **the longest run of identical consecutive lines
shared by the end of *n* and the start of *n+1***, compared with case and inner
whitespace folded away and every kept line kept verbatim. A run of one counts.
When no run is found the photos are concatenated end to end and a note says so.

**Never by item identity.** A receipt honestly prints the same item twice when
two were bought, and a joiner that noticed `TJ ORG BANANAS 3.49` twice and kept
one would delete a banana the household paid for. The only de-duplication the
join performs is positional, at the seam, of lines the earlier photo already
contributed — which is also why a seam line's `photo` is the earlier one.

That the model returns **one transcription per photo** rather than a spliced
strip is what makes this possible: the overlap is the joining instrument, and a
model asked to splice would have to decide whether a repeated line is an overlap
or a second banana, and would be believed. It is never asked. The rule is a
pure, unit-tested function (`_shared/receipt_join.ts`).

### 12.3 The reconcile figure

The server computes, over the lines it returns:

```
lines_sum_cents = Σ(item.cents − item.discount_cents)
                + Σ(not_food.cents)
                + Σ(fee.cents)
```

Tax is out, because both figures it is held against are before it. This is
returned beside the printed subtotal, tax and total, **and nothing else
happens**: the server states the numbers and stops. The review draws the join
card from them. It closes when the lines come to the printed subtotal **or** to
the total less tax: a subtotal leaves out a bag, a delivery fee or a tip the
lines carry, and may be struck before savings the lines are already net of.
Where neither agrees it names the gap to the nearer one, and that is a flag,
never a refusal — a receipt is saved either way, because the total is the
paper's and the paper stands.

A missed seam double-counts its overlap and a wrong one loses lines, so either
way the two numbers part company. That is the backstop the join rests on.

Money is **integer cents**, parsed server-side from the printed words by code
with tests (`_shared/receipt_parse.ts`), never through a float: `$3.49`, `3,49`,
`1,234.56`, `−0.55`, `0.55-` and `(0.55)` all read honestly, and anything that
cannot be read comes back `null` — which becomes a note and a `low_confidence`
line, never a zero, because a zero would add up. Tax and fee lines are `kind`
lines and are never dropped. A discount printed directly under an item folds
into that item's `discount_cents` (both printed figures survive, per migration
0044); one the model could not attach becomes its own `fee` line with negative
cents, so the reconcile still closes.

A by-weight line carries the printed weight, the printed rate and the unit as a
`units.dart` canonical id (`lb`, `kg`, `oz`, `g`) — the card prices itself from
the paper and asks for no pack. Everything else carries no weight. **The
amount and the unit are the weight**: the rate may be printed with its unit
(`$3.29/lb`, `($3.29/lb)`), and one that cannot be read is 0 and never takes
the weight with it. A weighed line's count is 1 whatever quantity was printed
beside it (four potatoes, 1.2 lb).

### 12.3a The count sub-row

Some shops print **how many on a line of its own, under the item**:

```
TOFU SPR FRM HGH PRTN OR   $23.92        ICLNPR MANGO OATMILK SKYR   $9.56 F
8 @ $2.99                                Qty 4  $2.39 ea
```

That sub-row **attaches to the item above it and never becomes a line**. The
line carries `count` (an integer ≥ 1, 1 where the paper printed none) and
`each_printed`; `amount_printed` stays the item's own printed total, which
already includes them all, so the reconcile does not move.

What moves is the **price**: a price observation is
`paid ÷ (count × pack_basis_amount)`, because the pack is what ONE of them
comes in. The count is stored on the line (`receipt_line.count`, migration
0050) and is **never carried to the next receipt** — the pack carries, the
count arrives fresh from the paper.

- **The unit is the discriminator, never the word `Qty`.** `Qty 0.73 lb @
  $2.99/lb` is a WEIGHT, so it fills `weight` and leaves the count at one;
  counting it too would divide the price twice.
- **`count × each` against the printed total is a flag, not a rewrite.** More
  than a penny per thing apart and the line keeps the figure the PAPER printed,
  arrives `low_confidence`, and a note names it.
- **A charge with no money on its own line is a `fee` carrying the totals
  block's figure** (`CARRY OUT BAG CHARGE` / `Qty 2`, then `Bag Fee: $0.05EA
  $0.10`). `Net Sales`, `Sold Items`, `Items in Transaction`, `Balance to pay`
  and every card line are never lines.

### 12.4 The model never matches, and the vocabulary learns nothing

[ADR-0004](../decisions/0004-matching-is-online-only.md) holds unchanged. The
model is shown none of the household's ingredient names; it prints what the
paper printed. The cascade of §6 then runs over each **item** line's printed
words, and because those are a store's abbreviations it answers `suggest` far
more often than on a recipe line. `auto` is returned only above the cascade's
existing threshold; everything else is a suggestion, and the review asks.

The one division the model makes is a line into the words that name the thing
and the numbers (`name_printed`), so `TJ ORG BANANAS 3.49` is not
trigram-compared with its price attached.

**No alias is learned from a receipt.** §8's learning loop is the recipe door's:
a receipt's words are one store's abbreviations, and `TJ ORG BANANAS` in the
household's vocabulary would surface in every recipe import, picker and search.
This is held by a test, not by this paragraph: `import-receipt/no_alias.test.ts`
runs the real spine over the real Postgres-backed matcher and the real recall
below with a spying executor, asserts every statement the function issues is a
`SELECT`, and guards every file the function owns against an alias table name
or a write verb.

#### 12.4.1 What the household itself remembers

The cascade alone rarely matches a till strip: a whole-string trigram cannot
score `ORG TRICOLOR QUINOA` against `Quinoa` above the suggest floor, and the
words are one store's abbreviations, not a language to tune for.

So the receipt door **recalls the household's own past answers, per printed
name** (`_shared/receipt_memory.ts`). The memory is not a new table: it is the
saved `receipt_line` rows. One batched `SELECT` per receipt, scoped to the
household from the verified token:

- The key is the trimmed, upper-cased printed name, compared with
  `upper(l.name_printed)` — **exact**, never fuzzy, and spelled as migration
  0047's index is so the index is used. Fuzzy matching is the cascade's job;
  a looser matcher here would resolve lines the cascade refused, wearing
  `confidence: 1`.
- **The latest answer wins** (`order by … updated_at desc`). A saved receipt is
  editable, so correcting the receipt corrects the memory.
- The answer is read **through the ingredient**: a retired row is no answer,
  and an older live one is used instead. A folded line is remembered as
  `not_food`. **Recall asks about folded names as well as matched ones**, so a
  line the model folded that the household has matched before arrives as
  `kind: item` with the remembered match and no suggestions. Tax and fee lines
  are never recalled.
- A recalled ingredient arrives as
  `match: {ingredient_id, confidence: 1, kind: "auto", remembered: true}` and
  **overrides** the cascade; the cascade's suggestions ride along unchanged.
  A recalled fold arrives `kind: "not_food"`, with *it is food* as the way back.
- **A recall that throws does not fail the import.** The receipt arrives as the
  cascade alone would have had it, and the error is logged.

The review says `as you matched it last time` under the chosen row, and
changing that row *is* the correction.

**The memory can be read back** on the ingredient page's folded `On receipts`
section: every distinct name the household's receipts have carried for that
row, newest first, each a tap onto the newest receipt carrying it. That makes a
mis-transcription findable — `SHELLER EDAMAME` beside `SHELLED EDAMAME` is two
keys with two answers. The section is not an alias list: the words stay on the
receipt, and the match cascade never sees them.

The **pack** carries over under the same key. A matched line with no printed
weight opens on the size **its printed name states** (`Soymilk, 64 fl oz`,
`Brick, 12 Ounce` — `sizeInPrintedName`; a nutrition claim like `12g Protein`
is not a size, and a multipack like `Pack of 6` states none, where a pack of
one is no multipack; `32 FZ` is fluid ounces), else on the pack
**these printed words** were last bought in, matched to this same row. Words
not bought under before **ask**: the row's last pack anywhere was another
product's (six Persian cucumbers are not one `Organic Cucumber`), so only a
line with no printed name at all — one added by hand — opens on it. The packs
are one batched read per receipt (`packsByPrintedName`), latest by the
receipt's date and then by the line's own edit. The stored basis figure is
carried and never re-derived, so a measure re-weighed since does not re-price a
past shop. The precedence lives in `landPack`, with the printed weight ahead of
all of them; a line whose words were last bought as another row carries
nothing.

### 12.5 The contract

`supabase/functions/_shared/receipt_types.ts`, pinned by a committed golden
payload (`import-receipt/__fixtures__/receipt_payload.golden.json`) and mirrored
by hand in Dart — the same arrangement, and for the same reason, as
`ReconciliationPayload` in §4.4. It carries the store and date as printed, the
date parsed best-effort as local wall time with no zone (a slashed date is
settled by its numbers when only one reading is a date, a dotted one is
day-first, and otherwise it is read the household's way: month-first in
dollars, day-first in every other currency; month names are read in English,
Spanish, French, German, Italian, Portuguese and Dutch), the paper's own
subtotal / tax / total, the reconcile figure, every line in printed order with
its cents, discount, kind, weight, match, up to three suggestions, its own doubt
and which photo it came from, the seams, and the notes — "what we could not
read", in the review's voice.

The fixtures behind all of it are **synthetic and say so in the file**: this
repo is public and a real receipt carries a card's last four and a loyalty
number. The owner's own live in a gitignored `__fixtures__/local/`, the same
pattern the extraction corpus uses under `evals/`.

---

## 13. Nutrition labels — one image, one call, no pipeline

The third model door, [`read-label`](../../supabase/functions/read-label/README.md),
is the ingredient form's `Fill it in from ▸ Read a label`. It exists because the
owner was typing macros in by hand off another tab, and because a great many
packs are in neither USDA's reference set nor Open Food Facts — but every one of
them has a panel printed on the back.

It borrows this pipeline's household gate and allowlist, its Haiku pin, its
photo caps and its failure shapes, and then stops borrowing. There is no
transcribe tier, because a label IS the structure. There is no cascade, because
the person already named the row — nothing here is matched, so ADR-0004 has
nothing to say about it. There is no stream: one image and one call fit inside
the platform's idle cut-off, which `_shared/timeouts.test.ts` asserts rather
than assumes, so the answer is a plain JSON body. And there is no SQL at all —
`read-label/no_write.test.ts` refuses a statement verb, the driver or the
connection string's name in any file the door owns.

**It reports what the panel printed, and only that.** The serving as printed,
the five macros per serving, and a per-100 column *only where the label prints
one* — EU packs usually do, US Nutrition Facts panels usually do not. Every
figure is nullable and a null means "not printed, or not legible": never a zero
and never a derivation. The prompt says so in as many words, and the two cases
that make it concrete are a kilojoule-only energy row (null kcal plus a note,
not a division by 4.184) and a pack with no per-100 column at all (null, not a
per-100 figure worked out from the serving). A computed column would be
indistinguishable from a printed one, and would be believed.

The arithmetic stays where it is tested. Where the label printed a per-100
column, that column fills the form's fields directly — deriving per 100 from the
serving would round the pack's own number away. Where it printed only a
per-serving column, the form enters per-serving mode and `Macros.per100From`
does the same conversion a typed-in panel goes through. What the model could not
read comes back as `notes` and is said on the form's feedback line, not hidden.

The fill is a draft, like the USDA pick and the barcode scan before it: the card
reads `From a label · not saved`, `Undo the fill` puts the fields back, and the
Save stamps `source = label_photo` — with no `source_label` and no
`source_score`, because a photograph names no food. Nothing learns and nothing
else is written (ADR-0011).

The contract is `_shared/label_types.ts`, mirrored by hand in Dart at
`app/lib/features/ingredients/domain/label_reading.dart`, the same arrangement
§4.4 and §12.5 describe. Both ends coerce identically, because null is what
tells the form to leave a field alone.
