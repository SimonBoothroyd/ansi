-- 0069_feast_runs.sql — a feast planned on the server, a step at a time (exec
-- plan 0070, slice 9).
--
-- The app asks for a plan with one `feast_run` and a `feast_run_dish` per dish,
-- then only reads how it goes. The `feast-plan` edge function does one step
-- per call: a recipe's breakdown, the first turn, one turn of the agent with
-- its tools, or a cook's reply. Each step commits, and a trigger here kicks
-- the next through pg_net, which sends only once its transaction commits; a
-- pg_cron watchdog kicks again whatever stalled. The conversation lives in
-- `feast_run_message`, which no client reads; what a cook says goes up as an
-- insert-only `feast_run_reply`. The URL and the worker's secret are Vault
-- values (`feast_plan_url`, `feast_plan_secret`); without them a kick only
-- notes its time. Per-home RLS (`my_home_ids()`), no unique index beyond the
-- keys (0011's doctrine). **The previous release** reads none of these; the
-- plan the server writes is the `feast_plan` row it already reads.

create extension if not exists pg_net with schema extensions;
create extension if not exists pg_cron with schema pg_catalog;

create table feast_run (
  id                   uuid primary key default gen_random_uuid(),
  household_id         uuid not null references household(id),
  feast_id             uuid not null references feast(id),
  fingerprint          text not null
                       constraint feast_run_fingerprint_shape check (fingerprint ~ '^[0-9a-f]{64}$'),
  inputs               jsonb not null
                       constraint feast_run_inputs_is_object check (jsonb_typeof(inputs) = 'object')
                       constraint feast_run_inputs_size check (pg_column_size(inputs) <= 65536),
  requested_by         uuid references household_member(id),
  requested_device     text
                       constraint feast_run_requested_device_size check (length(requested_device) <= 200),
  status               text not null default 'queued'
                       constraint feast_run_status_known check (status in (
                         'queued', 'recipes', 'planning', 'asking', 'ready', 'not_quite',
                         'kept', 'capped', 'stopped', 'replaced')),
  round                smallint not null default 1,
  turns                smallint not null default 0,
  spent_usd            numeric not null default 0,
  carried_usd          numeric not null default 0,
  cap_usd              numeric not null default 5.00,
  setup                jsonb,
  question             jsonb,
  answers              jsonb not null default '[]'
                       constraint feast_run_answers_is_array check (jsonb_typeof(answers) = 'array'),
  best_plan            jsonb,
  best_violations      jsonb,
  error                jsonb,
  started_at           timestamptz,
  planning_started_at  timestamptz,
  finished_at          timestamptz,
  asked_at             timestamptz,
  reminded_at          timestamptz,
  -- Server bookkeeping, never synced.
  step                 integer not null default 0,
  kicked_at            timestamptz,
  lease_until          timestamptz,
  lease_id             uuid,
  attempts             smallint not null default 0,
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now(),
  deleted_at           timestamptz
);

comment on table feast_run is
  'One go at planning a feast on the server (exec plan 0070, slice 9). The app '
  'inserts it with what is planned from; the feast-plan function writes the '
  'rest, a step at a time. Synced without inputs or the lease.';
comment on column feast_run.inputs is
  '{title, day, servings, eat_at, cooks, kitchen, dishes}: what the app built '
  'the plan from (dishes is how many feast_run_dish rows it has).';
comment on column feast_run.fingerprint is
  'feastFingerprint of the inputs: a saved plan with another one is out of date.';
comment on column feast_run.status is
  'queued, recipes, planning, asking (a question waits), ready (planned), '
  'not_quite (the round''s turns used), kept (used as it is), capped (cap_usd '
  'reached), stopped (by a cook, or with error), replaced (a newer run).';
comment on column feast_run.carried_usd is
  'What earlier runs of this feast and fingerprint cost since it was last '
  'planned: Start over keeps the spend. cap_usd counts it.';
comment on column feast_run.cap_usd is
  'The most this feast''s plan may cost before a cook allows more. Set by the '
  'server, never the app.';
comment on column feast_run.question is
  '{tool_use_id, topic, question, options: [{label, description}]} while asking.';
comment on column feast_run.answers is
  '[{tool_use_id, topic, answer, member_id}]: every question answered, in order.';
comment on column feast_run.error is
  '{message, code}: why it stopped, in the words the app shows. Null for a '
  'cook''s stop.';
comment on column feast_run.reminded_at is
  'When the one-hour reminder of a waiting question went out.';
comment on column feast_run.step is
  'Counts the steps committed; each one kicks the next while the run is going.';
comment on column feast_run.lease_until is
  'A worker holds the run''s step until then (420 s); lapsed, the watchdog kicks again.';
comment on column feast_run.attempts is
  'Steps claimed since the run last moved; a third stops it.';

create index feast_run_feast_idx on feast_run (feast_id, created_at);

create table feast_run_dish (
  id              uuid primary key default gen_random_uuid(),
  household_id    uuid not null references household(id),
  run_id          uuid not null references feast_run(id),
  idx             smallint not null
                  constraint feast_run_dish_idx_range check (idx between 0 and 39),
  dish            text not null
                  constraint feast_run_dish_dish_nonblank check (btrim(dish) <> ''),
  title           text not null,
  recipe_id       uuid references recipe(id) on delete set null,
  payload         jsonb not null
                  constraint feast_run_dish_payload_is_object check (jsonb_typeof(payload) = 'object')
                  constraint feast_run_dish_payload_size check (pg_column_size(payload) <= 262144),
  breakdown_key   text
                  constraint feast_run_dish_key_shape check (breakdown_key is null or breakdown_key ~ '^[0-9a-f]{64}$'),
  status          text not null default 'waiting'
                  constraint feast_run_dish_status_known check (status in (
                    'waiting', 'going', 'done', 'done_before', 'failed')),
  took_ms         integer,
  spent_usd       numeric not null default 0,
  error           jsonb,
  lease_until     timestamptz,
  lease_id        uuid,
  attempts        smallint not null default 0,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  deleted_at      timestamptz
);

comment on table feast_run_dish is
  'One dish of a feast_run, gone through by the server: its recipe broken down '
  'or found in feast_breakdown. Synced without payload or the lease.';
comment on column feast_run_dish.payload is
  'The recipe as the breakdown reads it: {dish, recipe_id, servings, recipe, '
  'timers}, the week''s line edits applied, from the app.';
comment on column feast_run_dish.breakdown_key is
  'feast_breakdown.key, computed by the server from payload, never the app.';

create index feast_run_dish_run_idx on feast_run_dish (run_id);

create table feast_run_message (
  run_id      uuid not null references feast_run(id),
  seq         integer not null
              constraint feast_run_message_seq_nonnegative check (seq >= 0),
  role        text not null
              constraint feast_run_message_role_known check (role in ('user', 'assistant')),
  content     jsonb not null,
  usage       jsonb,
  created_at  timestamptz not null default now(),
  primary key (run_id, seq)
);

comment on table feast_run_message is
  'A run''s conversation with the agent, verbatim (thinking signatures '
  'included), stored with its spend before anything acts on it. Server-only: '
  'no client reads it.';

create table feast_run_reply (
  id            uuid primary key default gen_random_uuid(),
  household_id  uuid not null references household(id),
  run_id        uuid not null references feast_run(id),
  kind          text not null
                constraint feast_run_reply_kind_known check (kind in (
                  'answer', 'keep_planning', 'use_as_is', 'stop', 'allow_more', 'try_again')),
  tool_use_id   text,
  round         smallint,
  answer        text
                constraint feast_run_reply_answer_size check (length(answer) <= 2000),
  member_id     uuid references household_member(id),
  device        text
                constraint feast_run_reply_device_size check (length(device) <= 200),
  applied_at    timestamptz,
  created_at    timestamptz not null default now(),
  deleted_at    timestamptz,
  constraint feast_run_reply_answer_whole check (
    (kind = 'answer') = (tool_use_id is not null and answer is not null))
);

comment on table feast_run_reply is
  'What a cook said to a run: an answer, Keep planning, Use it as it is, Stop, '
  'Allow another $5 or Try again. Inserted by a device, never read by one. Its '
  'id is fixed by the run and what it answers, so the first reply up wins.';
comment on column feast_run_reply.applied_at is
  'When the server acted on it, or found nothing to act on.';

create index feast_run_reply_run_idx on feast_run_reply (run_id);

alter table feast_run enable row level security;
alter table feast_run_dish enable row level security;
alter table feast_run_message enable row level security;
alter table feast_run_reply enable row level security;

create policy feast_run_read on feast_run
  for select using (household_id in (select my_home_ids()));
create policy feast_run_write on feast_run
  for insert with check (
    household_id in (select my_home_ids())
    and exists (select 1 from feast f
                 where f.id = feast_id and f.household_id = feast_run.household_id)
    and (requested_by is null or requested_by in (select my_member_ids())));

create policy feast_run_dish_read on feast_run_dish
  for select using (household_id in (select my_home_ids()));
create policy feast_run_dish_write on feast_run_dish
  for insert with check (
    household_id in (select my_home_ids())
    and exists (select 1 from feast_run r
                 where r.id = run_id and r.household_id = feast_run_dish.household_id));

create policy feast_run_reply_write on feast_run_reply
  for insert with check (
    household_id in (select my_home_ids())
    and exists (select 1 from feast_run r
                 where r.id = run_id and r.household_id = feast_run_reply.household_id)
    and (member_id is null or member_id in (select my_member_ids())));

-- A device inserts what it asks, and reads back what the server wrote; it
-- never updates. The server's bookkeeping is not even readable.
grant select (id, household_id, feast_id, fingerprint, inputs, requested_by,
              requested_device, status, round, turns, spent_usd, carried_usd,
              cap_usd, setup, question, answers, best_plan, best_violations,
              error, started_at, planning_started_at, finished_at, asked_at,
              reminded_at, created_at, updated_at, deleted_at)
  on feast_run to authenticated;
grant insert (id, household_id, feast_id, fingerprint, inputs, requested_by,
              requested_device, deleted_at)
  on feast_run to authenticated;
grant select (id, household_id, run_id, idx, dish, title, recipe_id, payload,
              breakdown_key, status, took_ms, spent_usd, error, created_at,
              updated_at, deleted_at)
  on feast_run_dish to authenticated;
grant insert (id, household_id, run_id, idx, dish, title, recipe_id, payload,
              deleted_at)
  on feast_run_dish to authenticated;
grant insert (id, household_id, run_id, kind, tool_use_id, round, answer,
              member_id, device, deleted_at)
  on feast_run_reply to authenticated;
grant all on feast_run, feast_run_dish, feast_run_message, feast_run_reply to service_role;

alter publication powersync add table feast_run, feast_run_dish;

-- --- The kick ----------------------------------------------------------------

create function feast_kick(p_run uuid) returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url text;
  v_secret text;
begin
  update public.feast_run set kicked_at = now() where id = p_run;
  select decrypted_secret into v_url
    from vault.decrypted_secrets where name = 'feast_plan_url';
  select decrypted_secret into v_secret
    from vault.decrypted_secrets where name = 'feast_plan_secret';
  if v_url is null or v_secret is null then
    return;
  end if;
  perform net.http_post(
    url := v_url,
    body := jsonb_build_object('run_id', p_run),
    headers := jsonb_build_object(
      'content-type', 'application/json',
      'x-feast-plan-secret', v_secret),
    timeout_milliseconds := 2000);
end;
$$;

comment on function feast_kick(uuid) is
  'Asks feast-plan for the run''s next step: one pg_net POST, sent when the '
  'calling transaction commits. Notes the time either way.';

create function feast_run_kicked() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_table_name = 'feast_run' then
    perform public.feast_kick(new.id);
  else
    perform public.feast_kick(new.run_id);
  end if;
  return null;
end;
$$;

create trigger feast_run_asked
  after insert on feast_run
  for each row execute function feast_run_kicked();
-- A committed step moves `step`; a kick or a lease alone does not.
create trigger feast_run_moved
  after update of step on feast_run
  for each row
  when (new.step is distinct from old.step
        and new.status in ('queued', 'recipes', 'planning'))
  execute function feast_run_kicked();
create trigger feast_run_dish_added
  after insert on feast_run_dish
  for each row execute function feast_run_kicked();
create trigger feast_run_dish_settled
  after update of status on feast_run_dish
  for each row
  when (new.status is distinct from old.status and new.status <> 'going')
  execute function feast_run_kicked();
create trigger feast_run_replied
  after insert on feast_run_reply
  for each row execute function feast_run_kicked();

-- --- The watchdog --------------------------------------------------------------

create function feast_run_watch() returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_run uuid;
  v_kicked integer := 0;
begin
  -- A question waits until the feast's day has passed everywhere on Earth;
  -- the old builds' under-way marker goes with it.
  with stopped as (
    update public.feast_run r
       set status = 'stopped', question = null, finished_at = now(),
           updated_at = now()
      from public.feast f
      join public.week_plan w on w.id = f.week_plan_id
     where r.feast_id = f.id
       and r.status = 'asking'
       and r.deleted_at is null
       and ((w.week_start_date + f.day_of_week + 2)::timestamp at time zone 'UTC') <= now()
    returning r.feast_id
  )
  update public.feast_plan p
     set planning_member_id = null, planning_device = null,
         planning_started_at = null, updated_at = now()
   where p.feast_id in (select feast_id from stopped)
     and p.planning_member_id is not null;

  for v_run in
    select r.id
      from public.feast_run r
     where r.deleted_at is null
       and (
         -- A step that should be running and is not.
         (r.status in ('queued', 'recipes', 'planning')
          and ((r.lease_until is not null and r.lease_until < now())
               or (r.lease_until is null
                   and (r.kicked_at is null or r.kicked_at < now() - interval '1 minute')))
          and (r.status <> 'queued'
               or (select count(*) from public.feast_run_dish d
                    where d.run_id = r.id and d.deleted_at is null)
                  >= coalesce((r.inputs ->> 'dishes')::int, 0)))
         -- A recipe whose worker died, or whose wait to be tried again is
         -- over.
         or (r.status = 'recipes'
             and exists (select 1 from public.feast_run_dish d
                          where d.run_id = r.id
                            and d.status in ('waiting', 'going')
                            and d.lease_until < now()))
         -- A question an hour old, not yet reminded of.
         or (r.status = 'asking' and r.reminded_at is null
             and r.asked_at < now() - interval '1 hour'
             and (r.lease_until is null or r.lease_until < now())))
  loop
    perform public.feast_kick(v_run);
    v_kicked := v_kicked + 1;
  end loop;
  return v_kicked;
end;
$$;

comment on function feast_run_watch() is
  'Every minute (pg_cron): kicks each run whose step stalled (a lapsed lease, '
  'or a kick a minute old that no worker claimed), each recipe whose worker '
  'died or whose retry is due, each question due its reminder; stops a '
  'question past its feast''s day. Returns how many it kicked.';

revoke execute on function feast_kick(uuid) from public, anon, authenticated;
revoke execute on function feast_run_kicked() from public, anon, authenticated;
revoke execute on function feast_run_watch() from public, anon, authenticated;
grant execute on function feast_kick(uuid) to service_role;
grant execute on function feast_run_watch() to service_role;

select cron.schedule('feast-run-watch', '* * * * *', 'select public.feast_run_watch()');
