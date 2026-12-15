-- 0064_feast_breakdowns.sql — each recipe's feast breakdown, cached for the
-- household (exec plan 0070).
--
-- The feast planner's first pass reads one recipe, scaled to the servings it is
-- cooked at, and returns its tasks: one paid model call. The app keeps the
-- answer here, keyed on what it was read from: `key` hashes the recipe as the
-- app sent it, the breakdown's schema version and the model pin. An edited
-- recipe, other servings, a new schema or a new pin is a new key, so it misses.
--
-- The household's (`family`), like the recipes it is read from: every home and
-- member shares one cache, synced. The app derives a row's id from (household,
-- key), so two phones breaking down one recipe at once write one row, and the
-- connector uploads it as an insert that leaves a row already there alone. No
-- unique index beyond the id (0011's doctrine). **The previous release** never
-- reads it.

create table feast_breakdown (
  id              uuid primary key default gen_random_uuid(),
  household_id    uuid not null references family(id),
  -- sha-256, lower-case hex.
  key             text not null
                  constraint feast_breakdown_key_shape check (key ~ '^[0-9a-f]{64}$'),
  -- For a reader only: an edit changes the key, not this.
  recipe_id       uuid references recipe(id) on delete set null,
  servings        numeric not null
                  constraint feast_breakdown_servings_positive check (servings > 0),
  schema_version  integer not null
                  constraint feast_breakdown_schema_version_positive check (schema_version > 0),
  model           text not null
                  constraint feast_breakdown_model_nonblank check (btrim(model) <> ''),
  breakdown       jsonb not null
                  constraint feast_breakdown_is_object check (jsonb_typeof(breakdown) = 'object'),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  deleted_at      timestamptz
);

comment on table feast_breakdown is
  'One recipe broken into the tasks a cook does on the day (exec plan 0070): '
  'the feast planner''s first pass, cached because it is a paid model call. '
  'Looked up by key; written by the app once the breakdown has passed its '
  'checks, and never changed after. Two phones derive one id for one key.';
comment on column feast_breakdown.key is
  'sha-256 (hex) of the canonical JSON of {recipe, schema_version, model}: '
  'the recipe exactly as the app sent it to the feast function, scaled, with '
  'the work its tasks must cover. Anything that changes the answer changes it.';
comment on column feast_breakdown.recipe_id is
  'The recipe it was read from, for a reader. Not the lookup: an edited recipe '
  'keeps its id and gets a new key.';
comment on column feast_breakdown.servings is
  'The servings the recipe was scaled to before it was broken down.';
comment on column feast_breakdown.schema_version is
  'FEAST_BREAKDOWN_SCHEMA_VERSION (supabase/functions/_shared/prompts/feast.ts) '
  'when it was written: the breakdown prompt and schema it answers.';
comment on column feast_breakdown.model is
  'CLAUDE_FEAST_MODEL when it was written: the model the app asked for.';
comment on column feast_breakdown.breakdown is
  '{dish, tasks: [...]} in FEAST_BREAKDOWN_SCHEMA''s shape, as the model '
  'answered it.';

create index feast_breakdown_household_key_idx on feast_breakdown (household_id, key);

alter table feast_breakdown enable row level security;

create policy feast_breakdown_read on feast_breakdown
  for select using (household_id in (select my_family_ids()));
create policy feast_breakdown_write on feast_breakdown
  for insert with check (household_id in (select my_family_ids()));
create policy feast_breakdown_update on feast_breakdown
  for update using (household_id in (select my_family_ids()))
  with check (household_id in (select my_family_ids()));

grant select, insert, update on feast_breakdown to authenticated;
grant all on feast_breakdown to service_role;

alter publication powersync add table feast_breakdown;
