-- 0065_feasts.sql — a feast, its saved plan, and the home's kitchen (exec plan
-- 0070).
--
-- A feast is made on the Week: a name, a day and slot, a time to eat, who's
-- eating and how many guests, who's cooking (always named), and what the dishes
-- are scaled to. Each dish is an ordinary meal (`plan_entry`) pointing at it, so
-- shopping and Cook read it as any meal. A feast has one current plan, in
-- `feast_plan`, whose id the app derives from the feast, so two phones planning
-- at once write one row. The kitchen is the home's: a column on `household`.
--
-- The per-home tables' RLS (`my_home_ids()`). No unique index beyond the id
-- (0011's doctrine). **The previous release** reads `plan_entry` with `select *`
-- and ignores `feast_id`: a feast's dishes show there as plain meals. It never
-- reads `feast`, `feast_plan` or `household.kitchen`.

create table feast (
  id                 uuid primary key default gen_random_uuid(),
  household_id       uuid not null references household(id),
  week_plan_id       uuid not null references week_plan(id),
  day_of_week        smallint not null
                     constraint feast_day_of_week_range check (day_of_week between 0 and 6),
  meal_slot          text not null
                     constraint feast_meal_slot_nonblank check (btrim(meal_slot) <> ''),
  name               text not null
                     constraint feast_name_nonblank check (btrim(name) <> ''),
  eat_at             text not null
                     constraint feast_eat_at_clock check (eat_at ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'),
  eaters             jsonb not null default '[]'
                     constraint feast_eaters_is_array check (jsonb_typeof(eaters) = 'array'),
  guests             smallint not null default 0
                     constraint feast_guests_range check (guests between 0 and 99),
  cooks              jsonb not null default '[]'
                     constraint feast_cooks_is_array check (jsonb_typeof(cooks) = 'array'),
  scale_to_recipe_id uuid references recipe(id) on delete set null,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  deleted_at         timestamptz
);

comment on table feast is
  'Several dishes cooked as one meal from one plan (exec plan 0070). Its dishes '
  'are plan_entry rows whose feast_id is this id; they keep the feast''s day, '
  'slot, eaters and portions. Soft-deleted with them.';
comment on column feast.eat_at is
  'When everything is on the table, 24-hour "HH:MM" on the feast''s day.';
comment on column feast.eaters is
  'household_member ids of who is eating, as plan_entry.eaters.';
comment on column feast.guests is
  'People eating who are not household members.';
comment on column feast.cooks is
  'Who is cooking, in order, every one named: [{"member_id": uuid}] for a '
  'household member, [{"name": text}] for anyone else (a guest).';
comment on column feast.scale_to_recipe_id is
  'Null: every dish is made for everyone eating. Else every dish is made for '
  'this dish''s recipe servings, so the leftovers come in whole portions.';

create index feast_week_idx on feast (week_plan_id);

alter table plan_entry add column feast_id uuid references feast(id);

comment on column plan_entry.feast_id is
  'The feast this meal is a dish of, or null for an ordinary meal (0065).';

create index plan_entry_feast_idx on plan_entry (feast_id) where feast_id is not null;

create table feast_plan (
  id                   uuid primary key default gen_random_uuid(),
  household_id         uuid not null references household(id),
  feast_id             uuid not null references feast(id),
  plan                 jsonb
                       constraint feast_plan_plan_is_object check (plan is null or jsonb_typeof(plan) = 'object'),
  setup                jsonb
                       constraint feast_plan_setup_is_object check (setup is null or jsonb_typeof(setup) = 'object'),
  fingerprint          text
                       constraint feast_plan_fingerprint_shape check (fingerprint is null or fingerprint ~ '^[0-9a-f]{64}$'),
  clashes              jsonb
                       constraint feast_plan_clashes_is_array check (clashes is null or jsonb_typeof(clashes) = 'array'),
  spent_usd            numeric
                       constraint feast_plan_spent_usd_nonnegative check (spent_usd is null or spent_usd >= 0),
  planned_at           timestamptz,
  planned_by           uuid references household_member(id),
  planning_member_id   uuid references household_member(id),
  planning_device      text,
  planning_started_at  timestamptz,
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now(),
  deleted_at           timestamptz,
  constraint feast_plan_whole check (
    (plan is null) = (setup is null) and (plan is null) = (fingerprint is null)),
  constraint feast_plan_under_way_whole check (
    (planning_member_id is null) = (planning_started_at is null))
);

comment on table feast_plan is
  'A feast''s current plan (exec plan 0070): one row per feast, whose id the '
  'app derives from the feast, replaced when the cook plans again. Also says '
  'when planning is under way, and on which phone.';
comment on column feast_plan.plan is
  '{tasks: [...]}, as FeastPlan.fromJson reads it. Null before the first plan.';
comment on column feast_plan.setup is
  'The setup the plan was made and checked against: kitchen, cooks, serving '
  'time, dishes, and the work the recipes ask for.';
comment on column feast_plan.fingerprint is
  'sha-256 (hex) of what the plan depends on: each dish''s breakdown key '
  '(the recipe as the week cooks it, at its servings), the serving time, the '
  'cooks and the kitchen. A different one now means the plan is out of date.';
comment on column feast_plan.clashes is
  'The checker''s violations the cook chose to keep ("use it as it is"), or '
  'null for a plan that passed.';
comment on column feast_plan.spent_usd is
  'What the planning cost on the household''s Claude key, priced from usage.';
comment on column feast_plan.planning_device is
  'The phone planning is under way on (its PowerSync client id), or null.';

create index feast_plan_feast_idx on feast_plan (feast_id);

alter table household add column kitchen jsonb
  constraint household_kitchen_is_object check (kitchen is null or jsonb_typeof(kitchen) = 'object');

comment on column household.kitchen is
  'What this home''s kitchen has, for planning a feast here: {"ovens": '
  '[{"shelves": n, "sheets": n}], "rings": {"small": n, "medium": n, '
  '"large": n}}. Null until it is set.';

grant update (kitchen) on household to authenticated;

alter table feast enable row level security;
alter table feast_plan enable row level security;

create policy feast_read on feast
  for select using (household_id in (select my_home_ids()));
create policy feast_write on feast
  for insert with check (household_id in (select my_home_ids()));
create policy feast_update on feast
  for update using (household_id in (select my_home_ids()))
  with check (household_id in (select my_home_ids()));

create policy feast_plan_read on feast_plan
  for select using (household_id in (select my_home_ids()));
create policy feast_plan_write on feast_plan
  for insert with check (household_id in (select my_home_ids()));
create policy feast_plan_update on feast_plan
  for update using (household_id in (select my_home_ids()))
  with check (household_id in (select my_home_ids()));

grant select, insert, update on feast, feast_plan to authenticated;
grant all on feast, feast_plan to service_role;

alter publication powersync add table feast, feast_plan;
