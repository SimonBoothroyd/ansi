/// PowerSync client-side schema: the local SQLite mirror.
///
/// Every table is synced and household-scoped (sync rules in
/// `docker/powersync.yaml`), and mirrors its migration. Each gets an implicit
/// `id` TEXT primary key; do not declare it. `usda_food` and the match
/// indexes never live on-device (ADR-0004, ADR-0005).
library;

import 'package:powersync/powersync.dart';

/// Timestamp + soft-delete columns every synced domain row carries.
const _audit = [
  Column.text('created_at'),
  Column.text('updated_at'),
  Column.text('deleted_at'),
];

const schema = Schema([
  // A named collection of recipes ("Our Cookbook") holding user sections.
  Table('book', [
    Column.text('household_id'),
    Column.text('name'),
    Column.integer('sort_order'),
    ..._audit,
  ]),
  // A user-named section within a book ("Weeknight") — not a preset enum.
  Table('book_section', [
    Column.text('household_id'),
    Column.text('book_id'),
    Column.text('name'),
    Column.integer('sort_order'),
    ..._audit,
  ]),
  Table('recipe', [
    Column.text('household_id'),
    Column.text('title'),
    Column.real('servings_base'),
    Column.text('steps'), // JSON: step token arrays (step 8) / legacy text
    Column.integer('keeps_for_days'),
    Column.integer('freezable'), // 0/1
    Column.integer('freezer_days'),
    Column.integer('cook_time_seconds'), // printed cook time (step 8)
    Column.integer('total_time_seconds'), // printed total time (step 8)
    Column.text('book_id'), // → book.id (nullable)
    Column.text(
      'section_id',
    ), // → book_section.id (nullable; null = Unsectioned)
    Column.integer('favorite'), // 0/1 — the picker's Favorites tab (step 7.7)
    // What one batch makes ("makes 1 cup"). Nullable and independent of
    // servings_base. The optional second pair states the same batch in a
    // different unit family, the recipe's only mass↔volume bridge.
    Column.real('yield_qty'),
    Column.text('yield_unit'),
    Column.real('yield_qty_2'),
    Column.text('yield_unit_2'),
    ..._audit,
  ]),
  Table('ingredient_group', [
    Column.text('household_id'),
    Column.text('recipe_id'),
    Column.text('name'),
    Column.integer('sort_order'),
    ..._audit,
  ]),
  // A household word for one of what a recipe makes ("blob" = 15 g), so a
  // component line can say "3 blob". `unit` is a units.dart id; the amount is
  // absolute. Duplicate labels are legal and merge on read, oldest canonical,
  // so an offline duplicate never fails upload.
  Table('recipe_measure', [
    Column.text('household_id'),
    Column.text('recipe_id'),
    Column.text('label'),
    Column.real('amount'),
    Column.text('unit'),
    Column.integer('sort_order'),
    ..._audit,
  ]),
  Table('recipe_line_item', [
    Column.text('household_id'),
    Column.text('group_id'),
    Column.text('ingredient_id'),
    // → recipe.id. A line is an ingredient XOR a sub-recipe component (server
    // check); a component line never carries a measure_id.
    Column.text('sub_recipe_id'),
    Column.real('quantity'),
    // A units.dart id; null exactly when `recipe_measure_id` is set.
    Column.text('unit'),
    Column.text('measure_id'), // → ingredient_measure.id (nullable, step 7.6)
    // → recipe_measure.id: the sub-recipe's own word this component is
    // counted in. A line whose measure is tombstoned is unresolved, never
    // re-read as a count of the yield.
    Column.text('recipe_measure_id'),
    Column.text('note'),
    Column.integer('sort_order'),
    // 0/1: may be left out. Excluded from macros and the shop list and named
    // there; the cook plan ignores it.
    Column.integer('optional'),
    ..._audit,
  ]),

  // The active week and its planned meals.
  // One recipe broken into a feast's tasks, cached for the household on what
  // it was read from. Written once; the key, not the recipe, is the lookup.
  Table('feast_breakdown', [
    Column.text('household_id'), // the household's (family) id, as a recipe's
    Column.text('key'), // sha-256 hex of {recipe as sent, schema, model}
    Column.text('recipe_id'), // → recipe.id, for a reader
    Column.real('servings'),
    Column.integer('schema_version'),
    Column.text('model'),
    Column.text('breakdown'), // JSON: {dish, tasks}
    ..._audit,
  ]),
  Table('week_plan', [
    Column.text('household_id'),
    // ISO date of the week's first day (`household.week_starts_on`), not
    // always a Monday.
    Column.text('week_start_date'),
    Column.text('label'),
    ..._audit,
  ]),
  Table('plan_entry', [
    Column.text('household_id'),
    Column.text('week_plan_id'),
    Column.integer('day_of_week'), // offset from week_start_date, 0..6
    Column.text('meal_slot'), // free text, not a preset enum
    // A meal is a recipe, a bare ingredient or words eaten out: exactly one
    // (server XOR check). All three are nullable, so readers branch on kind.
    Column.text('recipe_id'),
    Column.text('ingredient_id'), // → ingredient.id
    Column.text('label'), // the words a meal eaten out IS
    // The amount of one portion of an ingredient meal; null otherwise.
    Column.real('quantity'),
    Column.text('unit'),
    Column.text('measure_id'), // → ingredient_measure.id (nullable)
    // Macros of one portion of a meal eaten out, `{kcal, protein, carb,
    // fat}`. Null means not stated.
    Column.text('macros'),
    Column.text('eaters'), // JSON array of household_member ids
    Column.integer('portions'), // null → defaults to |eaters|
    Column.integer('sort_order'),
    // → plan_entry.id: the planned meal this one was eaten instead of, by its
    // one eater. Null on every planned meal; a substitute is never cooked,
    // bought or costed.
    Column.text('instead_of'),
    // → plan_entry.id: the cooked batch (its first covered meal) this recipe
    // meal is eaten from. Null on a meal that is cooked; a leftover meal is
    // never cooked, bought or costed again.
    Column.text('leftover_of'),
    // → leftover.id: the fridge or freezer row this recipe meal is eaten
    // from. Never set beside `leftover_of`; never cooked, bought or costed.
    Column.text('from_leftover'),
    // → cooking.id: the pot this recipe meal is cooked in or eaten from. Null
    // until its group's first tick or pick; `leftover_of` and
    // `from_leftover` above are read-only, kept for one release.
    Column.text('cooking'),
    // → feast.id: the feast this meal is a dish of. Null on an ordinary meal.
    Column.text('feast_id'),
    ..._audit,
  ]),
  // Several dishes cooked as one meal from one plan. Its dishes are
  // `plan_entry` rows naming it, at its day, slot, eaters and portions.
  Table('feast', [
    Column.text('household_id'),
    Column.text('week_plan_id'),
    Column.integer('day_of_week'),
    Column.text('meal_slot'),
    Column.text('name'),
    Column.text('eat_at'), // "HH:MM"
    Column.text('eaters'), // JSON array of household_member ids
    Column.integer('guests'),
    Column.integer('cooks'), // how many are cooking, 1–4; nobody is named
    // → recipe.id; null makes every dish for everyone eating.
    Column.text('scale_to_recipe_id'),
    ..._audit,
  ]),
  // A feast's current plan, one row per feast under an id derived from it,
  // and the marker that planning is under way on some phone.
  Table('feast_plan', [
    Column.text('household_id'),
    Column.text('feast_id'),
    Column.text('plan'), // JSON: {tasks}
    Column.text('setup'), // JSON: what it was made and checked against
    Column.text('fingerprint'), // sha-256 hex of what it depends on
    Column.text('clashes'), // JSON: kept violations, or null
    Column.real('spent_usd'),
    Column.text('planned_at'),
    Column.text('planned_by'), // → household_member.id
    Column.text('planning_member_id'), // → household_member.id
    Column.text('planning_device'), // PowerSync client id
    Column.text('planning_started_at'),
    ..._audit,
  ]),
  // A job of a feast's plan ticked off, one row per feast and task under an
  // id derived from both; an undo sets `deleted_at`. Read only beside the
  // plan whose `planned_at` it names.
  Table('feast_tick', [
    Column.text('household_id'),
    Column.text('feast_id'),
    Column.text('task_id'), // the plan task's id
    Column.text('plan_planned_at'), // feast_plan.planned_at it was ticked on
    Column.text('ticked_at'),
    ..._audit,
  ]),
  // A feast's run on the server, as it syncs: only a hint here, for the
  // Week's badge and the feast form's lock. The planning screen reads the
  // server itself (0071), and only the server writes a run; its
  // conversation, its dishes and its leases never reach a device.
  Table('feast_run', [
    Column.text('household_id'),
    Column.text('feast_id'),
    Column.text('fingerprint'), // sha-256 hex of what the plan depends on
    Column.text('requested_by'), // → household_member.id
    Column.text('requested_device'), // where it was asked, in words
    Column.text('status'), // queued … ready | not_quite | kept | capped | …
    Column.integer('round'),
    Column.integer('turns'),
    Column.real('spent_usd'),
    Column.real('carried_usd'), // what earlier runs since the last plan cost
    Column.real('cap_usd'),
    Column.text('question'), // JSON: {tool_use_id, topic, question, options}
    Column.text('answers'), // JSON: [{tool_use_id, topic, answer, member_id}]
    Column.text('best_violations'), // JSON: what the best go still breaks
    Column.text('error'), // JSON: {message, code}
    Column.text('started_at'),
    Column.text('planning_started_at'),
    Column.text('finished_at'),
    Column.text('asked_at'),
    ..._audit,
  ]),
  // A feast's plan slid later or earlier, one row per nudge, replayed in
  // `nudged_at` order over the plan whose `planned_at` it names.
  Table('feast_nudge', [
    Column.text('household_id'),
    Column.text('feast_id'),
    Column.text('plan_planned_at'), // feast_plan.planned_at it nudged
    Column.integer('minutes'), // later when positive
    Column.text('kept'), // JSON array of the task ids that stayed put
    Column.text('nudged_at'),
    ..._audit,
  ]),
  // One feast timer made longer or shorter (0070): one row per +1 min, its
  // minutes added to that task by every device and by the server's ring.
  Table('feast_extension', [
    Column.text('household_id'),
    Column.text('feast_id'),
    Column.text('task_id'), // the plan task's id
    Column.text('plan_planned_at'), // feast_plan.planned_at it changed
    Column.integer('minutes'), // longer when positive
    Column.text('extended_at'),
    ..._audit,
  ]),
  // A timed step of a feast's plan started (0072): one row per feast and
  // task, whose timer runs from `started_at`.
  Table('feast_start', [
    Column.text('household_id'),
    Column.text('feast_id'),
    Column.text('task_id'), // the plan task's id
    Column.text('plan_planned_at'), // feast_plan.planned_at it is part of
    Column.text('started_at'),
    ..._audit,
  ]),
  // A feast's plan changed by hand (0072): one row per edit, replayed in
  // `edited_at` order over the plan whose `planned_at` it names.
  Table('feast_edit', [
    Column.text('household_id'),
    Column.text('feast_id'),
    Column.text('plan_planned_at'), // feast_plan.planned_at it changed
    Column.text('changes'), // JSON array: [{id, task: {...} | null}]
    Column.integer('serve_at'), // dinner, minutes since midnight; null: as was
    Column.text('edited_at'),
    ..._audit,
  ]),
  // A phone or browser a push reaches (0070): made by the
  // `push_device_register` RPC, never inserted here. Synced without its token;
  // the device itself changes only `rings` (*Ring on this phone*).
  Table('push_device', [
    Column.text('household_id'),
    Column.text('member_id'), // → household_member.id
    Column.text('platform'), // android | web
    Column.text('form'), // phone | tablet | computer
    Column.integer('rings'), // 0/1
    Column.text('seen_at'),
    ..._audit,
  ]),
  // A member saying they ate a planned meal (0055). Written only for the
  // member signed in on this phone; an untick sets `deleted_at`. Duplicates
  // merge on read, oldest canonical, so an offline double tick never fails
  // upload.
  Table('meal_eaten', [
    Column.text('household_id'),
    Column.text('plan_entry_id'), // → plan_entry.id
    Column.text('member_id'), // → household_member.id
    Column.text('eaten_at'), // ISO-8601 UTC
    ..._audit,
  ]),
  // What became of a batch's uneaten portions (0057), keyed to its first
  // covered meal. Read-only: the carry-over to cookings reads it once.
  Table('batch_leftover', [
    Column.text('household_id'),
    Column.text('plan_entry_id'), // → plan_entry.id
    Column.real('kept'),
    Column.real('binned'),
    Column.real('eaten'),
    ..._audit,
  ]),
  // Cooked food in the fridge or the freezer as the last release stored it.
  // Read-only: each row became a cooking of the same id (0061), and the
  // carry-over reads `batch` to find the meals one stood for.
  Table('leftover', [
    Column.text('household_id'),
    Column.text('place'), // 'fridge' | 'freezer'
    Column.text('recipe_id'), // → recipe.id, or null for words
    Column.text('label'),
    Column.real('portions'),
    Column.text('since'), // 'YYYY-MM-DD': cooked (fridge) or frozen (freezer)
    Column.text('batch'), // → plan_entry.id, the batch's first covered meal
    Column.text('gone_at'),
    ..._audit,
  ]),
  // One cooked pot, remembered: born at its group's first tick or pick, with
  // a fixed id. `made` is fixed at the first tick (null: the live sum of its
  // linked meals). `place` and `since` only on food said by hand.
  Table('cooking', [
    Column.text('household_id'),
    Column.text('recipe_id'), // → recipe.id, or null for words
    Column.text('label'),
    Column.real('made'),
    Column.text('place'), // 'fridge' | 'freezer', or null
    Column.text('since'), // 'YYYY-MM-DD', or null
    Column.text('gone_at'),
    ..._audit,
  ]),
  // One correction to a cooking: portions added (or taken) on each shelf.
  // Undo soft-deletes it.
  Table('cooking_change', [
    Column.text('household_id'),
    Column.text('cooking_id'), // → cooking.id
    Column.real('fridge'),
    Column.real('freezer'),
    ..._audit,
  ]),
  // One recipe made ahead on a day with nobody eating it: other recipes' lines
  // for it use this until `gone_at`. What is left is derived on read.
  Table('made_batch', [
    Column.text('household_id'),
    Column.text('recipe_id'), // → recipe.id
    Column.real('batches'),
    Column.text('made_on'), // 'YYYY-MM-DD'
    Column.text('gone_at'),
    ..._audit,
  ]),
  // One correction to what is left of a batch made ahead: batches added (or
  // taken).
  Table('made_batch_change', [
    Column.text('household_id'),
    Column.text('made_batch_id'), // → made_batch.id
    Column.real('batches'),
    ..._audit,
  ]),
  // One delta against a recipe line for one planned week, keyed on
  // (week_plan, recipe). Amounts are absolute.
  Table('week_recipe_line_override', [
    Column.text('household_id'),
    Column.text('week_plan_id'), // → week_plan.id
    Column.text('recipe_id'), // → recipe.id
    // → recipe_line_item.id, null exactly when `action` is 'add'.
    Column.text('recipe_line_item_id'),
    // 'include' | 'exclude' | 'replace' | 'add'.
    Column.text('action'),
    Column.text('ingredient_id'),
    // Stored only: the component graph knows no week.
    Column.text('sub_recipe_id'),
    Column.real('quantity'),
    Column.text('unit'),
    Column.text('measure_id'),
    // → recipe_measure.id, under the recipe line's rules.
    Column.text('recipe_measure_id'),
    Column.text('note'),
    Column.integer('sort_order'),
    ..._audit,
  ]),

  // Only what cannot be re-derived from the cook plan: check-off state and
  // manual/free-text entries. `cook_session` contributions are derived live.
  Table('shopping_list_entry', [
    Column.text('household_id'),
    Column.text('ingredient_id'), // null for a free-text (non-food) item
    Column.text('free_text'), // null for an ingredient
    Column.text('category'), // aisle group for a free-text item
    Column.integer('checked'), // 0/1 — check-off is on the entry
    Column.text('unit'), // preferred display unit (nullable)
    // The first day of the entry's week. Null only on a legacy row, which
    // the server stamps onto the week it was created in.
    Column.text('week_start_date'),
    // What is already at home for this week's list, as said.
    // Null until somebody says; subtracted from the derived need.
    Column.real('at_home_quantity'),
    Column.text('at_home_unit'),
    Column.text('at_home_measure_id'), // → ingredient_measure.id (nullable)
    ..._audit,
  ]),
  Table('shopping_list_contribution', [
    Column.text('household_id'),
    Column.text('entry_id'),
    Column.text('source_type'), // 'manual' | 'cook_session' (v1 stores manual)
    Column.text('source_cook_session_id'), // null in v1 (cook plan is derived)
    Column.real('quantity'), // nullable (a bare non-food item)
    Column.text('unit'),
    Column.text('measure_id'), // → ingredient_measure.id (nullable, step 7.6)
    Column.text('note'),
    ..._audit,
  ]),

  // The price ledger. A hand-typed price is a `manual` receipt with one
  // line. Money is integer cents, USD; per-basis figures are derived.
  Table('receipt', [
    Column.text('household_id'),
    Column.text('store'), // a chip word, not a row: there is no store table
    Column.text('purchased_at'), // the SHOP's date, never the scan's
    // As printed; null on a hand-typed price. Never re-derived from the
    // lines: the review reconciles against it.
    Column.integer('subtotal_cents'),
    Column.integer('tax_cents'),
    Column.integer('total_cents'),
    Column.text('source'), // 'manual' | 'photo'
    ..._audit,
  ]),
  Table('receipt_line', [
    Column.text('household_id'),
    Column.text('receipt_id'),
    // → ingredient.id. Null on a non-food line, a tax line, and a line whose
    // ingredient was retired.
    Column.text('ingredient_id'),
    Column.text('printed_text'), // what the paper said; null when typed
    // The paper's words for the thing, figures off. Never a vocabulary word.
    Column.text('name_printed'),
    Column.integer('cents'), // paid, after the discount; a fee may be negative
    Column.integer('discount_cents'),
    // How many rang up ("8 @ $2.99"); 1 unless printed. `cents` includes
    // them all; a price divides by the count and the pack.
    Column.integer('count'),
    Column.text('kind'), // 'item' | 'not_food' | 'tax' | 'fee'
    // What the cents bought, in the ingredient's basis unit (g or ml). Null
    // means the line is not a price yet. Every derived figure reads this.
    Column.real('pack_basis_amount'),
    // The pack as entered, for display: an amount in `pack_unit` (a
    // units.dart id), or a count of `measure_id` when `pack_unit` is null.
    // Nothing is derived from it.
    Column.real('pack_amount'),
    Column.text('pack_unit'),
    Column.text('measure_id'), // → ingredient_measure.id — the pack's WORD
    Column.integer('sort_order'),
    ..._audit,
  ]),

  // Household vocabulary. `macros` is the server's JSONB serialized to text.
  // `usda_food` is never here (ADR-0005).
  Table('ingredient', [
    Column.text('household_id'),
    Column.text('canonical_name'),
    Column.text('category'),
    Column.text('default_unit'),
    Column.real('density_g_per_ml'),
    // The sentence the density was said as (0053): "[amount] [unit] weighs
    // [weighs_amount] [weighs_unit]", unit ids as `recipe_line.unit` holds.
    // All four or none; the g/ml above is derived from them at write time.
    Column.real('density_amount'),
    Column.text('density_unit'),
    Column.real('density_weighs_amount'),
    Column.text('density_weighs_unit'),
    Column.text('macros'), // JSON {kcal, protein, carb, fat}; null when stub
    Column.text('macros_basis'), // 'g' | 'ml' — the per-100 basis (step 7.7)
    // JSON array of unit ids (ADR-0008); null → the client derives defaults.
    Column.text('allowed_units'),
    // What one of this row weighs, in the basis unit (ADR-0015); `piece` is
    // sayable only while set. `piece_source` is 'manual', 'borrowed from
    // <label>' or 'seed:typical'.
    Column.real('piece_basis_amount'),
    Column.text('piece_source'),
    Column.text('status'),
    Column.text('source'),
    // The USDA food a prefill copied from, and how much of the query its
    // description covered, so the form can name the match offline.
    Column.text('source_label'),
    Column.real('source_score'),
    // 0/1: a human overrode the looked-up macros, basis or density. A rename
    // never sets it; a fresh pick clears it.
    Column.integer('source_edited'),
    Column.text('match_text'),
    // The row's base price (0051): what was paid for a pack, typed on the
    // ingredient page. The pack is kept as entered and in the basis unit, as a
    // receipt line keeps it; a cost reads it only when no receipt prices the
    // row.
    Column.integer('base_price_cents'),
    Column.real('base_price_pack_basis_amount'),
    Column.real('base_price_pack_amount'),
    Column.text('base_price_pack_unit'),
    Column.text('base_price_measure_id'),
    Column.text('base_price_set_at'),
    // Where it is paid, as a store word (0052). Optional.
    Column.text('base_price_store'),
    ..._audit,
  ]),
  Table('ingredient_alias', [
    Column.text('household_id'),
    Column.text('ingredient_id'),
    Column.text('alias_text'),
    Column.text('match_text'),
    Column.text('source'),
    ..._audit,
  ]),
  // Named per-ingredient measures ("potato, large = 299 g"). The amount is
  // in the ingredient's macros_basis unit.
  Table('ingredient_measure', [
    Column.text('household_id'),
    Column.text('ingredient_id'),
    Column.text('label'),
    Column.real('basis_amount'),
    Column.integer('sort_order'),
    Column.text('source'), // amount provenance ("usda_fdc:…", "manual", …)
    ..._audit,
  ]),

  // Created server-side at onboarding. The client writes one column,
  // `portion_factor`. `auth_user_id` stays off the wire because the sync
  // rule's column list excludes it; omitting it here alone would not.
  Table('household_member', [
    Column.text('household_id'),
    Column.text('display_name'),
    Column.integer('sort_order'),
    Column.real('portion_factor'), // a usual portion, ×1 by default (0026)
    // The person is in this household now (their latest choice, 0062), so a
    // new meal lists them. Server-written. Null reads as yes.
    Column.integer('here'),
    // The home the person lives in, once the server keeps one row per person
    // (ADR-0020). Server-written; null until then, and `here` decides. Their
    // own row naming another home is how a phone notices a move
    // (`follow.dart`).
    Column.text('lives_in'),
    ..._audit,
  ]),

  // The household: its people's shared food and its homes (ADR-0020). Its id
  // is the homes' `cookbook_id`. No name; it is shown by its homes. Only the
  // Claude key's status syncs: the secret's id and the KEK's stay on the
  // server, through the stream's explicit column list.
  Table('family', [
    // The key's last four characters, for `set · ends in ab12`. Null with
    // no key.
    Column.text('ai_key_last4'),
    // none | set | refused | no_credit | unreadable. Null reads as none.
    Column.text('ai_key_state'),
    Column.text('updated_at'),
  ]),

  // Server-only columns the `select *` sync rule ships are not declared, so
  // the client view ignores them.
  //
  // `week_starts_on` is the ISO weekday (1=Mon..7=Sun). Read-only here:
  // changing it re-homes every planned week in one server transaction
  // (`set_household_week_start`).
  Table('household', [
    Column.text('name'),
    Column.integer('week_starts_on'),
    // ISO 4217; every money figure is in it (0062). Null reads as USD.
    Column.text('currency'),
    // The household whose recipes, books and ingredients this one uses
    // (0062): itself, or the one it shares. Null reads as itself.
    Column.text('cookbook_id'),
    // JSON: this home's kitchen, for planning a feast here. Null until set.
    Column.text('kitchen'),
    ..._audit,
  ]),

  // What the household usually pays for a pack of an ingredient, in its own
  // currency (0062; once `ingredient.base_price_*`). No natural key: the
  // latest live `set_at` is the price, and clearing soft-deletes.
  Table('ingredient_price', [
    Column.text('household_id'),
    Column.text('ingredient_id'),
    Column.integer('cents'),
    Column.real('pack_basis_amount'),
    Column.real('pack_amount'),
    Column.text('pack_unit'),
    Column.text('measure_id'),
    Column.text('store'),
    Column.text('set_at'),
    ..._audit,
  ]),
]);
