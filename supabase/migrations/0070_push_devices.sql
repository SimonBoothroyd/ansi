-- 0070_push_devices.sql — the devices a push reaches, and a feast's timers
-- rung on all of them (exec plan 0070, slice 8).
--
-- `push_device` is one row per signed-in phone or browser: the person, the
-- home it rings for, how to reach it (an FCM token on Android, a Web Push
-- subscription on the web) and *Ring on this phone* (`rings`). A device
-- registers through `push_device_register` (an RPC, never a client insert),
-- each launch, so its row follows its person to the home they live in; it
-- leaves through `push_device_forget` on sign-out. The rows sync to the home
-- with an explicit column list, never the token, so a tablet can say which
-- other devices ring; a device may change only its own `rings`.
--
-- `feast_extension` is one row per *+1 min* (or the timer sheet's −1 min) on
-- one feast timer, never edited: the minutes it added to that one task. It
-- lengthens the task, start unmoved, on every device (`FeastLive.apply`) and
-- in the ring below; rows add up, so two phones pressing at once both count.
-- Like a nudge it names its plan by `planned_at`; a re-plan starts clean.
-- A table of its own, not a kind of nudge: the previous release reads every
-- `feast_nudge` row as a slide of the whole plan.
--
-- `feast_rings_between` reads, from the saved plan, the ticks, the nudges
-- and the extensions, when each of a feast's timers ends: the same replay the app runs
-- (`FeastLive.apply`, `FeastTask.rings`, `feastTimersDue`), in the kitchen's
-- time zone (the home's devices say theirs). `pg_cron` asks every ten
-- seconds whether one has just ended that no push has rung, and only then
-- calls `feast-ring` through `pg_net`; the function claims each ring
-- (`feast_ring_claim`) so it is rung once, and marks it sent. A tick or a
-- nudge moves the end the next look reads, so nothing is scheduled ahead.
--
-- The function's URL and secret live in Vault (`feast_ring_url`,
-- `feast_ring_secret`), set once per stack; without them nothing is called.
-- Per-home RLS (`my_home_ids()`), no unique index beyond the id (0011).
-- **The previous release** never reads any of it.

create extension if not exists pg_net with schema extensions;
create extension if not exists pg_cron;

create table push_device (
  id            uuid primary key,
  household_id  uuid not null references household(id),
  member_id     uuid not null references household_member(id),
  auth_user_id  uuid not null references auth.users(id) on delete cascade,
  platform      text not null
                constraint push_device_platform check (platform in ('android', 'web')),
  form          text not null
                constraint push_device_form check (form in ('phone', 'tablet', 'computer')),
  token         text not null
                constraint push_device_token_nonblank check (btrim(token) <> ''),
  keys          jsonb
                constraint push_device_keys_is_object check (keys is null or jsonb_typeof(keys) = 'object'),
  time_zone     text,
  rings         boolean not null default true,
  seen_at       timestamptz not null default now(),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  deleted_at    timestamptz,
  constraint push_device_web_keys check (
    (platform = 'web') = (keys is not null))
);

comment on table push_device is
  'A phone or browser a push reaches (exec plan 0070, slice 8): one row per '
  'sign-in on a device, made and moved by push_device_register, soft-deleted '
  'by push_device_forget on sign-out. Synced to the home without its token.';
comment on column push_device.member_id is
  'The person, as their household_member row in the home the device rings for.';
comment on column push_device.platform is
  '"android": token is an FCM registration token. "web": token is the Web '
  'Push subscription''s endpoint, and keys its {p256dh, auth}.';
comment on column push_device.form is
  'What the device is, for the words "Also ringing on Ada''s phone".';
comment on column push_device.time_zone is
  'The device''s IANA time zone: the kitchen''s clock, which a feast''s '
  'times are read in.';
comment on column push_device.rings is
  'Ring on this phone: a feast''s timers (and every other push) reach it. '
  'Starts on; the device itself turns it off.';
comment on column push_device.seen_at is
  'When the device last registered: the newest says the kitchen''s time zone.';

create index push_device_household_idx on push_device (household_id) where deleted_at is null;
create index push_device_token_idx on push_device (token) where deleted_at is null;

alter table push_device enable row level security;

create policy push_device_read on push_device
  for select using (household_id in (select my_home_ids()));
create policy push_device_update on push_device
  for update using (member_id in (select my_member_ids()))
  with check (member_id in (select my_member_ids()));

-- Never the token, the keys, the person's auth id or the zone: a member reads
-- which devices ring, and changes only whether their own does.
grant select (id, household_id, member_id, platform, form, rings, seen_at,
              created_at, updated_at, deleted_at)
  on push_device to authenticated;
grant update (rings, updated_at) on push_device to authenticated;
grant all on push_device to service_role;

alter publication powersync add table push_device;

-- ---------------------------------------------------------------------------
-- Registering and leaving.
-- ---------------------------------------------------------------------------

create or replace function push_device_register(
  p_id        uuid,
  p_platform  text,
  p_form      text,
  p_token     text,
  p_keys      jsonb default null,
  p_time_zone text default null
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_home   uuid := current_household_id();
  v_member uuid := current_member_id();
  v_zone   text := case
    when p_time_zone is not null
     and exists (select 1 from pg_timezone_names where name = p_time_zone)
    then p_time_zone end;
begin
  if auth.uid() is null or v_home is null or v_member is null then
    raise exception 'push_device_register: not signed in to a home'
      using errcode = '42501';
  end if;
  if exists (select 1 from push_device
              where id = p_id and auth_user_id <> auth.uid()) then
    raise exception 'push_device_register: that device is someone else''s'
      using errcode = '42501';
  end if;
  -- One device, one row: the same token under another id is an earlier
  -- sign-in on this device, and rings no more.
  update push_device
     set deleted_at = now(), updated_at = now()
   where token = p_token and id <> p_id and deleted_at is null;
  insert into push_device (id, household_id, member_id, auth_user_id,
                           platform, form, token, keys, time_zone, seen_at)
  values (p_id, v_home, v_member, auth.uid(),
          p_platform, p_form, p_token, p_keys, v_zone, now())
  on conflict (id) do update
     set household_id = excluded.household_id,
         member_id    = excluded.member_id,
         platform     = excluded.platform,
         form         = excluded.form,
         token        = excluded.token,
         keys         = excluded.keys,
         time_zone    = coalesce(excluded.time_zone, push_device.time_zone),
         seen_at      = now(),
         -- Moved homes: the switch is the old home's no longer.
         rings        = case when push_device.household_id = excluded.household_id
                             then push_device.rings else true end,
         deleted_at   = null,
         updated_at   = now();
end;
$$;

comment on function push_device_register(uuid, text, text, text, jsonb, text) is
  'Makes or refreshes this device''s push_device row for the caller, in the '
  'home they live in. Run by the app on each launch; keeps Ring on this phone.';

create or replace function push_device_forget(p_id uuid)
returns void
language sql
security definer
set search_path = public
as $$
  update push_device
     set deleted_at = now(), updated_at = now()
   where id = p_id and auth_user_id = auth.uid() and deleted_at is null;
$$;

comment on function push_device_forget(uuid) is
  'Signing out: this device rings for the caller no more.';

revoke execute on function push_device_register(uuid, text, text, text, jsonb, text) from public, anon;
revoke execute on function push_device_forget(uuid) from public, anon;
grant execute on function push_device_register(uuid, text, text, text, jsonb, text) to authenticated;
grant execute on function push_device_forget(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Who a push reaches: every device of everyone who lives in the home, that
-- rings. The sender's one query (`_shared/push.ts`).
-- ---------------------------------------------------------------------------

create or replace function push_devices_of(p_home uuid)
returns table (id uuid, platform text, token text, keys jsonb)
language sql
stable
security definer
set search_path = public
as $$
  select d.id, d.platform, d.token, d.keys
    from push_device d
    join household_member m on m.id = d.member_id
   where d.household_id = p_home
     and d.rings
     and d.deleted_at is null
     and m.household_id = p_home
     and m.here
     and m.deleted_at is null;
$$;

comment on function push_devices_of(uuid) is
  'Every device a push to this home reaches: its people''s, Ring on this '
  'phone on. For the server''s sender only.';

-- ---------------------------------------------------------------------------
-- One feast timer made longer.
-- ---------------------------------------------------------------------------

create table feast_extension (
  id               uuid primary key default gen_random_uuid(),
  household_id     uuid not null references household(id),
  feast_id         uuid not null references feast(id),
  task_id          text not null
                   constraint feast_extension_task_nonblank check (btrim(task_id) <> ''),
  plan_planned_at  timestamptz not null,
  minutes          smallint not null
                   constraint feast_extension_minutes_range check (minutes <> 0 and minutes between -240 and 240),
  extended_at      timestamptz not null,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  deleted_at       timestamptz
);

comment on table feast_extension is
  'One feast timer made longer or shorter (exec plan 0070): one row per +1 min '
  'or -1 min, added to that task''s minutes by every device and by the ring. '
  'Never edited.';
comment on column feast_extension.plan_planned_at is
  'The feast_plan.planned_at of the plan it changed; an older plan''s is not '
  'read.';

create index feast_extension_feast_idx on feast_extension (feast_id);

alter table feast_extension enable row level security;

create policy feast_extension_read on feast_extension
  for select using (household_id in (select my_home_ids()));
create policy feast_extension_write on feast_extension
  for insert with check (household_id in (select my_home_ids()));
create policy feast_extension_update on feast_extension
  for update using (household_id in (select my_home_ids()))
  with check (household_id in (select my_home_ids()));

grant select, insert, update on feast_extension to authenticated;
grant all on feast_extension to service_role;

alter publication powersync add table feast_extension;

-- ---------------------------------------------------------------------------
-- A feast's timers, as they end.
-- ---------------------------------------------------------------------------

-- One timer's end: whose, which, when, and its words.
create type feast_ring_due as (
  household_id    uuid,
  feast_id        uuid,
  task_id         text,
  plan_planned_at timestamptz,
  ends_at         timestamptz,
  label           text,
  dish_title      text,
  next_label      text,
  feast_name      text
);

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
  tasks as (
    select pl.*, t.value as task, t.value ->> 'id' as task_id
      from plans pl
      cross join lateral jsonb_array_elements(pl.plan -> 'tasks') t
     where jsonb_typeof(t.value) = 'object'
       and t.value ->> 'start' ~ '^([01]?[0-9]|2[0-3]):[0-5][0-9]$'
       and jsonb_typeof(t.value -> 'minutes') = 'number'
  ),
  live as (
    -- Each nudge slides every task it did not keep (FeastPlan.nudged), so a
    -- task's start is its planned one plus every such nudge's minutes.
    select tk.*,
           split_part(tk.task ->> 'start', ':', 1)::int * 60
             + split_part(tk.task ->> 'start', ':', 2)::int
             + coalesce((select sum(n.minutes)::int
                           from feast_nudge n
                          where n.feast_id = tk.feast_id
                            and n.plan_planned_at = tk.planned_at
                            and n.deleted_at is null
                            and not (n.kept ? tk.task_id)), 0)
             as start_min,
           -- Each +1 min (or -1 min) on this task lengthens it, start unmoved.
           (tk.task ->> 'minutes')::int
             + coalesce((select sum(e.minutes)::int
                           from feast_extension e
                          where e.feast_id = tk.feast_id
                            and e.task_id = tk.task_id
                            and e.plan_planned_at = tk.planned_at
                            and e.deleted_at is null), 0)
             as minutes,
           exists (select 1 from feast_tick x
                    where x.feast_id = tk.feast_id
                      and x.task_id = tk.task_id
                      and x.plan_planned_at = tk.planned_at
                      and x.deleted_at is null) as ticked
      from tasks tk
  ),
  rings as (
    -- FeastTask.rings: a recipe timer, or a wait with no place on the stove.
    select l.*,
           ((l.day::timestamp
              + make_interval(mins => l.start_min + l.minutes))
             at time zone l.zone) as ends_at
      from live l
     where not l.ticked
       and ((l.task ? 'timer' and jsonb_typeof(l.task -> 'timer') = 'object')
            or (l.task ->> 'kind' = 'passive'
                and coalesce(jsonb_typeof(l.task -> 'station'), 'null') = 'null'))
  )
  select r.household_id, r.feast_id, r.task_id, r.planned_at, r.ends_at,
         r.task ->> 'label',
         coalesce((select dd ->> 'title'
                     from jsonb_array_elements(coalesce(r.setup -> 'dishes', '[]'::jsonb)) dd
                    where dd ->> 'id' = r.task ->> 'dish'
                    limit 1), r.task ->> 'dish'),
         -- What to do now: the dish's next job, not yet ticked.
         (select n.task ->> 'label'
            from live n
           where n.feast_id = r.feast_id
             and n.task ->> 'dish' = r.task ->> 'dish'
             and n.task_id <> r.task_id
             and not n.ticked
             and n.start_min >= r.start_min + r.minutes
           order by n.start_min, n.task_id
           limit 1),
         r.feast_name
    from rings r
   where r.ends_at > p_from
     and r.ends_at <= p_to;
$$;

comment on function feast_rings_between(timestamptz, timestamptz) is
  'Every feast timer that ends after p_from and by p_to: the saved plan with '
  'its nudges replayed and its ticks left out, read in the kitchen''s zone.';

-- What has been rung: one row per timer's end, so a ring goes once, and a
-- nudge that moves an end rings the new one.
create table feast_ring (
  feast_id        uuid not null references feast(id),
  task_id         text not null,
  plan_planned_at timestamptz not null,
  ends_at         timestamptz not null,
  household_id    uuid not null references household(id),
  claimed_at      timestamptz not null default now(),
  sent_at         timestamptz,
  primary key (feast_id, task_id, plan_planned_at, ends_at)
);

comment on table feast_ring is
  'Server-only: each feast timer''s end a push was rung for (exec plan 0070, '
  'slice 8). Claimed before sending, marked sent after; a claim not sent '
  'within 30 s is taken again.';

alter table feast_ring enable row level security;
grant all on feast_ring to service_role;

-- How long after its end a timer may still ring: a late look still rings.
create or replace function feast_ring_late() returns interval
language sql immutable as $$ select interval '5 minutes' $$;

create or replace function feast_rings_due()
returns setof feast_ring_due
language sql
stable
security definer
set search_path = public
as $$
  select r.*
    from feast_rings_between(now() - feast_ring_late(), now()) r
   where not exists (
     select 1 from feast_ring s
      where s.feast_id = r.feast_id
        and s.task_id = r.task_id
        and s.plan_planned_at = r.plan_planned_at
        and s.ends_at = r.ends_at
        and (s.sent_at is not null or s.claimed_at > now() - interval '30 seconds'));
$$;

create or replace function feast_ring_claim()
returns setof feast_ring_due
language plpgsql
security definer
set search_path = public
as $$
declare
  r feast_ring_due;
begin
  delete from feast_ring where ends_at < now() - interval '2 days';
  for r in select * from feast_rings_due() loop
    insert into feast_ring (feast_id, task_id, plan_planned_at, ends_at, household_id, claimed_at)
    values (r.feast_id, r.task_id, r.plan_planned_at, r.ends_at, r.household_id, now())
    on conflict (feast_id, task_id, plan_planned_at, ends_at) do update
       set claimed_at = now()
     where feast_ring.sent_at is null
       and feast_ring.claimed_at <= now() - interval '30 seconds';
    if found then
      return next r;
    end if;
  end loop;
end;
$$;

comment on function feast_ring_claim() is
  'The feast timers that have just ended and that no push has rung, each '
  'claimed so a second caller does not ring it too. For feast-ring only.';

create or replace function feast_ring_sent(
  p_feast uuid, p_task text, p_planned_at timestamptz, p_ends_at timestamptz)
returns void
language sql
security definer
set search_path = public
as $$
  update feast_ring set sent_at = now()
   where feast_id = p_feast and task_id = p_task
     and plan_planned_at = p_planned_at and ends_at = p_ends_at;
$$;

-- The look, every ten seconds: a call only when something is due, and only
-- once the stack has its URL and secret.
create or replace function feast_rings_kick()
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_url    text;
  v_secret text;
begin
  if not exists (select 1 from feast_rings_due()) then
    return false;
  end if;
  select decrypted_secret into v_url
    from vault.decrypted_secrets where name = 'feast_ring_url';
  select decrypted_secret into v_secret
    from vault.decrypted_secrets where name = 'feast_ring_secret';
  if v_url is null or v_secret is null then
    return false;
  end if;
  perform net.http_post(
    url := v_url,
    body := '{}'::jsonb,
    headers := jsonb_build_object(
      'content-type', 'application/json',
      'x-ring-secret', v_secret),
    timeout_milliseconds := 5000);
  return true;
end;
$$;

comment on function feast_rings_kick() is
  'pg_cron, every ten seconds: calls feast-ring when a feast timer has just '
  'ended and no push has rung it. False when nothing is due or Vault lacks '
  'feast_ring_url / feast_ring_secret.';

revoke execute on function push_devices_of(uuid) from public, anon, authenticated;
revoke execute on function feast_rings_between(timestamptz, timestamptz) from public, anon, authenticated;
revoke execute on function feast_ring_late() from public, anon, authenticated;
revoke execute on function feast_rings_due() from public, anon, authenticated;
revoke execute on function feast_ring_claim() from public, anon, authenticated;
revoke execute on function feast_ring_sent(uuid, text, timestamptz, timestamptz) from public, anon, authenticated;
revoke execute on function feast_rings_kick() from public, anon, authenticated;
grant execute on function push_devices_of(uuid) to service_role;
grant execute on function feast_rings_between(timestamptz, timestamptz) to service_role;
grant execute on function feast_ring_late() to service_role;
grant execute on function feast_rings_due() to service_role;
grant execute on function feast_ring_claim() to service_role;
grant execute on function feast_ring_sent(uuid, text, timestamptz, timestamptz) to service_role;
grant execute on function feast_rings_kick() to service_role;

select cron.schedule('feast-rings', '10 seconds', 'select feast_rings_kick()');

-- Every look leaves a line in cron's history: a week of it is kept.
select cron.schedule('cron-history', '17 3 * * *',
  $$delete from cron.job_run_details where end_time < now() - interval '7 days'$$);
