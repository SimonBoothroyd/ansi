-- pgTAP: a feast planned on the server (0069, exec plan 0070 slice 9).
--
-- A phone inserts a run, its dishes and its replies, and reads back what the
-- server wrote; it never updates, never reads the conversation, and never
-- sees the server's leases. Each committed change that wants a step queues
-- one pg_net POST to `feast-plan` with the Vault's secret, and the watchdog
-- kicks exactly the runs that stalled. Cross-household isolation is also in
-- `rls_household_isolation.sql`. Run by `supabase test db`.

begin;
select plan(40);

insert into auth.users (instance_id, id, aud, role, email) values
 ('00000000-0000-0000-0000-000000000000','fe111111-1111-1111-1111-111111111111','authenticated','authenticated','ra@x.com'),
 ('00000000-0000-0000-0000-000000000000','fe222222-2222-2222-2222-222222222222','authenticated','authenticated','rb@x.com');
insert into household (id, name) values
 ('feaaaaaa-0000-0000-0000-000000000001','House A'),
 ('febbbbbb-0000-0000-0000-000000000001','House B');
insert into household_member (id, household_id, display_name, auth_user_id) values
 ('feaaaaaa-0000-0000-0000-0000000000e1','feaaaaaa-0000-0000-0000-000000000001','Ada','fe111111-1111-1111-1111-111111111111'),
 ('febbbbbb-0000-0000-0000-0000000000e1','febbbbbb-0000-0000-0000-000000000001','Bo','fe222222-2222-2222-2222-222222222222');
insert into week_plan (id, household_id, week_start_date) values
 ('feaaaaaa-0000-0000-0000-0000000000b1','feaaaaaa-0000-0000-0000-000000000001', current_date),
 ('feaaaaaa-0000-0000-0000-0000000000b2','feaaaaaa-0000-0000-0000-000000000001', current_date - 14);
insert into feast (id, household_id, week_plan_id, day_of_week, meal_slot, name, eat_at) values
 ('feaaaaaa-0000-0000-0000-0000000000f1','feaaaaaa-0000-0000-0000-000000000001',
  'feaaaaaa-0000-0000-0000-0000000000b1',3,'Dinner','Christmas dinner','14:00'),
 ('feaaaaaa-0000-0000-0000-0000000000f2','feaaaaaa-0000-0000-0000-000000000001',
  'feaaaaaa-0000-0000-0000-0000000000b2',0,'Dinner','Last week''s lunch','13:00');

-- Where the kicks go: set for this test, rolled back with it.
select vault.create_secret('http://127.0.0.1:9/functions/v1/feast-plan', 'feast_plan_url');
select vault.create_secret('t3st-secret', 'feast_plan_secret');

create temp table kicks_before as select count(*)::int as n from net.http_request_queue;
create function pg_temp.kicks() returns int language sql as
  $$ select (select count(*)::int from net.http_request_queue) - (select n from kicks_before) $$;

-- ---------------------------------------------------------------------------
-- 1 · The shape.
-- ---------------------------------------------------------------------------

select has_table('feast_run');
select has_table('feast_run_dish');
select has_table('feast_run_message');
select has_table('feast_run_reply');
select ok(
  (select count(*) from pg_publication_tables
    where pubname = 'powersync' and tablename in ('feast_run', 'feast_run_dish')) = 2,
  'runs and their dishes sync');
select ok(
  (select count(*) from pg_publication_tables
    where pubname = 'powersync' and tablename in ('feast_run_message', 'feast_run_reply')) = 0,
  'the conversation and the replies stay on the server');
select ok(not has_function_privilege('authenticated', 'feast_kick(uuid)', 'execute'),
  'a phone cannot kick a run itself');
select ok(not has_function_privilege('authenticated', 'feast_run_watch()', 'execute'),
  'nor run the watchdog');
select ok(
  exists (select 1 from cron.job where jobname = 'feast-run-watch' and schedule = '* * * * *'),
  'the watchdog runs every minute');

-- ---------------------------------------------------------------------------
-- 2 · A phone asks, and reads back.
-- ---------------------------------------------------------------------------

set local role authenticated;
set local request.jwt.claims = '{"sub":"fe111111-1111-1111-1111-111111111111","role":"authenticated","household_id":"feaaaaaa-0000-0000-0000-000000000001"}';

select lives_ok(
  $$ insert into feast_run (id, household_id, feast_id, fingerprint, inputs, requested_by, requested_device)
     values ('feaaaaaa-0000-0000-0000-0000000000a1','feaaaaaa-0000-0000-0000-000000000001',
             'feaaaaaa-0000-0000-0000-0000000000f1', repeat('a', 64), '{"dishes": 2}',
             'feaaaaaa-0000-0000-0000-0000000000e1', 'Ada''s phone') $$,
  'a phone asks for a plan');
insert into feast_run (id, household_id, feast_id, fingerprint, inputs)
values ('feaaaaaa-0000-0000-0000-0000000000a1','feaaaaaa-0000-0000-0000-000000000001',
        'feaaaaaa-0000-0000-0000-0000000000f1', repeat('a', 64), '{"dishes": 2}')
on conflict (id) do nothing;
select is((select count(*)::int from feast_run), 1, 'the same run uploaded twice is one row');
select lives_ok(
  $$ insert into feast_run_dish (id, household_id, run_id, idx, dish, title, payload)
     values ('feaaaaaa-0000-0000-0000-0000000000d1','feaaaaaa-0000-0000-0000-000000000001',
             'feaaaaaa-0000-0000-0000-0000000000a1', 0, 'potatoes', 'Roast potatoes', '{"dish":"potatoes"}'),
            ('feaaaaaa-0000-0000-0000-0000000000d2','feaaaaaa-0000-0000-0000-000000000001',
             'feaaaaaa-0000-0000-0000-0000000000a1', 1, 'gravy', 'Gravy', '{"dish":"gravy"}') $$,
  'and its dishes');
reset role;
select is(pg_temp.kicks(), 3, 'the run and each dish queue one kick');
set local role authenticated;
select is(
  (select status from feast_run where id = 'feaaaaaa-0000-0000-0000-0000000000a1'),
  'queued', 'it reads back queued');
select throws_ok(
  $$ update feast_run set status = 'ready' where id = 'feaaaaaa-0000-0000-0000-0000000000a1' $$,
  '42501', null, 'a phone cannot move a run');
select throws_ok(
  $$ insert into feast_run (household_id, feast_id, fingerprint, inputs, cap_usd)
     values ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1',
             repeat('a', 64), '{}', 500) $$,
  '42501', null, 'nor set its own cap');
select throws_ok(
  $$ insert into feast_run (household_id, feast_id, fingerprint, inputs, requested_by)
     values ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1',
             repeat('a', 64), '{}', 'febbbbbb-0000-0000-0000-0000000000e1') $$,
  '42501', null, 'nor ask in another member''s name');
select throws_ok(
  $$ select lease_id from feast_run $$,
  '42501', null, 'the server''s leases are not a phone''s to read');
select throws_ok(
  $$ select content from feast_run_message $$,
  '42501', null, 'nor is the conversation');
select throws_ok(
  $$ update feast_run_dish set status = 'done' $$,
  '42501', null, 'nor a dish''s progress to write');

-- A reply: inserted once, never read or changed.
select lives_ok(
  $$ insert into feast_run_reply (id, household_id, run_id, kind, tool_use_id, answer, member_id, device)
     values ('feaaaaaa-0000-0000-0000-0000000000c1','feaaaaaa-0000-0000-0000-000000000001',
             'feaaaaaa-0000-0000-0000-0000000000a1','answer','tu-1','All at 200°',
             'feaaaaaa-0000-0000-0000-0000000000e1','Ada''s phone') $$,
  'an answer is sent');
select throws_ok(
  $$ insert into feast_run_reply (id, household_id, run_id, kind, tool_use_id, answer)
     values ('feaaaaaa-0000-0000-0000-0000000000c1','feaaaaaa-0000-0000-0000-000000000001',
             'feaaaaaa-0000-0000-0000-0000000000a1','answer','tu-1','All at 200°') $$,
  '23505', null, 'the same reply again is a duplicate, which the app takes as sent');
select throws_ok(
  $$ insert into feast_run_reply (household_id, run_id, kind)
     values ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000a1','answer') $$,
  '23514', null, 'an answer names its question and says something');
select throws_ok(
  $$ insert into feast_run_reply (household_id, run_id, kind, tool_use_id, answer)
     values ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000a1','stop','tu-1','Yes') $$,
  '23514', null, 'a stop answers nothing');
select throws_ok(
  $$ select applied_at from feast_run_reply $$,
  '42501', null, 'a reply is not read back');
reset role;
select is(pg_temp.kicks(), 4, 'the reply queued one kick');
set local role authenticated;

-- House B sees none of it, and cannot write to it.
set local request.jwt.claims = '{"sub":"fe222222-2222-2222-2222-222222222222","role":"authenticated","household_id":"febbbbbb-0000-0000-0000-000000000001"}';
select is((select count(*)::int from feast_run), 0, 'another household sees no run');
select is((select count(*)::int from feast_run_dish), 0, 'nor its dishes');
select throws_ok(
  $$ insert into feast_run_reply (household_id, run_id, kind)
     values ('febbbbbb-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000a1','stop') $$,
  '42501', null, 'nor stops it');
select throws_ok(
  $$ insert into feast_run (household_id, feast_id, fingerprint, inputs)
     values ('febbbbbb-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1', repeat('a', 64), '{}') $$,
  '42501', null, 'nor plans another household''s feast');
reset role;

-- ---------------------------------------------------------------------------
-- 3 · The kick: one POST, with the secret, per step that wants one.
-- ---------------------------------------------------------------------------

select is(
  (select headers ->> 'x-feast-plan-secret' from net.http_request_queue order by id desc limit 1),
  't3st-secret', 'a kick carries the Vault''s secret');
select is(
  (select convert_from(body, 'utf8')::jsonb from net.http_request_queue order by id desc limit 1),
  '{"run_id": "feaaaaaa-0000-0000-0000-0000000000a1"}'::jsonb, 'and names the run');

create temp table k as select pg_temp.kicks() as n;
update feast_run set lease_until = now() + interval '7 minutes',
                     lease_id = gen_random_uuid()
 where id = 'feaaaaaa-0000-0000-0000-0000000000a1';
select is(pg_temp.kicks(), (select n from k), 'a lease alone queues nothing');
update feast_run set step = step + 1, status = 'recipes', lease_id = null, lease_until = null
 where id = 'feaaaaaa-0000-0000-0000-0000000000a1';
select is(pg_temp.kicks(), (select n from k) + 1, 'a committed step queues the next');
update feast_run_dish set status = 'going' where id = 'feaaaaaa-0000-0000-0000-0000000000d1';
select is(pg_temp.kicks(), (select n from k) + 1, 'a recipe taken queues nothing');
update feast_run_dish set status = 'done' where id = 'feaaaaaa-0000-0000-0000-0000000000d1';
select is(pg_temp.kicks(), (select n from k) + 2, 'a recipe done queues a kick');

-- ---------------------------------------------------------------------------
-- 4 · The watchdog.
-- ---------------------------------------------------------------------------

-- A question asked of a feast whose day has passed, and one that is due its
-- reminder; a stalled step; a fresh one.
insert into feast_run (id, household_id, feast_id, fingerprint, inputs, status, asked_at, question)
values ('feaaaaaa-0000-0000-0000-0000000000a2','feaaaaaa-0000-0000-0000-000000000001',
        'feaaaaaa-0000-0000-0000-0000000000f2', repeat('b', 64), '{"dishes": 1}', 'asking',
        now() - interval '2 hours', '{"tool_use_id": "tu-1"}');
update feast_run set status = 'asking', asked_at = now() - interval '61 minutes',
                     question = '{"tool_use_id": "tu-1"}', kicked_at = now()
 where id = 'feaaaaaa-0000-0000-0000-0000000000a1';
drop table k;
create temp table k as select pg_temp.kicks() as n;
select is(public.feast_run_watch(), 1, 'the watchdog kicks the question due its reminder');
select is(
  (select status from feast_run where id = 'feaaaaaa-0000-0000-0000-0000000000a2'),
  'stopped', 'and stops the question whose feast''s day has passed');
update feast_run set status = 'planning', reminded_at = now(), lease_until = now() - interval '1 second'
 where id = 'feaaaaaa-0000-0000-0000-0000000000a1';
select is(public.feast_run_watch(), 1, 'and a step whose lease lapsed');
update feast_run set lease_until = null, kicked_at = now()
 where id = 'feaaaaaa-0000-0000-0000-0000000000a1';
select is(public.feast_run_watch(), 0, 'but not one kicked a moment ago');

select * from finish();
rollback;
