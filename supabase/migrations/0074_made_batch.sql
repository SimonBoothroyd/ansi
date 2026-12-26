-- 0074_made_batch.sql — a recipe made ahead on a day, with nobody eating it
-- (exec plan 0075).
--
-- A `made_batch` is a jar: so many batches of a recipe made on a date. That
-- date's week cooks it and buys its ingredients; from then on another recipe's
-- line for the same recipe is taken from the jar, with nothing to cook or buy,
-- until somebody says it is all gone. It is never counted down. Not a
-- `cooking`: that counts portions and is dated by the ticks of its meals, and
-- a jar has neither. It belongs to a home, like the week it is made in: the
-- per-home tables' RLS (`my_home_ids()`).
--
-- **The previous release** never reads this table, so it goes on deriving a
-- small batch where a jar would serve; nothing it writes touches one.

create table made_batch (
  id            uuid primary key default gen_random_uuid(),
  household_id  uuid not null references household(id),
  recipe_id     uuid not null references recipe(id),
  batches       numeric not null
                constraint made_batch_batches_positive check (batches > 0),
  made_on       date not null,
  gone_at       timestamptz,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  deleted_at    timestamptz
);

comment on table made_batch is
  'A recipe made ahead on a day with nobody eating it (exec plan 0075): cooked '
  'and bought in made_on''s week, then used by other recipes'' lines until '
  'gone_at. Never counted down.';
comment on column made_batch.made_on is
  'The day it is made. On hand from that day on; nothing has to confirm it.';
comment on column made_batch.gone_at is
  'When it was said to be all gone. Null while it is still there, past its '
  'shelf life or not.';

create index made_batch_household_idx on made_batch (household_id);
create index made_batch_recipe_idx    on made_batch (recipe_id);

alter table made_batch enable row level security;

create policy made_batch_read on made_batch
  for select using (household_id in (select my_home_ids()));
create policy made_batch_write on made_batch
  for insert with check (household_id in (select my_home_ids()));
create policy made_batch_update on made_batch
  for update using (household_id in (select my_home_ids()))
  with check (household_id in (select my_home_ids()));

grant select, insert, update on made_batch to authenticated;
grant all on made_batch to service_role;

alter publication powersync add table made_batch;
