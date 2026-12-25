-- 0072_feast_starts_and_edits.sql — a feast's timers start when a cook says
-- so, and its plan can be changed by hand (exec plan 0070).
--
-- `feast_start` is one row per timed step started (*It's in*), whose id the
-- app derives from the feast and the task, so two phones tapping one step
-- write one row; taking it back soft-deletes it. Its timer runs from
-- `started_at` for the task's whole time. Nothing starts by itself any more.
-- What a late start costs the rest of the plan is a `feast_nudge`, as before.
--
-- `feast_edit` is one row per change a cook makes: the tasks it changed,
-- added or took out, as they are after it, and dinner's time if that moved.
-- Never merged into `feast_plan`; every phone replays the edits in order over
-- the saved plan, then the nudges and the extra minutes over those.
--
-- The ring (0070) follows: a timer rings `minutes` after it was started, and
-- something nobody has said is in rings once as its time comes round.
--
-- Both tables name the plan they belong to by its `planned_at`, so a plan
-- made again starts clean. The per-home tables' RLS (`my_home_ids()`). No
-- unique index beyond the id (0011's doctrine).
--
-- **The previous release** reads neither table: it still starts the plan's
-- timers itself, on the phone with the feast open, and its nudges, ticks and
-- extra minutes read the same here. Those timers no longer ring on its
-- home's other devices, as nobody has said they were started.

create table feast_start (
  id               uuid primary key default gen_random_uuid(),
  household_id     uuid not null references household(id),
  feast_id         uuid not null references feast(id),
  task_id          text not null
                   constraint feast_start_task_nonblank check (btrim(task_id) <> ''),
  plan_planned_at  timestamptz not null,
  started_at       timestamptz not null,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  deleted_at       timestamptz
);

comment on table feast_start is
  'A timed step of a feast''s plan started (exec plan 0070): one row per feast '
  'and task, whose id the app derives from both; taking it back soft-deletes '
  'it.';
comment on column feast_start.task_id is
  'The plan task''s id, as feast_plan.plan or a feast_edit names it.';
comment on column feast_start.plan_planned_at is
  'The feast_plan.planned_at of the plan it was started on; a start on an '
  'older plan is not read.';
comment on column feast_start.started_at is
  'When it went in: its timer ends its task''s minutes after this.';

create index feast_start_feast_idx on feast_start (feast_id);

create table feast_edit (
  id               uuid primary key default gen_random_uuid(),
  household_id     uuid not null references household(id),
  feast_id         uuid not null references feast(id),
  plan_planned_at  timestamptz not null,
  changes          jsonb not null default '[]'
                   constraint feast_edit_changes_is_array check (jsonb_typeof(changes) = 'array'),
  serve_at         smallint
                   constraint feast_edit_serve_at_range check (serve_at between 0 and 2879),
  edited_at        timestamptz not null,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  deleted_at       timestamptz
);

comment on table feast_edit is
  'A feast''s plan changed by a cook (exec plan 0070): one row per change, '
  'replayed in edited_at order over the saved plan by every phone; Undo '
  'soft-deletes it. Never replans.';
comment on column feast_edit.changes is
  '[{id, task}]: each task changed or added, whole, as feast_plan.plan holds '
  'one, or null for one taken out. Its times are before any nudge or extra '
  'minute.';
comment on column feast_edit.serve_at is
  'When dinner is after it, in minutes since the day''s midnight and before '
  'any nudge; null when it did not move.';
comment on column feast_edit.plan_planned_at is
  'The feast_plan.planned_at of the plan it changed; an edit of an older plan '
  'is not read.';

create index feast_edit_feast_idx on feast_edit (feast_id);

alter table feast_start enable row level security;
alter table feast_edit enable row level security;

create policy feast_start_read on feast_start
  for select using (household_id in (select my_home_ids()));
create policy feast_start_write on feast_start
  for insert with check (household_id in (select my_home_ids()));
create policy feast_start_update on feast_start
  for update using (household_id in (select my_home_ids()))
  with check (household_id in (select my_home_ids()));

create policy feast_edit_read on feast_edit
  for select using (household_id in (select my_home_ids()));
create policy feast_edit_write on feast_edit
  for insert with check (household_id in (select my_home_ids()));
create policy feast_edit_update on feast_edit
  for update using (household_id in (select my_home_ids()))
  with check (household_id in (select my_home_ids()));

grant select, insert, update on feast_start, feast_edit to authenticated;
grant all on feast_start, feast_edit to service_role;

alter publication powersync add table feast_start, feast_edit;

-- ---------------------------------------------------------------------------
-- The ring: what was started, as it ends, and what was not, as it falls due.
-- ---------------------------------------------------------------------------

-- `kind`: 'timer' (it ran its time) or 'start' (due to go in, and nobody has
-- said it is). `does`: what its button says, as the step's own does.
alter type feast_ring_due add attribute kind text;
alter type feast_ring_due add attribute does text;

create or replace function feast_rings_between(p_from timestamptz, p_to timestamptz)
returns setof feast_ring_due
language sql
stable
security definer
set search_path = public
as $$
  with plans as (
    select f.id as feast_id, f.household_id, f.name as feast_name,
           p.plan, p.setup, p.planned_at,
           (w.week_start_date + f.day_of_week) as day,
           coalesce((select d.time_zone from push_device d
                      where d.household_id = f.household_id
                        and d.time_zone is not null
                      order by d.seen_at desc
                      limit 1), 'UTC') as zone
      from feast f
      join feast_plan p on p.feast_id = f.id
      join week_plan w on w.id = f.week_plan_id
     where f.deleted_at is null
       and p.deleted_at is null
       and p.plan is not null
       and p.planned_at is not null
       -- A day either side covers every zone's midnight.
       and (w.week_start_date + f.day_of_week)
           between (p_from at time zone 'UTC')::date - 1
               and (p_to at time zone 'UTC')::date + 1
  ),
  edited as (
    -- Each task a cook changed, as the last edit left it (FeastLive.edited).
    select distinct on (pl.feast_id, c.value ->> 'id')
           pl.feast_id, c.value ->> 'id' as task_id, c.value -> 'task' as task
      from plans pl
      join feast_edit e
        on e.feast_id = pl.feast_id
       and e.plan_planned_at = pl.planned_at
       and e.deleted_at is null
      cross join lateral jsonb_array_elements(e.changes) c
     order by pl.feast_id, c.value ->> 'id', e.edited_at desc, e.id::text desc
  ),
  said as (
    select pl.feast_id, t.value as task
      from plans pl
      cross join lateral jsonb_array_elements(pl.plan -> 'tasks') t
     where not exists (select 1 from edited e
                        where e.feast_id = pl.feast_id
                          and e.task_id = t.value ->> 'id')
    union all
    -- One taken out is a JSON null.
    select e.feast_id, e.task from edited e
  ),
  tasks as (
    select pl.*, s.task, s.task ->> 'id' as task_id
      from plans pl
      join said s on s.feast_id = pl.feast_id
     where jsonb_typeof(s.task) = 'object'
       and s.task ->> 'start' ~ '^([01]?[0-9]|2[0-3]):[0-5][0-9]$'
       and jsonb_typeof(s.task -> 'minutes') = 'number'
  ),
  live as (
    select tk.*,
           -- Where it started, or its planned start plus every nudge that
           -- did not keep it (FeastLive.apply).
           coalesce(
             floor(extract(epoch from
               (st.started_at at time zone tk.zone) - tk.day::timestamp) / 60)::int,
             split_part(tk.task ->> 'start', ':', 1)::int * 60
               + split_part(tk.task ->> 'start', ':', 2)::int
               + coalesce((select sum(n.minutes)::int
                             from feast_nudge n
                            where n.feast_id = tk.feast_id
                              and n.plan_planned_at = tk.planned_at
                              and n.deleted_at is null
                              and not (n.kept ? tk.task_id)), 0))
             as start_min,
           -- Each +1 min (or -1 min) on this task lengthens it, start unmoved.
           greatest(0, (tk.task ->> 'minutes')::int
             + coalesce((select sum(e.minutes)::int
                           from feast_extension e
                          where e.feast_id = tk.feast_id
                            and e.task_id = tk.task_id
                            and e.plan_planned_at = tk.planned_at
                            and e.deleted_at is null), 0))
             as minutes,
           st.started_at,
           coalesce(jsonb_typeof(tk.task -> 'station'), 'null') = 'object' as placed,
           (tk.task -> 'station') ? 'oven' as in_oven,
           tk.task ->> 'kind' = 'passive' as alone,
           exists (select 1 from feast_tick x
                    where x.feast_id = tk.feast_id
                      and x.task_id = tk.task_id
                      and x.plan_planned_at = tk.planned_at
                      and x.deleted_at is null) as ticked
      from tasks tk
      left join lateral (
        select min(s.started_at) as started_at
          from feast_start s
         where s.feast_id = tk.feast_id
           and s.task_id = tk.task_id
           and s.plan_planned_at = tk.planned_at
           and s.deleted_at is null) st on true
  ),
  -- What goes on in the same place straight after it (feastSteps): the fat
  -- has heated, so the batter goes in. Its start is the first one's end.
  onward as (
    select a.feast_id, a.task_id, a.started_at, n.task_id as next_id,
           n.task ->> 'label' as next_label
      from live a
      join lateral (
        select b.task_id, b.task
          from live b
         where b.feast_id = a.feast_id
           and jsonb_typeof(b.task -> 'after') = 'array'
           and (b.task -> 'after') ? a.task_id
           and b.task -> 'station' = a.task -> 'station'
           and b.start_min - (a.start_min + a.minutes) <= 5
         order by b.start_min, b.task_id
         limit 1) n on true
     where a.alone and a.placed
  ),
  rings as (
    -- FeastTask.rings, started: anything that cooks or waits by itself, and
    -- a job on a recipe timer.
    select l.*, 'timer' as kind,
           l.started_at + make_interval(mins => l.minutes) as ends_at,
           case
             when o.next_id is not null then
               case when l.in_oven then 'It’s in' else 'It’s on' end
             when not l.alone or not l.placed
               or l.task ->> 'label' ~* '^\s*(pre-?heat|heat|warm|melt|bring)\M'
               then 'Done'
             when l.in_oven then 'It’s out'
             else 'It’s off'
           end as does,
           o.next_label as onward_label
      from live l
      left join onward o on o.feast_id = l.feast_id and o.task_id = l.task_id
     where l.started_at is not null
       and not l.ticked
       and l.minutes > 0
       and (l.alone
            or (l.task ? 'timer' and jsonb_typeof(l.task -> 'timer') = 'object'))
    union all
    -- Due to go in, and nobody has said it is. What heats for it, once on,
    -- rings for it instead.
    select l.*, 'start',
           (l.day::timestamp + make_interval(mins => l.start_min))
             at time zone l.zone,
           case when l.in_oven
                 and not (coalesce(jsonb_array_length(
                            case when jsonb_typeof(l.task -> 'after') = 'array'
                                 then l.task -> 'after' end), 0) = 0
                          and coalesce(jsonb_typeof(l.task -> 'timer'), 'null') = 'null'
                          and not exists (
                            select 1 from jsonb_array_elements_text(
                              case when jsonb_typeof(l.task -> 'sources') = 'array'
                                   then l.task -> 'sources' else '[]'::jsonb end) s(ref)
                             where s.ref like 'timer:%' or s.ref like 'line:%'))
                then 'It’s in' else 'It’s on' end,
           null
      from live l
     where l.started_at is null
       and not l.ticked
       and l.alone and l.placed and l.minutes > 0
       and not exists (select 1 from onward o
                        where o.feast_id = l.feast_id
                          and o.next_id = l.task_id
                          and o.started_at is not null)
  )
  select r.household_id, r.feast_id, r.task_id, r.planned_at, r.ends_at,
         r.task ->> 'label',
         coalesce((select dd ->> 'title'
                     from jsonb_array_elements(coalesce(r.setup -> 'dishes', '[]'::jsonb)) dd
                    where dd ->> 'id' = r.task ->> 'dish'
                    limit 1), r.task ->> 'dish'),
         -- What to do now: what goes on in its place, else the dish's next
         -- job not yet ticked. Something due to go in is itself the job.
         case when r.kind = 'timer' then coalesce(r.onward_label,
           (select n.task ->> 'label'
              from live n
             where n.feast_id = r.feast_id
               and n.task ->> 'dish' = r.task ->> 'dish'
               and n.task_id <> r.task_id
               and not n.ticked
               and n.start_min >= r.start_min + r.minutes
             order by n.start_min, n.task_id
             limit 1)) end,
         r.feast_name,
         r.kind,
         r.does
    from rings r
   where r.ends_at > p_from
     and r.ends_at <= p_to;
$$;

comment on function feast_rings_between(timestamptz, timestamptz) is
  'Every feast timer that ends after p_from and by p_to, its whole time from '
  'when it was started, and everything due to go in then that nobody has '
  'started: the saved plan with its edits, nudges and extra minutes replayed '
  'and its ticks left out, planned times read in the kitchen''s zone.';
comment on column feast_ring.ends_at is
  'When the timer ended, or when something not started was due.';
