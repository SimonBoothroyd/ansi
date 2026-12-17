-- pgTAP: a feast's planning, read, started and answered online (0071, exec
-- plan 0072).
--
-- The start is idempotent per tap and keeps one going run per feast whatever
-- the phones send; a device cannot insert a run, its dishes or a reply; a
-- reply is sent only when it fits the run; while a run goes the server
-- refuses a change to what it plans from (23514 feast_planning_under_way);
-- the read shows only the caller's homes, never a replaced run and never a
-- column a cook cannot select. Run by `supabase test db`.

begin;
select plan(76);

insert into auth.users (instance_id, id, aud, role, email) values
 ('00000000-0000-0000-0000-000000000000','f0111111-1111-1111-1111-111111111111','authenticated','authenticated','oa@x.com'),
 ('00000000-0000-0000-0000-000000000000','f0222222-2222-2222-2222-222222222222','authenticated','authenticated','ob@x.com'),
 ('00000000-0000-0000-0000-000000000000','f0333333-3333-3333-3333-333333333333','authenticated','authenticated','oc@x.com');
insert into household (id, name) values
 ('f0aaaaaa-0000-0000-0000-000000000001','House A'),
 ('f0bbbbbb-0000-0000-0000-000000000001','House B');
insert into household_member (id, household_id, display_name, auth_user_id) values
 ('f0aaaaaa-0000-0000-0000-0000000000e1','f0aaaaaa-0000-0000-0000-000000000001','Ada','f0111111-1111-1111-1111-111111111111'),
 ('f0aaaaaa-0000-0000-0000-0000000000e2','f0aaaaaa-0000-0000-0000-000000000001','Ben','f0333333-3333-3333-3333-333333333333'),
 ('f0bbbbbb-0000-0000-0000-0000000000e1','f0bbbbbb-0000-0000-0000-000000000001','Bo','f0222222-2222-2222-2222-222222222222');
insert into week_plan (id, household_id, week_start_date) values
 ('f0aaaaaa-0000-0000-0000-0000000000b1','f0aaaaaa-0000-0000-0000-000000000001', current_date),
 ('f0aaaaaa-0000-0000-0000-0000000000b2','f0aaaaaa-0000-0000-0000-000000000001', current_date - 14);
insert into recipe (id, household_id, title) values
 ('f0aaaaaa-0000-0000-0000-0000000000c1','f0aaaaaa-0000-0000-0000-000000000001','Roast potatoes'),
 ('f0aaaaaa-0000-0000-0000-0000000000c2','f0aaaaaa-0000-0000-0000-000000000001','Gravy');
insert into feast (id, household_id, week_plan_id, day_of_week, meal_slot, name, eat_at) values
 ('f0aaaaaa-0000-0000-0000-0000000000f1','f0aaaaaa-0000-0000-0000-000000000001',
  'f0aaaaaa-0000-0000-0000-0000000000b1',3,'Dinner','Christmas dinner','14:00'),
 ('f0aaaaaa-0000-0000-0000-0000000000f2','f0aaaaaa-0000-0000-0000-000000000001',
  'f0aaaaaa-0000-0000-0000-0000000000b2',0,'Dinner','Last week''s lunch','13:00'),
 ('f0aaaaaa-0000-0000-0000-0000000000f3','f0aaaaaa-0000-0000-0000-000000000001',
  'f0aaaaaa-0000-0000-0000-0000000000b1',4,'Lunch','Boxing Day','13:00');
insert into plan_entry (id, household_id, week_plan_id, day_of_week, meal_slot, recipe_id, feast_id) values
 ('f0aaaaaa-0000-0000-0000-0000000000d1','f0aaaaaa-0000-0000-0000-000000000001',
  'f0aaaaaa-0000-0000-0000-0000000000b1',3,'Dinner','f0aaaaaa-0000-0000-0000-0000000000c1',
  'f0aaaaaa-0000-0000-0000-0000000000f1'),
 ('f0aaaaaa-0000-0000-0000-0000000000d2','f0aaaaaa-0000-0000-0000-000000000001',
  'f0aaaaaa-0000-0000-0000-0000000000b1',3,'Dinner','f0aaaaaa-0000-0000-0000-0000000000c2',
  'f0aaaaaa-0000-0000-0000-0000000000f1');

-- A start's arguments, kept as functions so each call reads as one line.
create function pg_temp.dishes() returns jsonb language sql as $$
  select '[{"dish":"potatoes","title":"Roast potatoes","recipe_id":"f0aaaaaa-0000-0000-0000-0000000000c1","payload":{"dish":"potatoes"}},
           {"dish":"gravy","title":"Gravy","recipe_id":null,"payload":{"dish":"gravy"}}]'::jsonb $$;
create function pg_temp.start(p_run text, p_mode text, p_print text default repeat('a', 64),
                              p_replace text default null, p_feast text default 'f0aaaaaa-0000-0000-0000-0000000000f1')
returns jsonb language sql as $$
  select feast_plan_start(p_feast::uuid, p_run::uuid, p_mode, p_print,
                          '{"dishes": 2}'::jsonb, pg_temp.dishes(), p_replace::uuid, 'Ada''s phone') $$;
grant execute on function pg_temp.dishes() to authenticated;
grant execute on function pg_temp.start(text, text, text, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- 1 · The shape.
-- ---------------------------------------------------------------------------

select ok(
  exists (select 1 from pg_publication_tables
           where pubname = 'supabase_realtime' and tablename = 'feast_run'),
  'a run rings its subscribers through Realtime');
select ok(
  not exists (select 1 from pg_publication_tables
               where pubname = 'supabase_realtime'
                 and tablename in ('feast_run_dish', 'feast_run_reply', 'feast_run_message')),
  'nothing else of a run is on the channel');
select ok(not has_table_privilege('authenticated', 'feast_run', 'insert'), 'a device cannot insert a run');
select ok(not has_table_privilege('authenticated', 'feast_run_dish', 'insert'), 'nor a run''s dishes');
select ok(not has_table_privilege('authenticated', 'feast_run_reply', 'insert'), 'nor a reply');
select ok(not has_column_privilege('authenticated', 'feast_run', 'inputs', 'select'),
  'what a run plans from is the server''s');
select ok(not has_column_privilege('authenticated', 'feast_run', 'lease_id', 'select'),
  'and so is its lease');
select ok(has_function_privilege('authenticated', 'feast_planning(uuid, boolean)', 'execute'),
  'a cook reads');
select ok(not has_function_privilege('anon', 'feast_plan_start(uuid, uuid, text, text, jsonb, jsonb, uuid, text)', 'execute'),
  'nobody signed out starts');
select ok(not has_function_privilege('authenticated', 'feast_planning_refuse(uuid[])', 'execute'),
  'the guard is not a door');

-- ---------------------------------------------------------------------------
-- 2 · The start.
-- ---------------------------------------------------------------------------

set local role authenticated;
set local request.jwt.claims = '{"sub":"f0111111-1111-1111-1111-111111111111","role":"authenticated"}';
select throws_ok(
  $$ insert into feast_run (household_id, feast_id, fingerprint, inputs)
     values ('f0aaaaaa-0000-0000-0000-000000000001','f0aaaaaa-0000-0000-0000-0000000000f1', repeat('a', 64), '{}') $$,
  '42501', null, 'a v0.46.0 phone''s insert is refused');
select throws_ok(
  $$ select pg_temp.start('f0aaaaaa-0000-0000-0000-00000000a000', 'replan') $$,
  '22023', null, 'an unknown mode is unreadable');
select throws_ok(
  $$ select feast_plan_start('f0aaaaaa-0000-0000-0000-0000000000f1', gen_random_uuid(), 'plan',
       repeat('a', 64), '{"dishes": 3}', pg_temp.dishes()) $$,
  '22023', null, 'so are inputs that miscount the dishes');
select throws_ok(
  $$ select feast_plan_start('f0aaaaaa-0000-0000-0000-0000000000f1', gen_random_uuid(), 'plan',
       repeat('a', 64), '{"dishes": 0}', '[]') $$,
  '22023', null, 'and a feast of no dishes');

select is(pg_temp.start('f0aaaaaa-0000-0000-0000-00000000a001', 'plan'),
  '{"outcome": "started", "run_id": "f0aaaaaa-0000-0000-0000-00000000a001"}'::jsonb,
  'a Plan tap starts a run');
select is(pg_temp.start('f0aaaaaa-0000-0000-0000-00000000a001', 'plan'),
  '{"outcome": "started", "run_id": "f0aaaaaa-0000-0000-0000-00000000a001"}'::jsonb,
  'the same tap retried finds its own run');
select is(pg_temp.start('f0aaaaaa-0000-0000-0000-00000000a002', 'plan'),
  '{"outcome": "going", "run_id": "f0aaaaaa-0000-0000-0000-00000000a001"}'::jsonb,
  'a second tap is answered with the run going');
set local role authenticated;
set local request.jwt.claims = '{"sub":"f0333333-3333-3333-3333-333333333333","role":"authenticated"}';
select is(pg_temp.start('f0aaaaaa-0000-0000-0000-00000000a003', 'plan_again', repeat('b', 64)),
  '{"outcome": "going", "run_id": "f0aaaaaa-0000-0000-0000-00000000a001"}'::jsonb,
  'and so is another phone''s, whatever it asks');
select is(pg_temp.start('f0aaaaaa-0000-0000-0000-00000000a004', 'start_over', repeat('a', 64),
                        'f0aaaaaa-0000-0000-0000-00000000a999'),
  '{"outcome": "going", "run_id": "f0aaaaaa-0000-0000-0000-00000000a001"}'::jsonb,
  'Start over naming a stale run replaces nothing');
reset role;
set local request.jwt.claims = '';
select is((select count(*)::int from feast_run where feast_id = 'f0aaaaaa-0000-0000-0000-0000000000f1'), 1,
  'four calls, one run');
select is((select count(*)::int from feast_run_dish where run_id = 'f0aaaaaa-0000-0000-0000-00000000a001'), 2,
  'with its dishes, in order');
select is((select requested_by from feast_run where id = 'f0aaaaaa-0000-0000-0000-00000000a001'),
  'f0aaaaaa-0000-0000-0000-0000000000e1'::uuid, 'asked by the caller, found by the server');
select is((select recipe_id from feast_run_dish where run_id = 'f0aaaaaa-0000-0000-0000-00000000a001' and idx = 0),
  'f0aaaaaa-0000-0000-0000-0000000000c1'::uuid, 'each dish keeps its recipe');
select throws_ok(
  $$ insert into feast_run (household_id, feast_id, fingerprint, inputs)
     values ('f0aaaaaa-0000-0000-0000-000000000001','f0aaaaaa-0000-0000-0000-0000000000f1', repeat('c', 64), '{}') $$,
  '23505', null, 'a second going run is impossible, even for the server');

-- Two Start overs naming the same run: one new run.
set local role authenticated;
set local request.jwt.claims = '{"sub":"f0111111-1111-1111-1111-111111111111","role":"authenticated"}';
select is(pg_temp.start('f0aaaaaa-0000-0000-0000-00000000a005', 'start_over', repeat('a', 64),
                        'f0aaaaaa-0000-0000-0000-00000000a001'),
  '{"outcome": "started", "run_id": "f0aaaaaa-0000-0000-0000-00000000a005"}'::jsonb,
  'Start over replaces the run the cook was looking at');
set local role authenticated;
set local request.jwt.claims = '{"sub":"f0333333-3333-3333-3333-333333333333","role":"authenticated"}';
select is(pg_temp.start('f0aaaaaa-0000-0000-0000-00000000a006', 'start_over', repeat('a', 64),
                        'f0aaaaaa-0000-0000-0000-00000000a001'),
  '{"outcome": "going", "run_id": "f0aaaaaa-0000-0000-0000-00000000a005"}'::jsonb,
  'a second Start over of the same run gets the first''s');
reset role;
set local request.jwt.claims = '';
select is((select status from feast_run where id = 'f0aaaaaa-0000-0000-0000-00000000a001'), 'replaced',
  'the run started over is replaced');
select is((select count(*)::int from feast_run
            where feast_id = 'f0aaaaaa-0000-0000-0000-0000000000f1'
              and status in ('queued', 'recipes', 'planning', 'asking')), 1,
  'and one run goes');

-- The run waits on a choice: plan with its fingerprint waits too.
update feast_run set status = 'not_quite', best_violations = '[{"message":"x"}]'
 where id = 'f0aaaaaa-0000-0000-0000-00000000a005';
set local role authenticated;
set local request.jwt.claims = '{"sub":"f0111111-1111-1111-1111-111111111111","role":"authenticated"}';
select is(pg_temp.start('f0aaaaaa-0000-0000-0000-00000000a007', 'plan'),
  '{"outcome": "waiting", "run_id": "f0aaaaaa-0000-0000-0000-00000000a005"}'::jsonb,
  'a run waiting on a choice is the answer');
select is((pg_temp.start('f0aaaaaa-0000-0000-0000-00000000a008', 'plan_again', repeat('b', 64)) ->> 'outcome'),
  'started', 'other inputs plan again');
reset role;
set local request.jwt.claims = '';
update feast_run set status = 'ready', finished_at = now()
 where id = 'f0aaaaaa-0000-0000-0000-00000000a008';
insert into feast_plan (id, household_id, feast_id, plan, setup, fingerprint, spent_usd, planned_at)
values ('f0aaaaaa-0000-0000-0000-0000000000a9','f0aaaaaa-0000-0000-0000-000000000001',
        'f0aaaaaa-0000-0000-0000-0000000000f1','{"tasks":[]}','{"dishes":[]}', repeat('b', 64), 0.57, now());
set local role authenticated;
set local request.jwt.claims = '{"sub":"f0111111-1111-1111-1111-111111111111","role":"authenticated"}';
select is(pg_temp.start('f0aaaaaa-0000-0000-0000-00000000a00a', 'plan', repeat('c', 64)),
  '{"outcome": "planned"}'::jsonb, 'plan never replaces a kept plan');
select is(pg_temp.start('f0aaaaaa-0000-0000-0000-00000000a00b', 'plan_again', repeat('b', 64)),
  '{"outcome": "planned"}'::jsonb, 'plan again finds the plan of the same inputs');
select is(pg_temp.start('f0aaaaaa-0000-0000-0000-00000000a00c', 'plan', repeat('a', 64), null,
                        'f0aaaaaa-0000-0000-0000-0000000000f2'),
  '{"outcome": "past"}'::jsonb, 'a feast whose day has passed is not planned');
set local role authenticated;
set local request.jwt.claims = '{"sub":"f0222222-2222-2222-2222-222222222222","role":"authenticated"}';
select is(pg_temp.start('f0aaaaaa-0000-0000-0000-00000000a00d', 'plan'),
  '{"outcome": "gone"}'::jsonb, 'another household''s feast is gone');

-- ---------------------------------------------------------------------------
-- 3 · The read.
-- ---------------------------------------------------------------------------

set local role authenticated;
set local request.jwt.claims = '{"sub":"f0111111-1111-1111-1111-111111111111","role":"authenticated"}';
select is((feast_planning('f0aaaaaa-0000-0000-0000-0000000000f1') -> 'run' ->> 'id'),
  'f0aaaaaa-0000-0000-0000-00000000a008', 'the read shows the newest run');
select is((feast_planning('f0aaaaaa-0000-0000-0000-0000000000f1') -> 'feast' ->> 'name'),
  'Christmas dinner', 'and the feast');
select is((feast_planning('f0aaaaaa-0000-0000-0000-0000000000f1') -> 'plan' -> 'has_plan'),
  'true'::jsonb, 'and that a plan is kept');
select ok(not (feast_planning('f0aaaaaa-0000-0000-0000-0000000000f1') -> 'plan') ? 'plan',
  'but not the plan itself, unless asked');
select is((feast_planning('f0aaaaaa-0000-0000-0000-0000000000f1', true) -> 'plan' -> 'plan'),
  '{"tasks":[]}'::jsonb, 'which it is with p_with_plan');
select is(jsonb_array_length(feast_planning('f0aaaaaa-0000-0000-0000-0000000000f1') -> 'run' -> 'dishes'), 2,
  'a run reads with its dishes');
select ok(not (feast_planning('f0aaaaaa-0000-0000-0000-0000000000f1') -> 'run') ?| array['inputs', 'lease_id', 'lease_until', 'setup', 'best_plan'],
  'and nothing a cook cannot select');
select ok((feast_planning('f0aaaaaa-0000-0000-0000-0000000000f1') ? 'now'), 'the server''s clock comes with it');
reset role;
set local request.jwt.claims = '';
update feast_run set status = 'replaced' where id = 'f0aaaaaa-0000-0000-0000-00000000a008';
set local role authenticated;
set local request.jwt.claims = '{"sub":"f0111111-1111-1111-1111-111111111111","role":"authenticated"}';
select is((feast_planning('f0aaaaaa-0000-0000-0000-0000000000f1') -> 'run' ->> 'id'),
  'f0aaaaaa-0000-0000-0000-00000000a005', 'never a replaced run');
select is((feast_planning('f0aaaaaa-0000-0000-0000-0000000000f3') -> 'run'), 'null'::jsonb,
  'a feast never planned has no run');
set local role authenticated;
set local request.jwt.claims = '{"sub":"f0222222-2222-2222-2222-222222222222","role":"authenticated"}';
select is((feast_planning('f0aaaaaa-0000-0000-0000-0000000000f1') -> 'feast'), 'null'::jsonb,
  'another household reads no feast');
select is((feast_planning('f0aaaaaa-0000-0000-0000-0000000000f1') -> 'run'), 'null'::jsonb,
  'nor its run');
reset role;
set local request.jwt.claims = '';
update feast_run set status = 'ready' where id = 'f0aaaaaa-0000-0000-0000-00000000a008';

-- ---------------------------------------------------------------------------
-- 4 · The reply.
-- ---------------------------------------------------------------------------

-- Boxing Day asks a question.
insert into feast_run (id, household_id, feast_id, fingerprint, inputs, status, question, asked_at)
values ('f0aaaaaa-0000-0000-0000-00000000b001','f0aaaaaa-0000-0000-0000-000000000001',
        'f0aaaaaa-0000-0000-0000-0000000000f3', repeat('d', 64), '{"dishes": 1}', 'asking',
        '{"tool_use_id":"tu-1","topic":"oven","question":"Which?","options":[]}', now());
set local role authenticated;
set local request.jwt.claims = '{"sub":"f0111111-1111-1111-1111-111111111111","role":"authenticated"}';
select is(feast_plan_reply('f0aaaaaa-0000-0000-0000-00000000b001', 'f0aaaaaa-0000-0000-0000-00000000c001',
                           'answer', 'tu-1', 'All at 200°'),
  '{"outcome": "sent"}'::jsonb, 'an answer to the question asked is sent');
select is(feast_plan_reply('f0aaaaaa-0000-0000-0000-00000000b001', 'f0aaaaaa-0000-0000-0000-00000000c001',
                           'answer', 'tu-1', 'All at 200°'),
  '{"outcome": "sent"}'::jsonb, 'the same reply retried gets the same answer');
set local role authenticated;
set local request.jwt.claims = '{"sub":"f0333333-3333-3333-3333-333333333333","role":"authenticated"}';
select is(feast_plan_reply('f0aaaaaa-0000-0000-0000-00000000b001', 'f0aaaaaa-0000-0000-0000-00000000c002',
                           'answer', 'tu-1', 'One after another'),
  '{"outcome": "answered", "by": "f0aaaaaa-0000-0000-0000-0000000000e1", "answer": "All at 200°"}'::jsonb,
  'an answer after another''s is told who answered first');
select is(feast_plan_reply('f0aaaaaa-0000-0000-0000-00000000b001', 'f0aaaaaa-0000-0000-0000-00000000c003',
                           'answer', 'tu-9', 'Yes'),
  '{"outcome": "moved", "status": "asking"}'::jsonb, 'an answer to another question is not sent');
select is(feast_plan_reply('f0aaaaaa-0000-0000-0000-00000000b001', 'f0aaaaaa-0000-0000-0000-00000000c004',
                           'allow_more'),
  '{"outcome": "moved", "status": "asking"}'::jsonb, 'nor a word that does not fit the run');
select is(feast_plan_reply('f0aaaaaa-0000-0000-0000-00000000b001', 'f0aaaaaa-0000-0000-0000-00000000c005',
                           'stop'),
  '{"outcome": "sent"}'::jsonb, 'Stop planning is sent while it goes');
select throws_ok(
  $$ select feast_plan_reply('f0aaaaaa-0000-0000-0000-00000000b001', gen_random_uuid(), 'answer', 'tu-1', '  ') $$,
  '22023', null, 'an empty answer is unreadable');
reset role;
set local request.jwt.claims = '';
select is((select count(*)::int from feast_run_reply where run_id = 'f0aaaaaa-0000-0000-0000-00000000b001'), 2,
  'only what fitted was queued');
select is((select member_id from feast_run_reply where id = 'f0aaaaaa-0000-0000-0000-00000000c005'),
  'f0aaaaaa-0000-0000-0000-0000000000e2'::uuid, 'each in its sender''s name');
-- The answer applied, then a stop: the answers say who, the read who stopped.
update feast_run set status = 'stopped', question = null, finished_at = now(),
                     answers = '[{"tool_use_id":"tu-1","topic":"oven","answer":"All at 200°","member_id":"f0aaaaaa-0000-0000-0000-0000000000e1"}]'
 where id = 'f0aaaaaa-0000-0000-0000-00000000b001';
set local role authenticated;
set local request.jwt.claims = '{"sub":"f0111111-1111-1111-1111-111111111111","role":"authenticated"}';
select is(feast_plan_reply('f0aaaaaa-0000-0000-0000-00000000b001', 'f0aaaaaa-0000-0000-0000-00000000c006',
                           'answer', 'tu-1', 'Again'),
  '{"outcome": "answered", "by": "f0aaaaaa-0000-0000-0000-0000000000e1", "answer": "All at 200°"}'::jsonb,
  'an answer kept on the run is the first');
select is(feast_plan_reply('f0aaaaaa-0000-0000-0000-00000000b001', 'f0aaaaaa-0000-0000-0000-00000000c007',
                           'stop'),
  '{"outcome": "moved", "status": "stopped"}'::jsonb, 'a stopped run is not stopped again');
select is((feast_planning('f0aaaaaa-0000-0000-0000-0000000000f3') -> 'run' ->> 'stopped_by'),
  'f0aaaaaa-0000-0000-0000-0000000000e2', 'the read says who stopped it');
set local role authenticated;
set local request.jwt.claims = '{"sub":"f0222222-2222-2222-2222-222222222222","role":"authenticated"}';
select is(feast_plan_reply('f0aaaaaa-0000-0000-0000-00000000b001', gen_random_uuid(), 'try_again'),
  '{"outcome": "moved", "status": "gone"}'::jsonb, 'another household cannot reply');

-- ---------------------------------------------------------------------------
-- 5 · The edit guard: Christmas dinner's run a005 waits on a choice; one goes.
-- ---------------------------------------------------------------------------

reset role;
set local request.jwt.claims = '';
update feast_run set status = 'planning' where id = 'f0aaaaaa-0000-0000-0000-00000000a005';
set local role authenticated;
set local request.jwt.claims = '{"sub":"f0111111-1111-1111-1111-111111111111","role":"authenticated"}';
select throws_ok($$ update feast set eat_at = '13:00' where id = 'f0aaaaaa-0000-0000-0000-0000000000f1' $$,
  '23514', 'Claude is planning this feast', 'the time is refused while it plans');
select throws_ok($$ update feast set cooks = 3, guests = 2 where id = 'f0aaaaaa-0000-0000-0000-0000000000f1' $$,
  '23514', null, 'so are the cooks and the guests');
select throws_ok($$ update feast set eaters = '["x"]' where id = 'f0aaaaaa-0000-0000-0000-0000000000f1' $$,
  '23514', null, 'and who eats');
select throws_ok($$ update feast set scale_to_recipe_id = 'f0aaaaaa-0000-0000-0000-0000000000c2' where id = 'f0aaaaaa-0000-0000-0000-0000000000f1' $$,
  '23514', null, 'and the servings');
select throws_ok($$ update feast set day_of_week = 5 where id = 'f0aaaaaa-0000-0000-0000-0000000000f1' $$,
  '23514', null, 'and the day');
select throws_ok($$ update feast set deleted_at = now() where id = 'f0aaaaaa-0000-0000-0000-0000000000f1' $$,
  '23514', null, 'and taking it off the Week');
select lives_ok($$ update feast set name = 'Christmas lunch', meal_slot = 'Lunch', updated_at = now()
                   where id = 'f0aaaaaa-0000-0000-0000-0000000000f1' $$,
  'the name and the slot stay free');
select lives_ok($$ insert into feast (id, household_id, week_plan_id, day_of_week, meal_slot, name, eat_at, cooks)
                   values ('f0aaaaaa-0000-0000-0000-0000000000f1','f0aaaaaa-0000-0000-0000-000000000001',
                           'f0aaaaaa-0000-0000-0000-0000000000b1',3,'Lunch','Christmas lunch','14:00', 1)
                   on conflict (id) do update set name = excluded.name $$,
  'an upload that changes nothing guarded passes');
select throws_ok($$ insert into plan_entry (household_id, week_plan_id, day_of_week, meal_slot, recipe_id, feast_id)
                    values ('f0aaaaaa-0000-0000-0000-000000000001','f0aaaaaa-0000-0000-0000-0000000000b1',3,'Dinner',
                            'f0aaaaaa-0000-0000-0000-0000000000c2','f0aaaaaa-0000-0000-0000-0000000000f1') $$,
  '23514', null, 'a dish added is refused');
select throws_ok($$ update plan_entry set recipe_id = 'f0aaaaaa-0000-0000-0000-0000000000c2'
                    where id = 'f0aaaaaa-0000-0000-0000-0000000000d1' $$,
  '23514', null, 'so is a dish changed');
select throws_ok($$ update plan_entry set deleted_at = now() where id = 'f0aaaaaa-0000-0000-0000-0000000000d1' $$,
  '23514', null, 'or removed');
select throws_ok($$ update plan_entry set feast_id = null where id = 'f0aaaaaa-0000-0000-0000-0000000000d1' $$,
  '23514', null, 'or moved out');
select lives_ok($$ update plan_entry set portions = 6, updated_at = now() where id = 'f0aaaaaa-0000-0000-0000-0000000000d1' $$,
  'anything else on a dish''s row stays free');
select throws_ok($$ update household set kitchen = '{"ovens":[]}' where id = 'f0aaaaaa-0000-0000-0000-000000000001' $$,
  '23514', null, 'the home''s kitchen is refused while any feast of it plans');
reset role;
set local request.jwt.claims = '';
select lives_ok($$ update feast set eat_at = '12:00' where id = 'f0aaaaaa-0000-0000-0000-0000000000f1' $$,
  'the server''s own writers are not guarded');
update feast_run set status = 'stopped', finished_at = now() where id = 'f0aaaaaa-0000-0000-0000-00000000a005';
set local role authenticated;
set local request.jwt.claims = '{"sub":"f0111111-1111-1111-1111-111111111111","role":"authenticated"}';
select lives_ok($$ update feast set eat_at = '13:30', cooks = 2, deleted_at = null where id = 'f0aaaaaa-0000-0000-0000-0000000000f1' $$,
  'every column is free once the run has ended');
select lives_ok($$ update household set kitchen = '{"ovens":[{"shelves":2,"sheets":1}],"rings":{"small":0,"medium":4,"large":0}}'
                   where id = 'f0aaaaaa-0000-0000-0000-000000000001' $$,
  'and the kitchen');

select * from finish();
rollback;
