-- 0068_feast_ticks_and_nudges.sql — a feast being cooked: the jobs ticked off,
-- and the nudges that slide what has not started (exec plan 0070).
--
-- Ticks and nudges never merge into `feast_plan`: two phones and the tablet
-- tick and nudge at once, and each write is a small row of its own, so none
-- overwrites another's.
--
-- `feast_tick` is one row per job ticked off, whose id the app derives from
-- the feast and the task, so two phones ticking one job write one row; a
-- second tap (undo) soft-deletes it. Anyone in the home may tick any job.
--
-- `feast_nudge` is one row per nudge, never edited: the minutes everything
-- not yet started slid by, and the tasks it left where they were (already
-- started or ticked). Every phone replays the nudges in order over the saved
-- plan, so they all draw the same times. A nudge never calls the agent.
--
-- Both name the plan they were made against by its `planned_at`: a plan made
-- again starts with no ticks and no nudges, and the old rows are simply not
-- read. The per-home tables' RLS (`my_home_ids()`). No unique index beyond the
-- id (0011's doctrine). **The previous release** never reads either table.

create table feast_tick (
  id               uuid primary key default gen_random_uuid(),
  household_id     uuid not null references household(id),
  feast_id         uuid not null references feast(id),
  task_id          text not null
                   constraint feast_tick_task_nonblank check (btrim(task_id) <> ''),
  plan_planned_at  timestamptz not null,
  ticked_at        timestamptz not null,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  deleted_at       timestamptz
);

comment on table feast_tick is
  'A job of a feast''s plan ticked off (exec plan 0070): one row per feast and '
  'task, whose id the app derives from both; an undo soft-deletes it.';
comment on column feast_tick.task_id is
  'The plan task''s id, as feast_plan.plan names it.';
comment on column feast_tick.plan_planned_at is
  'The feast_plan.planned_at of the plan it was ticked on; a tick of an older '
  'plan is not read.';
comment on column feast_tick.ticked_at is
  'When it was ticked, so the kitchen sees how far ahead it finished.';

create index feast_tick_feast_idx on feast_tick (feast_id);

create table feast_nudge (
  id               uuid primary key default gen_random_uuid(),
  household_id     uuid not null references household(id),
  feast_id         uuid not null references feast(id),
  plan_planned_at  timestamptz not null,
  minutes          smallint not null
                   constraint feast_nudge_minutes_range check (minutes <> 0 and minutes between -240 and 240),
  kept             jsonb not null default '[]'
                   constraint feast_nudge_kept_is_array check (jsonb_typeof(kept) = 'array'),
  nudged_at        timestamptz not null,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  deleted_at       timestamptz
);

comment on table feast_nudge is
  'A feast''s plan slid later or earlier (exec plan 0070): one row per nudge, '
  'replayed in nudged_at order over the saved plan by every phone. Never '
  'replans.';
comment on column feast_nudge.minutes is
  'How far everything not yet started moved: later when positive, earlier '
  'when negative.';
comment on column feast_nudge.kept is
  'The plan task ids that stayed where they were: started or ticked when the '
  'nudge was made. A running timer stays put.';
comment on column feast_nudge.plan_planned_at is
  'The feast_plan.planned_at of the plan it nudged; a nudge of an older plan '
  'is not read.';

create index feast_nudge_feast_idx on feast_nudge (feast_id);

alter table feast_tick enable row level security;
alter table feast_nudge enable row level security;

create policy feast_tick_read on feast_tick
  for select using (household_id in (select my_home_ids()));
create policy feast_tick_write on feast_tick
  for insert with check (household_id in (select my_home_ids()));
create policy feast_tick_update on feast_tick
  for update using (household_id in (select my_home_ids()))
  with check (household_id in (select my_home_ids()));

create policy feast_nudge_read on feast_nudge
  for select using (household_id in (select my_home_ids()));
create policy feast_nudge_write on feast_nudge
  for insert with check (household_id in (select my_home_ids()));
create policy feast_nudge_update on feast_nudge
  for update using (household_id in (select my_home_ids()))
  with check (household_id in (select my_home_ids()));

grant select, insert, update on feast_tick, feast_nudge to authenticated;
grant all on feast_tick, feast_nudge to service_role;

alter publication powersync add table feast_tick, feast_nudge;
