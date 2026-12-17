-- 0071_feast_planning_online.sql — a feast's planning is read, started and
-- answered online, through three functions, never by a device's synced copy
-- (exec plan 0072).
--
-- `feast_planning` reads (invoker: RLS and the column grants apply);
-- `feast_plan_start` is the one way a run begins, idempotent per tap and
-- serialised on the feast's row; `feast_plan_reply` sends a cook's word only
-- when it fits the run as it stands. A partial unique index keeps one going
-- run per feast. While one goes, triggers refuse a change to what it plans
-- from (`23514`, constraint `feast_planning_under_way`, which the app drops
-- and names). The feast form saves through `feast_save`, one transaction the
-- server validates, so a refused save is an answer on the form, not a change
-- undone later. `feast_run` joins `supabase_realtime`, its RLS the channel's
-- authorisation. **The previous release** inserted runs, dishes and replies
-- itself: those inserts are refused here (`42501`, a change that did not
-- sync), so a v0.46.0 phone must update before it plans a feast; it reads
-- nothing that changes.

-- --- A device no longer writes a run --------------------------------------------

drop policy feast_run_write on feast_run;
drop policy feast_run_dish_write on feast_run_dish;
drop policy feast_run_reply_write on feast_run_reply;
revoke insert on feast_run, feast_run_dish, feast_run_reply from authenticated;
-- What the server plans from and works on is its own.
revoke select (inputs, setup, best_plan) on feast_run from authenticated;

-- --- One going run per feast ----------------------------------------------------

-- Fails loudly if a feast already has two going runs: nothing is changed to
-- make it pass.
create unique index feast_run_one_going on feast_run (feast_id)
  where deleted_at is null and status in ('queued', 'recipes', 'planning', 'asking');

comment on index feast_run_one_going is
  'At most one going run (queued, recipes, planning, asking) per feast. No '
  'device inserts here: feast_plan_start is the only door.';

-- --- The read -------------------------------------------------------------------

create function feast_run_stopped_by(p_run uuid) returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select rp.member_id
    from public.feast_run_reply rp
    join public.feast_run r on r.id = rp.run_id
   where rp.run_id = p_run and rp.kind = 'stop' and rp.deleted_at is null
     and r.household_id in (select public.my_home_ids())
   order by rp.created_at, rp.id
   limit 1;
$$;

comment on function feast_run_stopped_by(uuid) is
  'Who sent the first Stop planning to a run of the caller''s homes, for '
  'feast_planning: replies are not readable by a client.';

create function feast_planning(p_feast uuid, p_with_plan boolean default false)
returns jsonb
language sql
stable
security invoker
set search_path = public
as $$
  with f as (
    select f.id, f.name, f.eat_at, f.deleted_at,
           w.week_start_date + f.day_of_week as day
      from feast f
      join week_plan w on w.id = f.week_plan_id
     where f.id = p_feast
  ),
  p as (
    select p.*
      from feast_plan p
     where p.feast_id = p_feast and p.deleted_at is null
     order by p.updated_at desc
     limit 1
  ),
  r as (
    select r.id, r.status, r.fingerprint, r.round, r.turns, r.spent_usd,
           r.carried_usd, r.cap_usd, r.question, r.answers, r.best_violations,
           r.error, r.requested_by, r.requested_device, r.started_at,
           r.planning_started_at, r.asked_at, r.finished_at, r.created_at
      from feast_run r
     where r.feast_id = p_feast and r.deleted_at is null
       and r.status <> 'replaced'
     order by r.created_at desc, r.id desc
     limit 1
  )
  select jsonb_build_object(
    'now', now(),
    'feast', (select jsonb_build_object(
                'id', f.id, 'name', f.name, 'day', to_char(f.day, 'YYYY-MM-DD'),
                'eat_at', f.eat_at, 'deleted', f.deleted_at is not null)
                from f),
    'plan', (select jsonb_build_object(
               'fingerprint', p.fingerprint, 'has_plan', p.plan is not null,
               'spent_usd', p.spent_usd, 'clashes', p.clashes,
               'planned_at', p.planned_at, 'planned_by', p.planned_by)
             || case when p_with_plan
                  then jsonb_build_object('plan', p.plan, 'setup', p.setup)
                  else '{}'::jsonb end
               from p),
    'run', (select jsonb_build_object(
              'id', r.id, 'status', r.status, 'fingerprint', r.fingerprint,
              'round', r.round, 'turns', r.turns, 'spent_usd', r.spent_usd,
              'carried_usd', r.carried_usd, 'cap_usd', r.cap_usd,
              'question', r.question, 'answers', r.answers,
              'best_violations', r.best_violations, 'error', r.error,
              'requested_by', r.requested_by,
              'requested_device', r.requested_device,
              'started_at', r.started_at,
              'planning_started_at', r.planning_started_at,
              'asked_at', r.asked_at, 'finished_at', r.finished_at,
              'created_at', r.created_at,
              'has_best_go', r.best_violations is not null,
              'stopped_by', case when r.status = 'stopped' and r.error is null
                              then feast_run_stopped_by(r.id) end,
              'dishes', coalesce(
                (select jsonb_agg(jsonb_build_object(
                          'idx', d.idx, 'title', d.title, 'status', d.status,
                          'took_ms', d.took_ms) order by d.idx)
                   from feast_run_dish d
                  where d.run_id = r.id and d.deleted_at is null),
                '[]'::jsonb))
              from r));
$$;

comment on function feast_planning(uuid, boolean) is
  'A feast''s planning as the server has it: {now, feast, plan, run}, each '
  'null when there is none. run is the newest run not replaced. The kept plan '
  'and its setup only with p_with_plan. Runs as the caller.';

-- --- The start ------------------------------------------------------------------

create function feast_plan_start(
  p_feast uuid,
  p_run uuid,
  p_mode text,
  p_fingerprint text,
  p_inputs jsonb,
  p_dishes jsonb,
  p_replace uuid default null,
  p_device text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_feast record;
  v_going record;
  v_newest record;
  v_member uuid;
  v_n integer;
  v_dish jsonb;
  v_now timestamptz := clock_timestamp();
begin
  if auth.uid() is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;
  if p_mode is null or p_mode not in ('plan', 'plan_again', 'start_over')
     or p_run is null or p_feast is null then
    raise exception 'unreadable: mode' using errcode = '22023';
  end if;
  if p_fingerprint is null or p_fingerprint !~ '^[0-9a-f]{64}$' then
    raise exception 'unreadable: fingerprint' using errcode = '22023';
  end if;
  if jsonb_typeof(p_inputs) is distinct from 'object'
     or pg_column_size(p_inputs) > 65536 then
    raise exception 'unreadable: inputs' using errcode = '22023';
  end if;
  if jsonb_typeof(p_dishes) is distinct from 'array' then
    raise exception 'unreadable: dishes' using errcode = '22023';
  end if;
  v_n := jsonb_array_length(p_dishes);
  if v_n < 1 or v_n > 40 or (p_inputs ->> 'dishes') is distinct from v_n::text then
    raise exception 'unreadable: dishes' using errcode = '22023';
  end if;
  for v_dish in select value from jsonb_array_elements(p_dishes) loop
    if jsonb_typeof(v_dish) is distinct from 'object'
       or jsonb_typeof(v_dish -> 'dish') is distinct from 'string'
       or btrim(v_dish ->> 'dish') = ''
       or jsonb_typeof(v_dish -> 'title') is distinct from 'string'
       or jsonb_typeof(v_dish -> 'payload') is distinct from 'object'
       or pg_column_size(v_dish -> 'payload') > 262144
       or (v_dish ->> 'recipe_id' is not null
           and v_dish ->> 'recipe_id' !~ '^[0-9a-fA-F-]{36}$') then
      raise exception 'unreadable: a dish' using errcode = '22023';
    end if;
  end loop;

  -- One call per feast at a time: a second tap, another phone, a retry.
  select f.id, f.household_id, f.deleted_at,
         w.week_start_date + f.day_of_week as day
    into v_feast
    from public.feast f
    join public.week_plan w on w.id = f.week_plan_id
   where f.id = p_feast
     and f.household_id in (select public.my_home_ids())
     for update of f;
  if not found or v_feast.deleted_at is not null then
    return jsonb_build_object('outcome', 'gone');
  end if;

  -- This tap, retried after a lost answer, finds its own run.
  if exists (select 1 from public.feast_run r where r.id = p_run) then
    if exists (select 1 from public.feast_run r
                where r.id = p_run and r.feast_id = p_feast) then
      return jsonb_build_object('outcome', 'started', 'run_id', p_run);
    end if;
    raise exception 'unreadable: run id' using errcode = '22023';
  end if;

  if ((v_feast.day + 2)::timestamp at time zone 'UTC') <= now() then
    return jsonb_build_object('outcome', 'past');
  end if;

  select r.id into v_going
    from public.feast_run r
   where r.feast_id = p_feast and r.deleted_at is null
     and r.status in ('queued', 'recipes', 'planning', 'asking')
   limit 1;
  select r.id, r.status, r.fingerprint, r.error into v_newest
    from public.feast_run r
   where r.feast_id = p_feast and r.deleted_at is null
     and r.status <> 'replaced'
   order by r.created_at desc, r.id desc
   limit 1;

  if p_mode = 'start_over' then
    if v_going.id is not null then
      if p_replace is distinct from v_going.id then
        return jsonb_build_object('outcome', 'going', 'run_id', v_going.id);
      end if;
      update public.feast_run
         set status = 'replaced', question = null, finished_at = now(),
             updated_at = now()
       where id = v_going.id;
    elsif v_newest.id is not null and p_replace is distinct from v_newest.id then
      -- Someone else started over first: theirs is the answer.
      if v_newest.status in ('ready', 'kept') then
        return jsonb_build_object('outcome', 'planned');
      elsif v_newest.status in ('not_quite', 'capped')
            or (v_newest.status = 'stopped' and v_newest.error is not null) then
        return jsonb_build_object('outcome', 'waiting', 'run_id', v_newest.id);
      end if;
    end if;
  else
    if v_going.id is not null then
      return jsonb_build_object('outcome', 'going', 'run_id', v_going.id);
    end if;
    if exists (select 1 from public.feast_plan p
                where p.feast_id = p_feast and p.deleted_at is null
                  and p.plan is not null
                  and (p_mode = 'plan' or p.fingerprint = p_fingerprint)) then
      return jsonb_build_object('outcome', 'planned');
    end if;
    if v_newest.id is not null and v_newest.fingerprint = p_fingerprint
       and (v_newest.status in ('not_quite', 'capped')
            or (v_newest.status = 'stopped' and v_newest.error is not null)) then
      return jsonb_build_object('outcome', 'waiting', 'run_id', v_newest.id);
    end if;
  end if;

  select m.id into v_member
    from public.household_member m
   where m.auth_user_id = auth.uid() and m.deleted_at is null
   order by (m.household_id = v_feast.household_id) desc, m.created_at
   limit 1;

  insert into public.feast_run (id, household_id, feast_id, fingerprint, inputs,
                                requested_by, requested_device, created_at,
                                updated_at)
  values (p_run, v_feast.household_id, p_feast, p_fingerprint, p_inputs,
          v_member, left(p_device, 200), v_now, v_now);
  insert into public.feast_run_dish (household_id, run_id, idx, dish, title,
                                     recipe_id, payload)
  select v_feast.household_id, p_run, (o.n - 1)::smallint, o.d ->> 'dish',
         o.d ->> 'title',
         (select r.id from public.recipe r
           where r.id = (o.d ->> 'recipe_id')::uuid),
         o.d -> 'payload'
    from jsonb_array_elements(p_dishes) with ordinality as o(d, n);
  return jsonb_build_object('outcome', 'started', 'run_id', p_run);
end;
$$;

comment on function feast_plan_start(uuid, uuid, text, text, jsonb, jsonb, uuid, text) is
  'The one way a feast''s planning starts, idempotent: locks the feast, answers '
  'started (p_run made now or before), going, planned, waiting, past or gone. '
  'plan starts only with no kept plan; plan_again only with none of this '
  'fingerprint; start_over replaces p_replace if it is still the newest.';

-- --- The reply ------------------------------------------------------------------

create function feast_plan_reply(
  p_run uuid,
  p_reply uuid,
  p_kind text,
  p_tool_use_id text default null,
  p_answer text default null,
  p_round integer default null,
  p_device text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_run record;
  v_by text;
  v_said text;
  v_member uuid;
  v_fits boolean;
begin
  if auth.uid() is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;
  if p_reply is null or p_run is null or p_kind is null or p_kind not in (
       'answer', 'keep_planning', 'use_as_is', 'stop', 'allow_more', 'try_again') then
    raise exception 'unreadable: kind' using errcode = '22023';
  end if;
  if p_kind = 'answer' and (p_tool_use_id is null or p_answer is null
                            or btrim(p_answer) = '' or length(p_answer) > 2000) then
    raise exception 'unreadable: answer' using errcode = '22023';
  end if;

  select r.id, r.household_id, r.status, r.round, r.question, r.answers,
         r.best_violations, r.error
    into v_run
    from public.feast_run r
   where r.id = p_run and r.deleted_at is null
     and r.household_id in (select public.my_home_ids())
     for update;
  if not found then
    return jsonb_build_object('outcome', 'moved', 'status', 'gone');
  end if;

  -- This tap, retried after a lost answer.
  if exists (select 1 from public.feast_run_reply rp where rp.id = p_reply) then
    return jsonb_build_object('outcome', 'sent');
  end if;

  if p_kind = 'answer' then
    -- The first answer wins: one kept on the run, or one not yet applied.
    select a ->> 'member_id', a ->> 'answer' into v_by, v_said
      from jsonb_array_elements(v_run.answers) a
     where a ->> 'tool_use_id' = p_tool_use_id
     limit 1;
    if v_said is null then
      select rp.member_id::text, rp.answer into v_by, v_said
        from public.feast_run_reply rp
       where rp.run_id = p_run and rp.kind = 'answer'
         and rp.tool_use_id = p_tool_use_id and rp.deleted_at is null
       order by rp.created_at, rp.id
       limit 1;
    end if;
    if v_said is not null then
      return jsonb_build_object('outcome', 'answered', 'by', v_by, 'answer', v_said);
    end if;
    v_fits := v_run.status = 'asking'
              and v_run.question ->> 'tool_use_id' = p_tool_use_id;
  else
    v_fits := case p_kind
      when 'stop' then v_run.status in ('queued', 'recipes', 'planning', 'asking')
      when 'keep_planning' then v_run.status = 'not_quite'
                                and (p_round is null or p_round = v_run.round)
      when 'use_as_is' then v_run.status in ('not_quite', 'capped')
                            and v_run.best_violations is not null
      when 'allow_more' then v_run.status = 'capped'
      when 'try_again' then v_run.status = 'stopped' and v_run.error is not null
    end;
  end if;
  if not coalesce(v_fits, false) then
    return jsonb_build_object('outcome', 'moved', 'status', v_run.status);
  end if;

  select m.id into v_member
    from public.household_member m
   where m.auth_user_id = auth.uid() and m.deleted_at is null
   order by (m.household_id = v_run.household_id) desc, m.created_at
   limit 1;
  insert into public.feast_run_reply (id, household_id, run_id, kind, tool_use_id,
                                      round, answer, member_id, device)
  values (p_reply, v_run.household_id, p_run, p_kind,
          case when p_kind = 'answer' then p_tool_use_id end,
          case when p_kind = 'keep_planning' then coalesce(p_round, v_run.round) end,
          case when p_kind = 'answer' then p_answer end,
          v_member, left(p_device, 200));
  return jsonb_build_object('outcome', 'sent');
end;
$$;

comment on function feast_plan_reply(uuid, uuid, text, text, text, integer, text) is
  'A cook''s word to a run: sent (queued for its next step), answered (by, '
  'answer: somebody answered that question first) or moved (status: the run '
  'is no longer where the cook saw it; nothing sent). Idempotent per p_reply.';

-- --- The edit guard -------------------------------------------------------------

create function feast_planning_guarded() returns boolean
language sql
stable
set search_path = ''
as $$
  select coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb
                    ->> 'role', '') not in ('', 'service_role');
$$;

comment on function feast_planning_guarded() is
  'True for a write on a person''s behalf (a JWT that is not the service '
  'role''s); the server''s own writers are not guarded.';

create function feast_planning_refuse(p_feasts uuid[]) returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_feast uuid;
begin
  if p_feasts is null or cardinality(p_feasts) = 0 then
    return;
  end if;
  -- Served in turn with feast_plan_start, which holds the row for update.
  perform 1 from public.feast f where f.id = any(p_feasts) order by f.id for share;
  select r.feast_id into v_feast
    from public.feast_run r
   where r.feast_id = any(p_feasts) and r.deleted_at is null
     and r.status in ('queued', 'recipes', 'planning', 'asking')
   limit 1;
  if v_feast is not null then
    raise exception 'Claude is planning this feast'
      using errcode = '23514',
            constraint = 'feast_planning_under_way',
            detail = 'feast_planning_under_way:' || v_feast,
            hint = 'Stop planning first, then change it again.';
  end if;
end;
$$;

comment on function feast_planning_refuse(uuid[]) is
  'Raises 23514 feast_planning_under_way (detail names the feast) when any of '
  'the feasts has a going run.';

create function feast_guard_planning() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.feast_planning_guarded() then
    return coalesce(new, old);
  end if;
  if tg_op = 'INSERT' then
    return new;
  elsif tg_op = 'DELETE' then
    perform public.feast_planning_refuse(array[old.id]);
    return old;
  end if;
  if (new.eat_at, new.cooks, new.eaters, new.guests, new.scale_to_recipe_id,
      new.week_plan_id, new.day_of_week, new.deleted_at)
     is distinct from
     (old.eat_at, old.cooks, old.eaters, old.guests, old.scale_to_recipe_id,
      old.week_plan_id, old.day_of_week, old.deleted_at) then
    perform public.feast_planning_refuse(array[old.id]);
  end if;
  return new;
end;
$$;

create function plan_entry_guard_planning() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.feast_planning_guarded() then
    return coalesce(new, old);
  end if;
  if tg_op = 'INSERT' then
    -- An upsert of a row already there is judged as the update it becomes.
    if new.feast_id is not null
       and not exists (select 1 from public.plan_entry e where e.id = new.id) then
      perform public.feast_planning_refuse(array[new.feast_id]);
    end if;
    return new;
  elsif tg_op = 'DELETE' then
    if old.feast_id is not null then
      perform public.feast_planning_refuse(array[old.feast_id]);
    end if;
    return old;
  end if;
  if new.feast_id is distinct from old.feast_id then
    perform public.feast_planning_refuse(
      array_remove(array[old.feast_id, new.feast_id], null));
  elsif old.feast_id is not null
        and (new.recipe_id, new.deleted_at) is distinct from (old.recipe_id, old.deleted_at) then
    perform public.feast_planning_refuse(array[old.feast_id]);
  end if;
  return new;
end;
$$;

create function household_guard_planning() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.feast_planning_guarded() then
    return coalesce(new, old);
  end if;
  if tg_op = 'UPDATE' and new.kitchen is distinct from old.kitchen then
    perform public.feast_planning_refuse(array(
      select f.id from public.feast f
       where f.household_id = old.id and f.deleted_at is null));
  end if;
  return coalesce(new, old);
end;
$$;

create trigger feast_planning_guard
  before insert or update or delete on feast
  for each row execute function feast_guard_planning();
create trigger plan_entry_planning_guard
  before insert or update or delete on plan_entry
  for each row execute function plan_entry_guard_planning();
create trigger household_planning_guard
  before insert or update or delete on household
  for each row execute function household_guard_planning();

comment on function feast_guard_planning() is
  'While a feast plans: refuses a change to its time, cooks, eaters, guests, '
  'servings, day, or taking it off the Week. Its name and slot stay free.';
comment on function plan_entry_guard_planning() is
  'While a feast plans: refuses a dish added, removed, changed or moved in '
  'or out. Other columns of the row stay free.';
comment on function household_guard_planning() is
  'While any feast of the home plans: refuses a change to its kitchen.';

-- --- The feast form's save ---------------------------------------------------------

create function feast_save(
  p_feast uuid,
  p_household uuid,
  p_week_start date,
  p_day integer,
  p_draft jsonb)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_uuid constant text := '^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$';
  v_feast record;
  v_week uuid;
  v_week_gone timestamptz;
  v_day integer;
  v_household uuid;
  v_now timestamptz := clock_timestamp();
  v_name text;
  v_slot text;
  v_eat text;
  v_eaters jsonb;
  v_dishes jsonb;
  v_guests integer;
  v_cooks integer;
  v_portions integer;
  v_scale uuid;
  v_recipe uuid;
  v_entry uuid;
  v_claimed uuid[] := array[]::uuid[];
  v_saved timestamptz;
begin
  if auth.uid() is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;
  if p_feast is null or jsonb_typeof(p_draft) is distinct from 'object' then
    raise exception 'unreadable: the feast' using errcode = '22023';
  end if;
  v_name := btrim(p_draft ->> 'name');
  v_slot := btrim(p_draft ->> 'meal_slot');
  v_eat := p_draft ->> 'eat_at';
  v_eaters := p_draft -> 'eaters';
  v_dishes := p_draft -> 'dishes';
  if coalesce(v_name, '') = '' or length(v_name) > 200
     or coalesce(v_slot, '') = '' or length(v_slot) > 100
     or coalesce(v_eat, '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
     or coalesce(p_draft ->> 'guests', '') !~ '^[0-9]{1,2}$'
     or coalesce(p_draft ->> 'cooks', '') !~ '^[1-4]$'
     or coalesce(p_draft ->> 'servings', '') !~ '^[1-9][0-9]{0,3}$'
     or coalesce(p_draft ->> 'scale_to_recipe_id', '00000000-0000-0000-0000-000000000000')
          !~ v_uuid
     or jsonb_typeof(v_eaters) is distinct from 'array'
     or jsonb_typeof(v_dishes) is distinct from 'array' then
    raise exception 'unreadable: the feast' using errcode = '22023';
  end if;
  if jsonb_array_length(v_dishes) not between 1 and 40
     or exists (select 1 from jsonb_array_elements(v_eaters) e
                 where jsonb_typeof(e) <> 'string' or e #>> '{}' !~ v_uuid)
     or exists (select 1 from jsonb_array_elements(v_dishes) d
                 where jsonb_typeof(d) <> 'string' or d #>> '{}' !~ v_uuid) then
    raise exception 'unreadable: the feast' using errcode = '22023';
  end if;
  v_guests := (p_draft ->> 'guests')::integer;
  v_cooks := (p_draft ->> 'cooks')::integer;
  v_portions := (p_draft ->> 'servings')::integer;
  v_scale := (p_draft ->> 'scale_to_recipe_id')::uuid;

  select f.household_id, f.week_plan_id, f.day_of_week, f.deleted_at
    into v_feast
    from public.feast f
   where f.id = p_feast
     for update;
  if found then
    if v_feast.deleted_at is not null then
      raise exception 'that feast is gone' using errcode = 'P0002';
    end if;
    v_household := v_feast.household_id;
    v_week := v_feast.week_plan_id;
    v_day := v_feast.day_of_week;
    update public.feast
       set meal_slot = v_slot, name = v_name, eat_at = v_eat, eaters = v_eaters,
           guests = v_guests, cooks = v_cooks, scale_to_recipe_id = v_scale,
           updated_at = v_now
     where id = p_feast;
  else
    if p_household is null or p_week_start is null
       or coalesce(p_day, -1) not between 0 and 6 then
      raise exception 'unreadable: the feast' using errcode = '22023';
    end if;
    if p_household not in (select public.my_home_ids()) then
      raise exception 'not your home' using errcode = '42501';
    end if;
    v_household := p_household;
    v_day := p_day;
    select w.id, w.deleted_at into v_week, v_week_gone
      from public.week_plan w
     where w.household_id = p_household and w.week_start_date = p_week_start;
    if v_week is null then
      insert into public.week_plan (household_id, week_start_date, created_at, updated_at)
      values (p_household, p_week_start, v_now, v_now)
      returning id into v_week;
    elsif v_week_gone is not null then
      update public.week_plan set deleted_at = null, updated_at = v_now where id = v_week;
    end if;
    insert into public.feast (id, household_id, week_plan_id, day_of_week, meal_slot,
                              name, eat_at, eaters, guests, cooks, scale_to_recipe_id,
                              created_at, updated_at)
    values (p_feast, v_household, v_week, v_day, v_slot, v_name, v_eat, v_eaters,
            v_guests, v_cooks, v_scale, v_now, v_now);
  end if;

  -- Each wanted recipe keeps one live meal of the feast (a dish on twice is
  -- two meals); a new one is added at the day's end; the rest are taken off.
  for v_recipe in
    select (d #>> '{}')::uuid
      from jsonb_array_elements(v_dishes) with ordinality as o(d, n)
     order by o.n
  loop
    select e.id into v_entry
      from public.plan_entry e
     where e.feast_id = p_feast and e.deleted_at is null and e.recipe_id = v_recipe
       and e.id <> all(v_claimed)
     order by e.sort_order, e.created_at
     limit 1;
    if v_entry is not null then
      update public.plan_entry
         set meal_slot = v_slot, eaters = v_eaters, portions = v_portions,
             updated_at = v_now
       where id = v_entry;
    else
      insert into public.plan_entry (household_id, week_plan_id, day_of_week, meal_slot,
                                     recipe_id, eaters, portions, feast_id, sort_order,
                                     created_at, updated_at)
      values (v_household, v_week, v_day, v_slot, v_recipe, v_eaters, v_portions, p_feast,
              (select coalesce(max(e.sort_order), -1) + 1
                 from public.plan_entry e
                where e.week_plan_id = v_week and e.day_of_week = v_day),
              v_now, v_now)
      returning id into v_entry;
    end if;
    v_claimed := v_claimed || v_entry;
  end loop;
  update public.plan_entry
     set deleted_at = v_now, updated_at = v_now
   where feast_id = p_feast and deleted_at is null and id <> all(v_claimed);

  select f.updated_at into v_saved from public.feast f where f.id = p_feast;
  return jsonb_build_object('feast_id', p_feast, 'updated_at', v_saved);
end;
$$;

comment on function feast_save(uuid, uuid, date, integer, jsonb) is
  'The feast form''s save: the feast and its dishes in one transaction, as the '
  'caller (RLS and the planning guard apply). Makes the feast on the week of '
  'p_week_start when p_feast is new. Raises 22023 for a draft it cannot read, '
  'P0002 for a feast taken off the Week, 42501 for a home not the caller''s, '
  'and 23514 feast_planning_under_way while Claude plans it.';

-- --- Who may call what ------------------------------------------------------------

revoke execute on function feast_planning(uuid, boolean) from public, anon;
revoke execute on function feast_run_stopped_by(uuid) from public, anon;
revoke execute on function feast_plan_start(uuid, uuid, text, text, jsonb, jsonb, uuid, text)
  from public, anon;
revoke execute on function feast_plan_reply(uuid, uuid, text, text, text, integer, text)
  from public, anon;
revoke execute on function feast_save(uuid, uuid, date, integer, jsonb) from public, anon;
revoke execute on function feast_planning_refuse(uuid[]) from public, anon, authenticated;
revoke execute on function feast_guard_planning() from public, anon, authenticated;
revoke execute on function plan_entry_guard_planning() from public, anon, authenticated;
revoke execute on function household_guard_planning() from public, anon, authenticated;
grant execute on function feast_planning(uuid, boolean) to authenticated, service_role;
grant execute on function feast_run_stopped_by(uuid) to authenticated, service_role;
grant execute on function feast_plan_start(uuid, uuid, text, text, jsonb, jsonb, uuid, text)
  to authenticated, service_role;
grant execute on function feast_plan_reply(uuid, uuid, text, text, text, integer, text)
  to authenticated, service_role;
grant execute on function feast_save(uuid, uuid, date, integer, jsonb) to authenticated;

-- --- The doorbell -------------------------------------------------------------------

-- A change to a run rings its subscribers; the channel's authorisation is
-- the table's own RLS (feast_run_read), with each subscriber's JWT.
do $$
begin
  if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    create publication supabase_realtime;
  end if;
end;
$$;
alter publication supabase_realtime add table feast_run;
