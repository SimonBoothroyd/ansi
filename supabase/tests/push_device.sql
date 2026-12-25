-- pgTAP: the devices a push reaches, and a feast's timers rung on them (0070,
-- exec plan 0070 slice 8).
--
-- A device registers through `push_device_register` only, in the home its
-- person lives in; the same token under another sign-in rings no more; it
-- leaves through `push_device_forget`. Members read which devices ring and
-- never a token, and change only their own `rings`. `feast_rings_between`
-- replays a plan's nudges, leaves its ticks out and reads it in the kitchen's
-- zone, as the app's `FeastLive.apply` and `feastTimersDue` do; a ring is
-- claimed once; the kick calls `feast-ring` only with something due and the
-- Vault values set. Cross-household isolation is also in
-- `rls_household_isolation.sql`. Run by `supabase test db`.

begin;
select plan(57);

insert into auth.users (instance_id, id, aud, role, email) values
 ('00000000-0000-0000-0000-000000000000','fe111111-1111-1111-1111-111111111111','authenticated','authenticated','pa@x.com'),
 ('00000000-0000-0000-0000-000000000000','fe222222-2222-2222-2222-222222222222','authenticated','authenticated','pb@x.com'),
 ('00000000-0000-0000-0000-000000000000','fe333333-3333-3333-3333-333333333333','authenticated','authenticated','pc@x.com');
-- House A, where Ada and Jun live; House B, Bo's.
insert into household (id, name) values
 ('feaaaaaa-0000-0000-0000-000000000001','House A'),
 ('febbbbbb-0000-0000-0000-000000000001','House B');
insert into household_member (id, household_id, display_name, auth_user_id) values
 ('feaaaaaa-0000-0000-0000-0000000000e1','feaaaaaa-0000-0000-0000-000000000001','Ada','fe111111-1111-1111-1111-111111111111'),
 ('feaaaaaa-0000-0000-0000-0000000000e2','feaaaaaa-0000-0000-0000-000000000001','Jun','fe333333-3333-3333-3333-333333333333'),
 ('febbbbbb-0000-0000-0000-0000000000e1','febbbbbb-0000-0000-0000-000000000001','Bo','fe222222-2222-2222-2222-222222222222');

-- ---------------------------------------------------------------------------
-- 1 · The shape.
-- ---------------------------------------------------------------------------

select has_table('push_device');
select has_table('feast_ring');
select ok(
  (select count(*) from pg_publication_tables
    where pubname = 'powersync' and tablename = 'push_device') = 1,
  'push_device is in the powersync publication');
select ok(
  (select count(*) from pg_publication_tables
    where pubname = 'powersync' and tablename = 'feast_ring') = 0,
  'feast_ring is not: it is the server''s');
select is(
  (select schedule from cron.job where jobname = 'feast-rings'), '10 seconds',
  'the kitchen is looked at every ten seconds');

-- ---------------------------------------------------------------------------
-- 2 · Registering: an RPC, in the home its person lives in.
-- ---------------------------------------------------------------------------

set local role authenticated;
set local request.jwt.claims = '{"sub":"fe111111-1111-1111-1111-111111111111","role":"authenticated","household_id":"feaaaaaa-0000-0000-0000-000000000001"}';

select throws_ok(
  $$ insert into push_device (id, household_id, member_id, auth_user_id, platform, form, token)
     values (gen_random_uuid(),'feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000e1',
             'fe111111-1111-1111-1111-111111111111','android','phone','t') $$,
  '42501', null, 'a device is never inserted by a client');
select lives_ok(
  $$ select push_device_register('feaaaaaa-0000-0000-0000-0000000000d1','android','phone','fcm-ada',null,'America/New_York') $$,
  'Ada''s phone registers');
select lives_ok(
  $$ select push_device_register('feaaaaaa-0000-0000-0000-0000000000d2','web','tablet','https://push.example/ada',
       '{"p256dh":"BP","auth":"au"}','Not/A_Zone') $$,
  'and her tablet''s browser');
select is(
  (select count(*)::int from push_device where deleted_at is null), 2,
  'she reads both');
select throws_ok(
  $$ select token from push_device $$,
  '42501', null, 'but never a token');
select throws_ok(
  $$ select keys from push_device $$,
  '42501', null, 'nor a subscription''s keys');
select lives_ok(
  $$ update push_device set rings = false, updated_at = now()
      where id = 'feaaaaaa-0000-0000-0000-0000000000d2' $$,
  'she turns Ring on this phone off on the tablet');
select throws_ok(
  $$ update push_device set token = 'stolen' where id = 'feaaaaaa-0000-0000-0000-0000000000d1' $$,
  '42501', null, 'and cannot rewrite a token');
select lives_ok(
  $$ select push_device_register('feaaaaaa-0000-0000-0000-0000000000d2','web','tablet','https://push.example/ada',
       '{"p256dh":"BP","auth":"au"}',null) $$,
  'the tablet registers again on its next launch');

set local request.jwt.claims = '{"sub":"fe333333-3333-3333-3333-333333333333","role":"authenticated","household_id":"feaaaaaa-0000-0000-0000-000000000001"}';
select lives_ok(
  $$ select push_device_register('feaaaaaa-0000-0000-0000-0000000000d3','android','phone','fcm-jun',null,'Europe/London') $$,
  'Jun''s phone registers');
select lives_ok(
  $$ update push_device set rings = false where id = 'feaaaaaa-0000-0000-0000-0000000000d1' $$,
  'Jun''s update of Ada''s phone runs');
select throws_ok(
  $$ select push_device_register('feaaaaaa-0000-0000-0000-0000000000d1','android','phone','fcm-jun',null,null) $$,
  '42501', null, 'but Jun cannot register over Ada''s device');

set local request.jwt.claims = '{"sub":"fe222222-2222-2222-2222-222222222222","role":"authenticated","household_id":"febbbbbb-0000-0000-0000-000000000001"}';
select is((select count(*)::int from push_device), 0, 'Bo, in another household, reads no device');
select lives_ok(
  $$ select push_device_register('febbbbbb-0000-0000-0000-0000000000d1','android','phone','fcm-shared',null,null) $$,
  'Bo signs in on a phone');

reset role;
select is(
  (select rings from push_device where id = 'feaaaaaa-0000-0000-0000-0000000000d1'), true,
  'Jun''s update matched nothing: Ada''s phone still rings');
select is(
  (select rings from push_device where id = 'feaaaaaa-0000-0000-0000-0000000000d2'), false,
  'registering again keeps Ring on this phone as it was');
select is(
  (select (household_id, member_id, time_zone)::text from push_device
    where id = 'feaaaaaa-0000-0000-0000-0000000000d1'),
  '(feaaaaaa-0000-0000-0000-000000000001,feaaaaaa-0000-0000-0000-0000000000e1,America/New_York)',
  'a device rings for the home its person lives in, as that person, in their zone');
select is(
  (select time_zone from push_device where id = 'feaaaaaa-0000-0000-0000-0000000000d2'), null,
  'a zone Postgres does not know is not kept');
select throws_ok(
  $$ insert into push_device (id, household_id, member_id, auth_user_id, platform, form, token)
     values (gen_random_uuid(),'feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000e1',
             'fe111111-1111-1111-1111-111111111111','web','tablet','https://x') $$,
  '23514', null, 'a web device carries its subscription''s keys');

-- The same phone, signed in to Ada after Bo: Bo's row rings no more.
set local role authenticated;
set local request.jwt.claims = '{"sub":"fe111111-1111-1111-1111-111111111111","role":"authenticated","household_id":"feaaaaaa-0000-0000-0000-000000000001"}';
select lives_ok(
  $$ select push_device_register('feaaaaaa-0000-0000-0000-0000000000d4','android','phone','fcm-shared',null,null) $$,
  'Ada signs in on the phone Bo used');
reset role;
select isnt(
  (select deleted_at from push_device where id = 'febbbbbb-0000-0000-0000-0000000000d1'), null,
  'and Bo''s row for that token is gone');

-- ---------------------------------------------------------------------------
-- 3 · Leaving, and who a push reaches.
-- ---------------------------------------------------------------------------

set local role authenticated;
select lives_ok(
  $$ select push_device_forget('feaaaaaa-0000-0000-0000-0000000000d4') $$,
  'signing out forgets the device');
reset role;
select isnt(
  (select deleted_at from push_device where id = 'feaaaaaa-0000-0000-0000-0000000000d4'), null,
  'it is soft-deleted');
select is(
  (select array_agg(token order by token) from push_devices_of('feaaaaaa-0000-0000-0000-000000000001')),
  array['fcm-ada','fcm-jun'],
  'a push to House A reaches Ada''s and Jun''s phones, not the tablet turned off');
update household_member set here = false where id = 'feaaaaaa-0000-0000-0000-0000000000e2';
select is(
  (select array_agg(token) from push_devices_of('feaaaaaa-0000-0000-0000-000000000001')),
  array['fcm-ada'],
  'nor someone who no longer lives there');
update household_member set here = true where id = 'feaaaaaa-0000-0000-0000-0000000000e2';
set local role authenticated;
select throws_ok(
  $$ select * from push_devices_of('feaaaaaa-0000-0000-0000-000000000001') $$,
  '42501', null, 'the list of tokens is the server''s alone');
reset role;

-- ---------------------------------------------------------------------------
-- 4 · A feast's timers, as they end. The kitchen is in New York (Ada's phone
-- saw it last), so 13:00 there on Christmas Day is 18:00 UTC.
-- ---------------------------------------------------------------------------

update push_device set seen_at = now() + interval '1 minute'
 where id = 'feaaaaaa-0000-0000-0000-0000000000d1';
insert into week_plan (id, household_id, week_start_date) values
 ('feaaaaaa-0000-0000-0000-0000000000b1','feaaaaaa-0000-0000-0000-000000000001','2026-12-21');
insert into feast (id, household_id, week_plan_id, day_of_week, meal_slot, name, eat_at) values
 ('feaaaaaa-0000-0000-0000-0000000000f1','feaaaaaa-0000-0000-0000-000000000001',
  'feaaaaaa-0000-0000-0000-0000000000b1',4,'Dinner','Christmas dinner','14:00');
insert into feast_plan (id, household_id, feast_id, plan, setup, fingerprint, planned_at) values
 ('feaaaaaa-0000-0000-0000-0000000000a1','feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1',
  '{"tasks":[
     {"id":"peel","dish":"roast","label":"Peel the potatoes","kind":"hands","start":"11:00","minutes":20},
     {"id":"warm","dish":"roast","label":"Oven on","kind":"passive","start":"12:00","minutes":20,"station":{"oven":"oven-1"}},
     {"id":"roast-in","dish":"nut","label":"Nut roast in the oven","kind":"passive","start":"12:00","minutes":60,"station":{"oven":"oven-1"},"timer":{"key":"t1"}},
     {"id":"rest","dish":"nut","label":"Nut roast rests","kind":"passive","start":"13:00","minutes":10},
     {"id":"carve","dish":"nut","label":"Carve the nut roast","kind":"hands","start":"13:10","minutes":5},
     {"id":"tins","dish":"york","label":"Tins heating","kind":"passive","start":"12:50","minutes":10,"station":{"oven":"oven-1"},"timer":{"key":"t2"}}
   ]}',
  '{"dishes":[{"id":"nut","title":"Nut Roast"},{"id":"york","title":"Yorkshire Puddings"},{"id":"roast","title":"Roasties"}]}',
  repeat('a',64), '2026-12-24 20:00Z');

-- Nobody has started anything: nothing rings but what is due to go in, once,
-- at its time in the kitchen's zone. A job for hands and a rest never do.
select results_eq(
  $$ select task_id, ends_at, kind, does
       from feast_rings_between('2026-12-25 00:00Z', '2026-12-26 00:00Z') order by ends_at, task_id $$,
  $$ values ('roast-in'::text, '2026-12-25 17:00Z'::timestamptz, 'start'::text, 'It’s in'::text),
            ('warm',           '2026-12-25 17:00Z',              'start',       'It’s on'),
            ('tins',           '2026-12-25 17:50Z',              'start',       'It’s in') $$,
  'what nobody has said is in rings as its time comes round');
insert into feast_start (household_id, feast_id, task_id, plan_planned_at, started_at) values
 ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','roast-in','2026-12-24 20:00Z','2026-12-25 17:00Z'),
 ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','tins','2026-12-24 20:00Z','2026-12-25 17:50Z'),
 ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','rest','2026-12-24 20:00Z','2026-12-25 18:00Z'),
 -- A start on an older plan is not read.
 ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','warm','2026-12-20 20:00Z','2026-12-25 17:00Z');
insert into feast_tick (household_id, feast_id, task_id, plan_planned_at, ticked_at) values
 ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','warm','2026-12-24 20:00Z','2026-12-25 17:20Z');

select results_eq(
  $$ select task_id, ends_at, label, dish_title, next_label
       from feast_rings_between('2026-12-25 00:00Z', '2026-12-26 00:00Z') order by ends_at, task_id $$,
  $$ values ('roast-in'::text, '2026-12-25 18:00Z'::timestamptz, 'Nut roast in the oven'::text, 'Nut Roast'::text,          'Nut roast rests'::text),
            ('tins',           '2026-12-25 18:00Z',              'Tins heating',                'Yorkshire Puddings',       null),
            ('rest',           '2026-12-25 18:10Z',              'Nut roast rests',             'Nut Roast',                'Carve the nut roast') $$,
  'what was started rings when it has run its time, a rest with no place among them, with the dish''s next job');

select is(
  (select array_agg(distinct feast_name) from feast_rings_between('2026-12-25 00:00Z', '2026-12-26 00:00Z')),
  array['Christmas dinner'],
  'each ring carries its feast''s name, the line that heads the notification');

insert into feast_nudge (household_id, feast_id, plan_planned_at, minutes, kept, nudged_at) values
 ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','2026-12-24 20:00Z',5,
  '["peel","warm","roast-in","tins","rest"]','2026-12-25 17:30Z'),
 ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','2026-12-24 20:00Z',-2,
  '["peel","warm","roast-in","tins"]','2026-12-25 17:40Z'),
 -- A nudge of an older plan is not read.
 ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','2026-12-20 20:00Z',30,
  '[]','2026-12-25 17:41Z');
insert into feast_tick (household_id, feast_id, task_id, plan_planned_at, ticked_at) values
 ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','tins','2026-12-24 20:00Z','2026-12-25 17:55Z');

select results_eq(
  $$ select task_id, ends_at from feast_rings_between('2026-12-25 00:00Z', '2026-12-26 00:00Z')
      order by ends_at, task_id $$,
  $$ values ('roast-in'::text, '2026-12-25 18:00Z'::timestamptz),
            ('rest',           '2026-12-25 18:10Z') $$,
  'nothing under way is moved by a nudge, a ticked timer rings no more');
select is(
  (select count(*)::int from feast_rings_between('2026-12-25 18:00Z', '2026-12-25 18:10Z')), 1,
  'a window takes what ends after its start and by its end');

-- +1 min twice on the roast (two phones at once both count), and one on an
-- older plan, which is not read.
insert into feast_extension (household_id, feast_id, task_id, plan_planned_at, minutes, extended_at) values
 ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','roast-in','2026-12-24 20:00Z',1,'2026-12-25 18:00Z'),
 ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','roast-in','2026-12-24 20:00Z',1,'2026-12-25 18:00Z'),
 ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','roast-in','2026-12-20 20:00Z',9,'2026-12-25 18:00Z');
select results_eq(
  $$ select task_id, ends_at from feast_rings_between('2026-12-25 00:00Z', '2026-12-26 00:00Z')
      order by ends_at, task_id $$,
  $$ values ('roast-in'::text, '2026-12-25 18:02Z'::timestamptz),
            ('rest',           '2026-12-25 18:10Z') $$,
  'each +1 min on a timer moves its end a minute, the others unmoved');
select is(
  (select next_label from feast_rings_between('2026-12-25 00:00Z', '2026-12-26 00:00Z') where task_id = 'roast-in'),
  'Carve the nut roast',
  'the next job is still read from the lengthened end');

-- A nudge moves when something not started is due; a late start runs its whole
-- time from the tap; an edit says what the task is now, and the last wins.
update feast_start set deleted_at = now() where task_id = 'roast-in' or task_id = 'rest';
update feast_nudge set deleted_at = now();
insert into feast_nudge (household_id, feast_id, plan_planned_at, minutes, kept, nudged_at) values
 ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','2026-12-24 20:00Z',5,
  '["peel"]','2026-12-25 16:55Z');
select results_eq(
  $$ select task_id, ends_at, kind from feast_rings_between('2026-12-25 00:00Z', '2026-12-26 00:00Z') $$,
  $$ values ('roast-in'::text, '2026-12-25 17:05Z'::timestamptz, 'start'::text) $$,
  'what is due to go in moves with the plan');
insert into feast_start (household_id, feast_id, task_id, plan_planned_at, started_at) values
 ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','roast-in','2026-12-24 20:00Z','2026-12-25 17:11:20Z');
select results_eq(
  $$ select task_id, ends_at, kind, does from feast_rings_between('2026-12-25 00:00Z', '2026-12-26 00:00Z') $$,
  $$ values ('roast-in'::text, '2026-12-25 18:13:20Z'::timestamptz, 'timer'::text, 'It’s out'::text) $$,
  'started late, it rings its whole time and its extra minutes after the tap');
insert into feast_edit (household_id, feast_id, plan_planned_at, changes, edited_at) values
 ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','2026-12-24 20:00Z',
  '[{"id":"roast-in","task":{"id":"roast-in","dish":"nut","label":"Nut roast in","kind":"passive","start":"12:00","minutes":40,"station":{"oven":"oven-1"},"timer":{"key":"t1"}}},
    {"id":"mince","task":{"id":"mince","dish":"york","label":"Mince pies in","kind":"passive","start":"13:20","minutes":12,"station":{"oven":"oven-1"},"after":["carve"]}}]',
  '2026-12-25 17:20Z'),
 ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','2026-12-24 20:00Z',
  '[{"id":"roast-in","task":{"id":"roast-in","dish":"nut","label":"Nut roast in","kind":"passive","start":"12:00","minutes":50,"station":{"oven":"oven-1"},"timer":{"key":"t1"}}}]',
  '2026-12-25 17:21Z');
select results_eq(
  $$ select task_id, ends_at, kind from feast_rings_between('2026-12-25 00:00Z', '2026-12-26 00:00Z') order by ends_at $$,
  $$ values ('roast-in'::text, '2026-12-25 18:03:20Z'::timestamptz, 'timer'::text),
            ('mince',          '2026-12-25 18:25Z',                 'start') $$,
  'an edit''s times stand, the last one''s, and a step it added rings');
insert into feast_edit (household_id, feast_id, plan_planned_at, changes, edited_at) values
 ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','2026-12-24 20:00Z',
  '[{"id":"mince","task":null}]','2026-12-25 17:22Z');
select is(
  (select array_agg(task_id) from feast_rings_between('2026-12-25 00:00Z', '2026-12-26 00:00Z')),
  array['roast-in'], 'a step taken out does not');

-- Something heating for what goes in after it rings for both, and its button
-- says the next is in.
insert into feast_edit (household_id, feast_id, plan_planned_at, changes, edited_at) values
 ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','2026-12-24 20:00Z',
  '[{"id":"batter","task":{"id":"batter","dish":"york","label":"Batter in","kind":"passive","start":"13:00","minutes":20,"station":{"oven":"oven-1"},"after":["tins"]}}]',
  '2026-12-25 17:23Z');
update feast_tick set deleted_at = now() where task_id = 'tins';
select results_eq(
  $$ select task_id, ends_at, kind, does, next_label
       from feast_rings_between('2026-12-25 00:00Z', '2026-12-26 00:00Z') where task_id <> 'roast-in' $$,
  $$ values ('tins'::text, '2026-12-25 18:00Z'::timestamptz, 'timer'::text, 'It’s in'::text, 'Batter in'::text) $$,
  'the tins hot is the batter''s own ring');
select throws_ok(
  $$ insert into feast_extension (household_id, feast_id, task_id, plan_planned_at, minutes, extended_at)
     values ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000f1','roast-in','2026-12-24 20:00Z',0,now()) $$,
  '23514', null, 'an extension of no minutes is refused');

update feast_tick set deleted_at = now() where task_id = 'tins';
update feast_plan set planned_at = '2026-12-25 09:00Z';
select is(
  (select count(*)::int from feast_rings_between('2026-12-25 00:00Z', '2026-12-26 00:00Z') where kind = 'start'), 3,
  'a plan made again starts with nothing started, ticked, moved or edited');

-- ---------------------------------------------------------------------------
-- 5 · Rung once: claimed, sent, and taken again only when a send stalled.
-- A feast of today, its one timer just ended (in UTC: Bo's zone is unset).
-- ---------------------------------------------------------------------------

insert into week_plan (id, household_id, week_start_date) values
 ('febbbbbb-0000-0000-0000-0000000000b1','febbbbbb-0000-0000-0000-000000000001',
  ((now() - interval '2 minutes') at time zone 'UTC')::date);
insert into feast (id, household_id, week_plan_id, day_of_week, meal_slot, name, eat_at) values
 ('febbbbbb-0000-0000-0000-0000000000f1','febbbbbb-0000-0000-0000-000000000001',
  'febbbbbb-0000-0000-0000-0000000000b1',0,'Dinner','Supper','20:00');
insert into feast_plan (id, household_id, feast_id, plan, setup, fingerprint, planned_at) values
 ('febbbbbb-0000-0000-0000-0000000000a1','febbbbbb-0000-0000-0000-000000000001','febbbbbb-0000-0000-0000-0000000000f1',
  jsonb_build_object('tasks', jsonb_build_array(jsonb_build_object(
    'id','simmer','dish','stew','label','Stew simmers','kind','passive','minutes',1,
    'start', to_char((now() - interval '2 minutes') at time zone 'UTC', 'HH24:MI'),
    'timer', '{"key":"t"}'::jsonb))),
  '{"dishes":[{"id":"stew","title":"Stew"}]}', repeat('b',64), now());
insert into feast_start (household_id, feast_id, task_id, plan_planned_at, started_at)
select household_id, feast_id, 'simmer', planned_at, now() - interval '65 seconds'
  from feast_plan where id = 'febbbbbb-0000-0000-0000-0000000000a1';
delete from push_device where household_id = 'febbbbbb-0000-0000-0000-000000000001';

select is(
  (select array_agg(task_id) from feast_ring_claim()), array['simmer'],
  'the timer that just ended is claimed');
select is((select count(*)::int from feast_ring_claim()), 0, 'and only once');
update feast_ring set claimed_at = now() - interval '1 minute' where task_id = 'simmer';
select is((select count(*)::int from feast_ring_claim()), 1, 'a claim never sent is taken again after 30 s');
select lives_ok(
  $$ select feast_ring_sent(feast_id, task_id, plan_planned_at, ends_at) from feast_ring where task_id = 'simmer' $$,
  'marked sent');
update feast_ring set claimed_at = now() - interval '1 minute' where task_id = 'simmer';
select is((select count(*)::int from feast_ring_claim()), 0, 'and never rung again');

-- ---------------------------------------------------------------------------
-- 6 · The kick: a call only with something due and the Vault values set.
-- ---------------------------------------------------------------------------

delete from feast_ring;
select is(feast_rings_kick(), false, 'no call without the function''s URL and secret');
select vault.create_secret('http://feast-ring.test/functions/v1/feast-ring', 'feast_ring_url');
select vault.create_secret('ring-secret', 'feast_ring_secret');
select is(feast_rings_kick(), true, 'a call when a timer is due');
select is(
  (select count(*)::int from net.http_request_queue
    where url = 'http://feast-ring.test/functions/v1/feast-ring'
      and headers ->> 'x-ring-secret' = 'ring-secret'),
  1, 'queued for pg_net with the secret');
select lives_ok($$ select * from feast_ring_claim() $$, 'the function claims it');
select is(feast_rings_kick(), false, 'and the next look calls nothing');

set local role authenticated;
select throws_ok($$ select * from feast_ring_claim() $$, '42501', null,
  'a client cannot claim a ring');
select throws_ok($$ select feast_rings_kick() $$, '42501', null,
  'nor kick the function');
reset role;

select * from finish();
rollback;
