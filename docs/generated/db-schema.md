<!-- GENERATED FILE — do not edit. Regenerate with `make docs` (scripts/gen_docs.sh). -->
# Database schema (generated)

Parsed from `supabase/migrations/*.sql` (75 migrations, 50 tables). Per table: columns from `create table` plus later `alter table add column`s, whether RLS is enabled, whether the table is in the `powersync` publication, and the migration that introduced it.

**Limitations (honest 90% parse):** indexes, RLS policy bodies, grants,
functions, triggers, and seed data are not listed — read the migration for
those. Column types/details are shown as written, not introspected from a
live database.

## `household`

introduced in `0001_household.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `name` | `text` | no | not null |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |
| `is_template` | `boolean` | no | not null default false *(added in `0008_onboarding_hardening.sql`)* |
| `backfilled_at` | `timestamptz` | yes | *(added in `0011_picker_uplift.sql`)* |
| `week_starts_on` | `smallint` | no | not null default 1 check (week_starts_on between 1 and 7) *(added in `0043_household_week_start.sql`)* |
| `currency` | `text` | no | not null default 'USD' constraint household_currency_code check (currency ~ '^[A-Z]{3}$') *(added in `0062_households.sql`)* |
| `cookbook_id` | `uuid` | no | references household(id) not null *(added in `0062_households.sql`)* |
| `kitchen` | `jsonb` | yes | constraint household_kitchen_is_object check (kitchen is null or jsonb_typeof(kitchen) = 'object') *(added in `0065_feasts.sql`)* |

Table constraints: `constraint household_cookbook_id_fkey foreign key (cookbook_id) references family(id)`

## `household_member`

introduced in `0001_household.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `display_name` | `text` | no | not null |
| `auth_user_id` | `uuid` | no | not null references auth.users(id) |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |
| `sort_order` | `int` | no | not null default 0 *(added in `0007_sync.sql`)* |
| `portion_factor` | `numeric` | no | not null default 1 constraint household_member_portion_factor_range check (portion_factor >= 0.25 and portion_factor <= 3) *(type since `0066_portion_factor_as_typed.sql`)* *(added in `0026_portion_factor.sql`)* |
| `owns` | `boolean` | no | not null default false *(added in `0062_households.sql`)* |
| `chosen_at` | `timestamptz` | yes | *(added in `0062_households.sql`)* |
| `here` | `boolean` | no | not null default true *(added in `0062_households.sql`)* |

Table constraints: `unique (household_id, auth_user_id)`

## `ingredient`

introduced in `0002_ingredients.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `canonical_name` | `text` | no | not null |
| `category` | `text` | yes |  |
| `default_unit` | `text` | no | not null |
| `density_g_per_ml` | `numeric` | yes |  |
| `macros` | `jsonb` | yes |  |
| `status` | `text` | no | not null default 'stub' check (status in ('complete', 'stub')) |
| `source` | `text` | yes |  |
| `match_text` | `text` | no | not null |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |
| `macros_basis` | `text` | no | not null default 'g' check (macros_basis in ('g', 'ml')) *(added in `0011_picker_uplift.sql`)* |
| `allowed_units` | `jsonb` | yes | *(added in `0012_unit_admission.sql`)* |
| `source_label` | `text` | yes | *(added in `0027_usda_source_label.sql`)* |
| `source_score` | `real` | yes | *(added in `0027_usda_source_label.sql`)* |
| `source_edited` | `boolean` | no | not null default false *(added in `0034_source_edited.sql`)* |
| `piece_basis_amount` | `numeric` | yes | *(added in `0039_piece_weight.sql`)* |
| `piece_source` | `text` | yes | *(added in `0039_piece_weight.sql`)* |
| `base_price_cents` | `int` | yes | check (base_price_cents > 0) *(added in `0051_ingredient_base_price.sql`)* |
| `base_price_pack_basis_amount` | `numeric` | yes | check (base_price_pack_basis_amount > 0) *(added in `0051_ingredient_base_price.sql`)* |
| `base_price_pack_amount` | `numeric` | yes | check (base_price_pack_amount > 0) *(added in `0051_ingredient_base_price.sql`)* |
| `base_price_pack_unit` | `text` | yes | *(added in `0051_ingredient_base_price.sql`)* |
| `base_price_measure_id` | `uuid` | yes | references ingredient_measure(id) *(added in `0051_ingredient_base_price.sql`)* |
| `base_price_set_at` | `timestamptz` | yes | *(added in `0051_ingredient_base_price.sql`)* |
| `base_price_store` | `text` | yes | *(added in `0052_ingredient_base_price_store.sql`)* |
| `density_amount` | `numeric` | yes | check (density_amount > 0) *(added in `0053_ingredient_density_as_said.sql`)* |
| `density_unit` | `text` | yes | *(added in `0053_ingredient_density_as_said.sql`)* |
| `density_weighs_amount` | `numeric` | yes | check (density_weighs_amount > 0) *(added in `0053_ingredient_density_as_said.sql`)* |
| `density_weighs_unit` | `text` | yes | *(added in `0053_ingredient_density_as_said.sql`)* |

Table constraints: `constraint ingredient_base_price_whole check ( (base_price_cents is null) = (base_price_pack_basis_amount is null) and (base_price_cents is null) = (base_price_set_at is null) )`; `constraint ingredient_base_price_unit_needs_an_amount check ( base_price_pack_unit is null or base_price_pack_amount is not null )`; `constraint ingredient_base_price_store_needs_a_price check ( base_price_store is null or base_price_cents is not null )`; `constraint ingredient_density_said_whole check ( (density_amount is null) = (density_unit is null) and (density_amount is null) = (density_weighs_amount is null) and (density_amount is null) = (density_weighs_unit is null) )`

## `ingredient_alias`

introduced in `0002_ingredients.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `ingredient_id` | `uuid` | no | not null references ingredient(id) on delete cascade |
| `alias_text` | `text` | no | not null |
| `match_text` | `text` | no | not null |
| `source` | `text` | no | not null check (source in ('seed', 'import_correction', 'manual')) |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

## `usda_food`

introduced in `0002_ingredients.sql` · RLS enabled

| Column | Type | Nullable | Details |
|---|---|---|---|
| `fdc_id` | `int` | no | primary key |
| `description` | `text` | no | not null |
| `category` | `text` | yes |  |
| `density_g_per_ml` | `numeric` | yes |  |
| `macros` | `jsonb` | yes |  |
| `match_text` | `text` | no | not null |

## `recipe`

introduced in `0003_recipes.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `title` | `text` | no | not null |
| `servings_base` | `numeric` | yes | check (servings_base > 0) *(nullable since `0073_recipe_servings_optional.sql`)* |
| `steps` | `jsonb` | no | not null default '[]'::jsonb |
| `keeps_for_days` | `int` | yes |  |
| `freezable` | `boolean` | no | not null default false |
| `freezer_days` | `int` | yes |  |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |
| `book_id` | `uuid` | yes | references book(id) *(added in `0004_books.sql`)* |
| `section_id` | `uuid` | yes | references book_section(id) *(added in `0004_books.sql`)* |
| `favorite` | `boolean` | no | not null default false *(added in `0011_picker_uplift.sql`)* |
| `cook_time_seconds` | `int` | yes | check (cook_time_seconds is null or cook_time_seconds >= 0) *(added in `0013_recipe_times.sql`)* |
| `total_time_seconds` | `int` | yes | check (total_time_seconds is null or total_time_seconds >= 0) *(added in `0013_recipe_times.sql`)* |
| `yield_qty` | `numeric` | yes | check (yield_qty is null or yield_qty > 0) *(added in `0017_nested_recipes.sql`)* |
| `yield_unit` | `text` | yes | *(added in `0017_nested_recipes.sql`)* |
| `yield_qty_2` | `numeric` | yes | check (yield_qty_2 is null or yield_qty_2 > 0) *(added in `0017_nested_recipes.sql`)* |
| `yield_unit_2` | `text` | yes | *(added in `0017_nested_recipes.sql`)* |

Table constraints: `constraint recipe_yield_pair check (num_nonnulls(yield_qty, yield_unit) <> 1)`; `constraint recipe_yield_2_pair check (num_nonnulls(yield_qty_2, yield_unit_2) <> 1)`; `constraint recipe_yield_2_needs_first check (yield_qty_2 is null or yield_qty is not null)`; `constraint recipe_yield_2_other_family check ( yield_unit_2 is null or coalesce(unit_family(yield_unit_2), 'unit:' || yield_unit_2) is distinct from coalesce(unit_family(yield_unit), 'unit:' || yield_unit) )`

## `ingredient_group`

introduced in `0003_recipes.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `recipe_id` | `uuid` | no | not null references recipe(id) on delete cascade |
| `name` | `text` | yes |  |
| `sort_order` | `int` | no | not null default 0 |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

## `recipe_line_item`

introduced in `0003_recipes.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `group_id` | `uuid` | no | not null references ingredient_group(id) on delete cascade |
| `ingredient_id` | `uuid` | yes | references ingredient(id) *(nullable since `0017_nested_recipes.sql`)* |
| `quantity` | `numeric` | yes |  |
| `unit` | `text` | yes | *(nullable since `0048_recipe_measure.sql`)* |
| `note` | `text` | yes |  |
| `sort_order` | `int` | no | not null default 0 |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |
| `measure_id` | `uuid` | yes | references ingredient_measure(id) *(added in `0009_ingredient_measures.sql`)* |
| `sub_recipe_id` | `uuid` | yes | references recipe(id) *(added in `0017_nested_recipes.sql`)* |
| `optional` | `boolean` | no | not null default false *(added in `0025_optional_line.sql`)* |
| `recipe_measure_id` | `uuid` | yes | references recipe_measure(id) *(added in `0048_recipe_measure.sql`)* |

Table constraints: `constraint line_item_identity_xor check (num_nonnulls(ingredient_id, sub_recipe_id) = 1)`; `constraint line_item_component_has_no_measure check (sub_recipe_id is null or measure_id is null)`; `constraint line_item_recipe_measure_is_a_component check (recipe_measure_id is null or sub_recipe_id is not null)`; `constraint line_item_recipe_measure_needs_amount check (recipe_measure_id is null or quantity is not null)`; `constraint line_item_unit_xor_recipe_measure check (num_nonnulls(unit, recipe_measure_id) = 1)`

## `book`

introduced in `0004_books.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `name` | `text` | no | not null |
| `sort_order` | `int` | no | not null default 0 |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

## `book_section`

introduced in `0004_books.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `book_id` | `uuid` | no | not null references book(id) on delete cascade |
| `name` | `text` | no | not null |
| `sort_order` | `int` | no | not null default 0 |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

## `week_plan`

introduced in `0005_planning.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `week_start_date` | `date` | no | not null |
| `label` | `text` | yes |  |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

Table constraints: `unique (household_id, week_start_date)`

## `plan_entry`

introduced in `0005_planning.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `week_plan_id` | `uuid` | no | not null references week_plan(id) on delete cascade |
| `day_of_week` | `int` | no | not null check (day_of_week between 0 and 6) |
| `meal_slot` | `text` | no | not null |
| `recipe_id` | `uuid` | yes | references recipe(id) *(nullable since `0033_plan_ingredient.sql`)* |
| `eaters` | `jsonb` | no | not null default '[]'::jsonb |
| `portions` | `int` | yes |  |
| `sort_order` | `int` | no | not null default 0 |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |
| `ingredient_id` | `uuid` | yes | references ingredient(id) *(added in `0033_plan_ingredient.sql`)* |
| `quantity` | `numeric` | yes | check (quantity is null or quantity > 0) *(added in `0033_plan_ingredient.sql`)* |
| `unit` | `text` | yes | *(added in `0033_plan_ingredient.sql`)* |
| `measure_id` | `uuid` | yes | references ingredient_measure(id) *(added in `0033_plan_ingredient.sql`)* |
| `label` | `text` | yes | check (label is null or length(btrim(label)) > 0) *(added in `0045_plan_entry_out.sql`)* |
| `macros` | `jsonb` | yes | *(added in `0045_plan_entry_out.sql`)* |
| `instead_of` | `uuid` | yes | references plan_entry(id) on delete cascade *(added in `0056_plan_entry_instead_of.sql`)* |
| `leftover_of` | `uuid` | yes | references plan_entry(id) on delete set null *(added in `0059_plan_entry_leftover_of.sql`)* |
| `from_leftover` | `uuid` | yes | references leftover(id) on delete set null *(added in `0060_leftover.sql`)* |
| `cooking` | `uuid` | yes | references cooking(id) on delete set null *(added in `0061_cooking.sql`)* |
| `feast_id` | `uuid` | yes | references feast(id) *(added in `0065_feasts.sql`)* |

Table constraints: `constraint plan_entry_amount_is_for_ingredients check ( ingredient_id is not null or num_nonnulls(quantity, unit, measure_id) = 0 )`; `constraint plan_entry_amount_pair check (num_nonnulls(quantity, unit) <> 1)`; `constraint plan_entry_measure_needs_amount check (measure_id is null or quantity is not null)`; `constraint plan_entry_target_xor check (num_nonnulls(recipe_id, ingredient_id, label) = 1)`; `constraint plan_entry_macros_is_for_label check (label is not null or macros is null)`; `constraint plan_entry_instead_of_not_self check (instead_of is null or instead_of <> id)`; `constraint plan_entry_leftover_of_not_self check (leftover_of is null or leftover_of <> id)`; `constraint plan_entry_leftover_of_is_a_recipe check (leftover_of is null or recipe_id is not null)`; `constraint plan_entry_from_leftover_is_a_recipe check (from_leftover is null or recipe_id is not null)`; `constraint plan_entry_one_leftover check (num_nonnulls(leftover_of, from_leftover) <= 1)`; `constraint plan_entry_cooking_is_a_recipe check (cooking is null or recipe_id is not null)`

## `shopping_list_entry`

introduced in `0006_shopping.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `ingredient_id` | `uuid` | yes | references ingredient(id) |
| `free_text` | `text` | yes |  |
| `category` | `text` | yes |  |
| `checked` | `boolean` | no | not null default false |
| `unit` | `text` | yes |  |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |
| `week_start_date` | `date` | yes | *(added in `0019_shopping_week.sql`)* |
| `at_home_quantity` | `numeric` | yes | *(added in `0058_shopping_at_home.sql`)* |
| `at_home_unit` | `text` | yes | *(added in `0058_shopping_at_home.sql`)* |
| `at_home_measure_id` | `uuid` | yes | references ingredient_measure(id) *(added in `0058_shopping_at_home.sql`)* |

Table constraints: `check ((ingredient_id is not null) <> (free_text is not null))`; `constraint shopping_list_entry_at_home_amount check ( at_home_quantity is null or (at_home_quantity > 0 and at_home_unit is not null and ingredient_id is not null) )`; `constraint shopping_list_entry_at_home_measure check (at_home_measure_id is null or at_home_quantity is not null)`

## `shopping_list_contribution`

introduced in `0006_shopping.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `entry_id` | `uuid` | no | not null references shopping_list_entry(id) on delete cascade |
| `source_type` | `text` | no | not null default 'manual' check (source_type in ('cook_session', 'manual')) |
| `source_cook_session_id` | `text` | yes |  |
| `quantity` | `numeric` | yes |  |
| `unit` | `text` | yes |  |
| `note` | `text` | yes |  |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |
| `measure_id` | `uuid` | yes | references ingredient_measure(id) *(added in `0009_ingredient_measures.sql`)* |

## `ingredient_measure`

introduced in `0009_ingredient_measures.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `ingredient_id` | `uuid` | no | not null references ingredient(id) on delete cascade |
| `label` | `text` | no | not null |
| `sort_order` | `int` | no | not null default 0 |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |
| `source` | `text` | yes | *(added in `0010_measure_provenance.sql`)* |
| `basis_amount` | `numeric` | no | not null *(added in `0012_unit_admission.sql`)* |

Table constraints: `constraint measure_basis_amount_positive check (basis_amount > 0)`

## `usda_search_token`

introduced in `0029_usda_search_ranking.sql` · RLS enabled

| Column | Type | Nullable | Details |
|---|---|---|---|
| `fdc_id` | `int` | no | not null references usda_food(fdc_id) on delete cascade |
| `tok` | `text` | no | not null |
| `pos` | `int` | no | not null |

Table constraints: `primary key (fdc_id, tok)`

## `usda_search_term`

introduced in `0029_usda_search_ranking.sql` · RLS enabled

| Column | Type | Nullable | Details |
|---|---|---|---|
| `tok` | `text` | no | primary key |
| `df` | `int` | no | not null |
| `idf` | `real` | no | not null |

## `usda_search_doc`

introduced in `0029_usda_search_ranking.sql` · RLS enabled

| Column | Type | Nullable | Details |
|---|---|---|---|
| `fdc_id` | `int` | no | primary key references usda_food(fdc_id) on delete cascade |
| `dl` | `int` | no | not null |

## `usda_search_stats`

introduced in `0029_usda_search_ranking.sql` · RLS enabled

| Column | Type | Nullable | Details |
|---|---|---|---|
| `only_row` | `bool` | no | primary key default true check (only_row) |
| `n_docs` | `int` | no | not null |
| `avg_doc_len` | `real` | no | not null |

## `week_recipe_line_override`

introduced in `0040_week_recipe_line_override.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) on delete cascade |
| `week_plan_id` | `uuid` | no | not null references week_plan(id) on delete cascade |
| `recipe_id` | `uuid` | no | not null references recipe(id) on delete cascade |
| `recipe_line_item_id` | `uuid` | yes | references recipe_line_item(id) on delete cascade |
| `action` | `text` | no | not null check (action in ('include', 'exclude', 'replace', 'add')) |
| `ingredient_id` | `uuid` | yes | references ingredient(id) |
| `sub_recipe_id` | `uuid` | yes | references recipe(id) |
| `quantity` | `numeric` | yes | check (quantity is null or quantity > 0) |
| `unit` | `text` | yes |  |
| `measure_id` | `uuid` | yes | references ingredient_measure(id) |
| `note` | `text` | yes |  |
| `sort_order` | `integer` | yes |  |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |
| `recipe_measure_id` | `uuid` | yes | references recipe_measure(id) *(added in `0048_recipe_measure.sql`)* |

Table constraints: `constraint week_recipe_line_override_one_per_line unique (week_plan_id, recipe_id, recipe_line_item_id)`; `constraint week_recipe_line_override_action_shape check ( case action when 'include' then recipe_line_item_id is not null and num_nonnulls(ingredient_id, sub_recipe_id, quantity, unit, measure_id, note) = 0 when 'exclude' then recipe_line_item_id is not null and num_nonnulls(ingredient_id, sub_recipe_id, quantity, unit, measure_id, note) = 0 when 'replace' then recipe_line_item_id is not null and num_nonnulls(ingredient_id, sub_recipe_id) = 1 when 'add' then recipe_line_item_id is null and num_nonnulls(ingredient_id, sub_recipe_id) = 1 end )`; `constraint week_recipe_line_override_component_has_no_measure check (sub_recipe_id is null or measure_id is null)`; `constraint week_recipe_line_override_measure_needs_amount check (measure_id is null or quantity is not null)`; `constraint week_recipe_line_override_recipe_measure_is_a_component check (recipe_measure_id is null or sub_recipe_id is not null)`; `constraint week_recipe_line_override_recipe_measure_needs_amount check (recipe_measure_id is null or quantity is not null)`; `constraint week_recipe_line_override_amount_pair check ( case when recipe_measure_id is not null then unit is null else num_nonnulls(quantity, unit) <> 1 end )`

## `receipt`

introduced in `0044_receipts.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `store` | `text` | no | not null |
| `purchased_at` | `timestamptz` | no | not null |
| `subtotal_cents` | `int` | yes |  |
| `tax_cents` | `int` | yes |  |
| `total_cents` | `int` | yes |  |
| `source` | `text` | no | not null check (source in ('manual', 'photo')) |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

## `receipt_line`

introduced in `0044_receipts.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `receipt_id` | `uuid` | no | not null references receipt(id) |
| `ingredient_id` | `uuid` | yes | references ingredient(id) |
| `printed_text` | `text` | yes |  |
| `cents` | `int` | no | not null |
| `discount_cents` | `int` | no | not null default 0 check (discount_cents >= 0) |
| `kind` | `text` | no | not null check (kind in ('item', 'not_food', 'tax', 'fee')) |
| `pack_basis_amount` | `numeric` | yes | check (pack_basis_amount > 0) |
| `measure_id` | `uuid` | yes | references ingredient_measure(id) |
| `sort_order` | `int` | no | not null default 0 |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |
| `pack_amount` | `numeric` | yes | check (pack_amount > 0) *(added in `0046_receipt_line_pack_as_entered.sql`)* |
| `pack_unit` | `text` | yes | *(added in `0046_receipt_line_pack_as_entered.sql`)* |
| `name_printed` | `text` | yes | *(added in `0047_receipt_line_name_printed.sql`)* |
| `count` | `integer` | no | not null default 1 check (count >= 1) *(added in `0050_receipt_line_count.sql`)* |

Table constraints: `constraint receipt_line_only_items_are_priced check ( kind = 'item' or (ingredient_id is null and pack_basis_amount is null and measure_id is null) )`; `constraint receipt_line_only_items_state_a_pack check ( kind = 'item' or (pack_amount is null and pack_unit is null) )`; `constraint receipt_line_a_pack_unit_needs_an_amount check ( pack_unit is null or pack_amount is not null )`; `constraint receipt_line_only_items_are_counted check ( kind = 'item' or count = 1 )`

## `recipe_measure`

introduced in `0048_recipe_measure.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `recipe_id` | `uuid` | no | not null references recipe(id) on delete cascade |
| `label` | `text` | no | not null constraint recipe_measure_label_not_blank check (btrim(label) <> '') |
| `amount` | `numeric` | no | not null constraint recipe_measure_amount_positive check (amount > 0) |
| `unit` | `text` | no | not null |
| `sort_order` | `int` | no | not null default 0 |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

Table constraints: `constraint recipe_measure_unit_can_measure check ( coalesce(unit_family(unit) in ('mass', 'volume', 'count'), false) )`

## `recipe_share`

introduced in `0054_recipe_share.sql` · RLS enabled

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `recipe_id` | `uuid` | no | not null references recipe(id) on delete cascade |
| `token` | `text` | no | not null unique constraint recipe_share_token_shape check (token ~ '^[A-Za-z0-9_-]{22}$') |
| `created_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

## `meal_eaten`

introduced in `0055_meal_eaten.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `plan_entry_id` | `uuid` | no | not null references plan_entry(id) on delete cascade |
| `member_id` | `uuid` | no | not null references household_member(id) |
| `eaten_at` | `timestamptz` | no | not null |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

## `batch_leftover`

introduced in `0057_batch_leftover.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `plan_entry_id` | `uuid` | no | not null references plan_entry(id) on delete cascade |
| `kept` | `numeric` | no | not null default 0 constraint batch_leftover_kept_nonneg check (kept >= 0) |
| `binned` | `numeric` | no | not null default 0 constraint batch_leftover_binned_nonneg check (binned >= 0) |
| `eaten` | `numeric` | no | not null default 0 constraint batch_leftover_eaten_nonneg check (eaten >= 0) |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

## `leftover`

introduced in `0060_leftover.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `place` | `text` | no | not null constraint leftover_place check (place in ('fridge', 'freezer')) |
| `recipe_id` | `uuid` | yes | references recipe(id) |
| `label` | `text` | yes | constraint leftover_label_nonblank check (label is null or btrim(label) <> '') |
| `portions` | `numeric` | no | not null constraint leftover_portions_nonneg check (portions >= 0) |
| `since` | `date` | no | not null |
| `batch` | `uuid` | yes | references plan_entry(id) on delete set null |
| `gone_at` | `timestamptz` | yes |  |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

Table constraints: `constraint leftover_recipe_xor_label check (num_nonnulls(recipe_id, label) = 1)`

## `cooking`

introduced in `0061_cooking.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `recipe_id` | `uuid` | yes | references recipe(id) |
| `label` | `text` | yes | constraint cooking_label_nonblank check (label is null or btrim(label) <> '') |
| `made` | `numeric` | yes | constraint cooking_made_nonneg check (made is null or made >= 0) |
| `place` | `text` | yes | constraint cooking_place check (place is null or place in ('fridge', 'freezer')) |
| `since` | `date` | yes |  |
| `gone_at` | `timestamptz` | yes |  |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

Table constraints: `constraint cooking_recipe_xor_label check (num_nonnulls(recipe_id, label) = 1)`; `constraint cooking_place_with_since check ((place is null) = (since is null))`; `constraint cooking_label_said check (label is null or since is not null)`

## `cooking_change`

introduced in `0061_cooking.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `cooking_id` | `uuid` | no | not null references cooking(id) on delete cascade |
| `fridge` | `numeric` | no | not null default 0 |
| `freezer` | `numeric` | no | not null default 0 |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

## `household_session`

introduced in `0062_households.sql` · RLS enabled

| Column | Type | Nullable | Details |
|---|---|---|---|
| `session_id` | `uuid` | no | primary key |
| `auth_user_id` | `uuid` | no | not null references auth.users(id) on delete cascade |
| `household_id` | `uuid` | no | not null references household(id) |
| `chosen_at` | `timestamptz` | no | not null default clock_timestamp() |

## `household_invite`

introduced in `0062_households.sql` · RLS enabled

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `code` | `text` | no | not null unique constraint household_invite_code_shape check (code ~ '^[A-Z2-9]{8}$') |
| `created_by` | `uuid` | no | not null references auth.users(id) |
| `created_at` | `timestamptz` | no | not null default now() |
| `expires_at` | `timestamptz` | no | not null |
| `used_at` | `timestamptz` | yes |  |
| `used_by` | `uuid` | yes | references auth.users(id) |

## `household_invite_miss`

introduced in `0062_households.sql` · RLS enabled

| Column | Type | Nullable | Details |
|---|---|---|---|
| `auth_user_id` | `uuid` | no | not null references auth.users(id) |
| `at` | `timestamptz` | no | not null default now() |

## `ingredient_price`

introduced in `0062_households.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `ingredient_id` | `uuid` | no | not null references ingredient(id) |
| `cents` | `int` | no | not null check (cents > 0) |
| `pack_basis_amount` | `numeric` | no | not null check (pack_basis_amount > 0) |
| `pack_amount` | `numeric` | yes | check (pack_amount > 0) |
| `pack_unit` | `text` | yes |  |
| `measure_id` | `uuid` | yes | references ingredient_measure(id) |
| `store` | `text` | yes |  |
| `set_at` | `timestamptz` | no | not null |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

Table constraints: `constraint ingredient_price_unit_needs_an_amount check (pack_unit is null or pack_amount is not null)`

## `family`

introduced in `0063_households_and_homes.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `ai_key_secret_id` | `uuid` | yes |  |
| `ai_key_kek_id` | `text` | yes |  |
| `ai_key_last4` | `text` | yes | constraint family_ai_key_last4_shape check (ai_key_last4 is null or char_length(ai_key_last4) = 4) |
| `ai_key_state` | `text` | no | not null default 'none' constraint family_ai_key_state_known check (ai_key_state in ('none', 'set', 'refused', 'no_credit', 'unreadable')) |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

Table constraints: `constraint family_ai_key_whole check ( (ai_key_secret_id is null) = (ai_key_kek_id is null) and (ai_key_secret_id is null) = (ai_key_last4 is null) and (ai_key_state <> 'none' or ai_key_secret_id is null) and (ai_key_state not in ('set', 'refused', 'no_credit') or ai_key_secret_id is not null))`

## `feast_breakdown`

introduced in `0064_feast_breakdowns.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references family(id) |
| `key` | `text` | no | not null constraint feast_breakdown_key_shape check (key ~ '^[0-9a-f]{64}$') |
| `recipe_id` | `uuid` | yes | references recipe(id) on delete set null |
| `servings` | `numeric` | no | not null constraint feast_breakdown_servings_positive check (servings > 0) |
| `schema_version` | `integer` | no | not null constraint feast_breakdown_schema_version_positive check (schema_version > 0) |
| `model` | `text` | no | not null constraint feast_breakdown_model_nonblank check (btrim(model) <> '') |
| `breakdown` | `jsonb` | no | not null constraint feast_breakdown_is_object check (jsonb_typeof(breakdown) = 'object') |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

## `feast`

introduced in `0065_feasts.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `week_plan_id` | `uuid` | no | not null references week_plan(id) |
| `day_of_week` | `smallint` | no | not null constraint feast_day_of_week_range check (day_of_week between 0 and 6) |
| `meal_slot` | `text` | no | not null constraint feast_meal_slot_nonblank check (btrim(meal_slot) <> '') |
| `name` | `text` | no | not null constraint feast_name_nonblank check (btrim(name) <> '') |
| `eat_at` | `text` | no | not null constraint feast_eat_at_clock check (eat_at ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$') |
| `eaters` | `jsonb` | no | not null default '[]' constraint feast_eaters_is_array check (jsonb_typeof(eaters) = 'array') |
| `guests` | `smallint` | no | not null default 0 constraint feast_guests_range check (guests between 0 and 99) |
| `cooks` | `smallint` | no | not null default 1 *(type since `0067_feast_cook_count.sql`)* |
| `scale_to_recipe_id` | `uuid` | yes | references recipe(id) on delete set null |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

Table constraints: `constraint feast_cooks_range check (cooks between 1 and 4)`

## `feast_plan`

introduced in `0065_feasts.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `feast_id` | `uuid` | no | not null references feast(id) |
| `plan` | `jsonb` | yes | constraint feast_plan_plan_is_object check (plan is null or jsonb_typeof(plan) = 'object') |
| `setup` | `jsonb` | yes | constraint feast_plan_setup_is_object check (setup is null or jsonb_typeof(setup) = 'object') |
| `fingerprint` | `text` | yes | constraint feast_plan_fingerprint_shape check (fingerprint is null or fingerprint ~ '^[0-9a-f]{64}$') |
| `clashes` | `jsonb` | yes | constraint feast_plan_clashes_is_array check (clashes is null or jsonb_typeof(clashes) = 'array') |
| `spent_usd` | `numeric` | yes | constraint feast_plan_spent_usd_nonnegative check (spent_usd is null or spent_usd >= 0) |
| `planned_at` | `timestamptz` | yes |  |
| `planned_by` | `uuid` | yes | references household_member(id) |
| `planning_member_id` | `uuid` | yes | references household_member(id) |
| `planning_device` | `text` | yes |  |
| `planning_started_at` | `timestamptz` | yes |  |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

Table constraints: `constraint feast_plan_whole check ( (plan is null) = (setup is null) and (plan is null) = (fingerprint is null))`; `constraint feast_plan_under_way_whole check ( (planning_member_id is null) = (planning_started_at is null))`

## `feast_tick`

introduced in `0068_feast_ticks_and_nudges.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `feast_id` | `uuid` | no | not null references feast(id) |
| `task_id` | `text` | no | not null constraint feast_tick_task_nonblank check (btrim(task_id) <> '') |
| `plan_planned_at` | `timestamptz` | no | not null |
| `ticked_at` | `timestamptz` | no | not null |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

## `feast_nudge`

introduced in `0068_feast_ticks_and_nudges.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `feast_id` | `uuid` | no | not null references feast(id) |
| `plan_planned_at` | `timestamptz` | no | not null |
| `minutes` | `smallint` | no | not null constraint feast_nudge_minutes_range check (minutes <> 0 and minutes between -240 and 240) |
| `kept` | `jsonb` | no | not null default '[]' constraint feast_nudge_kept_is_array check (jsonb_typeof(kept) = 'array') |
| `nudged_at` | `timestamptz` | no | not null |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

## `feast_run`

introduced in `0069_feast_runs.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `feast_id` | `uuid` | no | not null references feast(id) |
| `fingerprint` | `text` | no | not null constraint feast_run_fingerprint_shape check (fingerprint ~ '^[0-9a-f]{64}$') |
| `inputs` | `jsonb` | no | not null constraint feast_run_inputs_is_object check (jsonb_typeof(inputs) = 'object') constraint feast_run_inputs_size check (pg_column_size(inputs) <= 65536) |
| `requested_by` | `uuid` | yes | references household_member(id) |
| `requested_device` | `text` | yes | constraint feast_run_requested_device_size check (length(requested_device) <= 200) |
| `status` | `text` | no | not null default 'queued' constraint feast_run_status_known check (status in ( 'queued', 'recipes', 'planning', 'asking', 'ready', 'not_quite', 'kept', 'capped', 'stopped', 'replaced')) |
| `round` | `smallint` | no | not null default 1 |
| `turns` | `smallint` | no | not null default 0 |
| `spent_usd` | `numeric` | no | not null default 0 |
| `carried_usd` | `numeric` | no | not null default 0 |
| `cap_usd` | `numeric` | no | not null default 5.00 |
| `setup` | `jsonb` | yes |  |
| `question` | `jsonb` | yes |  |
| `answers` | `jsonb` | no | not null default '[]' constraint feast_run_answers_is_array check (jsonb_typeof(answers) = 'array') |
| `best_plan` | `jsonb` | yes |  |
| `best_violations` | `jsonb` | yes |  |
| `error` | `jsonb` | yes |  |
| `started_at` | `timestamptz` | yes |  |
| `planning_started_at` | `timestamptz` | yes |  |
| `finished_at` | `timestamptz` | yes |  |
| `asked_at` | `timestamptz` | yes |  |
| `reminded_at` | `timestamptz` | yes |  |
| `step` | `integer` | no | not null default 0 |
| `kicked_at` | `timestamptz` | yes |  |
| `lease_until` | `timestamptz` | yes |  |
| `lease_id` | `uuid` | yes |  |
| `attempts` | `smallint` | no | not null default 0 |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

## `feast_run_dish`

introduced in `0069_feast_runs.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `run_id` | `uuid` | no | not null references feast_run(id) |
| `idx` | `smallint` | no | not null constraint feast_run_dish_idx_range check (idx between 0 and 39) |
| `dish` | `text` | no | not null constraint feast_run_dish_dish_nonblank check (btrim(dish) <> '') |
| `title` | `text` | no | not null |
| `recipe_id` | `uuid` | yes | references recipe(id) on delete set null |
| `payload` | `jsonb` | no | not null constraint feast_run_dish_payload_is_object check (jsonb_typeof(payload) = 'object') constraint feast_run_dish_payload_size check (pg_column_size(payload) <= 262144) |
| `breakdown_key` | `text` | yes | constraint feast_run_dish_key_shape check (breakdown_key is null or breakdown_key ~ '^[0-9a-f]{64}$') |
| `status` | `text` | no | not null default 'waiting' constraint feast_run_dish_status_known check (status in ( 'waiting', 'going', 'done', 'done_before', 'failed')) |
| `took_ms` | `integer` | yes |  |
| `spent_usd` | `numeric` | no | not null default 0 |
| `error` | `jsonb` | yes |  |
| `lease_until` | `timestamptz` | yes |  |
| `lease_id` | `uuid` | yes |  |
| `attempts` | `smallint` | no | not null default 0 |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

## `feast_run_message`

introduced in `0069_feast_runs.sql` · RLS enabled

| Column | Type | Nullable | Details |
|---|---|---|---|
| `run_id` | `uuid` | no | not null references feast_run(id) |
| `seq` | `integer` | no | not null constraint feast_run_message_seq_nonnegative check (seq >= 0) |
| `role` | `text` | no | not null constraint feast_run_message_role_known check (role in ('user', 'assistant')) |
| `content` | `jsonb` | no | not null |
| `usage` | `jsonb` | yes |  |
| `created_at` | `timestamptz` | no | not null default now() |

Table constraints: `primary key (run_id, seq)`

## `feast_run_reply`

introduced in `0069_feast_runs.sql` · RLS enabled

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `run_id` | `uuid` | no | not null references feast_run(id) |
| `kind` | `text` | no | not null constraint feast_run_reply_kind_known check (kind in ( 'answer', 'keep_planning', 'use_as_is', 'stop', 'allow_more', 'try_again')) |
| `tool_use_id` | `text` | yes |  |
| `round` | `smallint` | yes |  |
| `answer` | `text` | yes | constraint feast_run_reply_answer_size check (length(answer) <= 2000) |
| `member_id` | `uuid` | yes | references household_member(id) |
| `device` | `text` | yes | constraint feast_run_reply_device_size check (length(device) <= 200) |
| `applied_at` | `timestamptz` | yes |  |
| `created_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

Table constraints: `constraint feast_run_reply_answer_whole check ( (kind = 'answer') = (tool_use_id is not null and answer is not null))`

## `push_device`

introduced in `0070_push_devices.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key |
| `household_id` | `uuid` | no | not null references household(id) |
| `member_id` | `uuid` | no | not null references household_member(id) |
| `auth_user_id` | `uuid` | no | not null references auth.users(id) on delete cascade |
| `platform` | `text` | no | not null constraint push_device_platform check (platform in ('android', 'web')) |
| `form` | `text` | no | not null constraint push_device_form check (form in ('phone', 'tablet', 'computer')) |
| `token` | `text` | no | not null constraint push_device_token_nonblank check (btrim(token) <> '') |
| `keys` | `jsonb` | yes | constraint push_device_keys_is_object check (keys is null or jsonb_typeof(keys) = 'object') |
| `time_zone` | `text` | yes |  |
| `rings` | `boolean` | no | not null default true |
| `seen_at` | `timestamptz` | no | not null default now() |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

Table constraints: `constraint push_device_web_keys check ( (platform = 'web') = (keys is not null))`

## `feast_extension`

introduced in `0070_push_devices.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `feast_id` | `uuid` | no | not null references feast(id) |
| `task_id` | `text` | no | not null constraint feast_extension_task_nonblank check (btrim(task_id) <> '') |
| `plan_planned_at` | `timestamptz` | no | not null |
| `minutes` | `smallint` | no | not null constraint feast_extension_minutes_range check (minutes <> 0 and minutes between -240 and 240) |
| `extended_at` | `timestamptz` | no | not null |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

## `feast_ring`

introduced in `0070_push_devices.sql` · RLS enabled

| Column | Type | Nullable | Details |
|---|---|---|---|
| `feast_id` | `uuid` | no | not null references feast(id) |
| `task_id` | `text` | no | not null |
| `plan_planned_at` | `timestamptz` | no | not null |
| `ends_at` | `timestamptz` | no | not null |
| `household_id` | `uuid` | no | not null references household(id) |
| `claimed_at` | `timestamptz` | no | not null default now() |
| `sent_at` | `timestamptz` | yes |  |

Table constraints: `primary key (feast_id, task_id, plan_planned_at, ends_at)`

## `feast_start`

introduced in `0072_feast_starts_and_edits.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `feast_id` | `uuid` | no | not null references feast(id) |
| `task_id` | `text` | no | not null constraint feast_start_task_nonblank check (btrim(task_id) <> '') |
| `plan_planned_at` | `timestamptz` | no | not null |
| `started_at` | `timestamptz` | no | not null |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

## `feast_edit`

introduced in `0072_feast_starts_and_edits.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `feast_id` | `uuid` | no | not null references feast(id) |
| `plan_planned_at` | `timestamptz` | no | not null |
| `changes` | `jsonb` | no | not null default '[]' constraint feast_edit_changes_is_array check (jsonb_typeof(changes) = 'array') |
| `serve_at` | `smallint` | yes | constraint feast_edit_serve_at_range check (serve_at between 0 and 2879) |
| `edited_at` | `timestamptz` | no | not null |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

## `made_batch`

introduced in `0074_made_batch.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `recipe_id` | `uuid` | no | not null references recipe(id) |
| `batches` | `numeric` | no | not null constraint made_batch_batches_positive check (batches > 0) |
| `made_on` | `date` | no | not null |
| `gone_at` | `timestamptz` | yes |  |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |

## `made_batch_change`

introduced in `0074_made_batch.sql` · RLS enabled · in the `powersync` publication

| Column | Type | Nullable | Details |
|---|---|---|---|
| `id` | `uuid` | no | primary key default gen_random_uuid() |
| `household_id` | `uuid` | no | not null references household(id) |
| `made_batch_id` | `uuid` | no | not null references made_batch(id) on delete cascade |
| `batches` | `numeric` | no | not null |
| `created_at` | `timestamptz` | no | not null default now() |
| `updated_at` | `timestamptz` | no | not null default now() |
| `deleted_at` | `timestamptz` | yes |  |
