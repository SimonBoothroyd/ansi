-- pgTAP: a feast being cooked: its ticks and its nudges (0068), its starts
-- and its edits (0072, exec plan 0070).
--
-- Each is a small row of its own, never merged into `feast_plan`, so two
-- phones and the tablet never overwrite each other. A tick's id is derived
-- from the feast and the task, so a second upload of one id is an update, and
-- an undo is a soft delete. A nudge is a row per nudge with the minutes it
-- slid and the tasks it kept. Any home of the household reads and writes them,
-- another household neither. Cross-household isolation is also in
-- `rls_household_isolation.sql`. Run by `supabase test db`.

begin;
select plan(33);

insert into auth.users (instance_id, id, aud, role, email) values
 ('00000000-0000-0000-0000-000000000000','fd111111-1111-1111-1111-111111111111','authenticated','authenticated','la@x.com'),
 ('00000000-0000-0000-0000-000000000000','fd222222-2222-2222-2222-222222222222','authenticated','authenticated','lb@x.com');
-- House A and its second home, Annex (one household); House B, another.
insert into household (id, name) values
 ('fdaaaaaa-0000-0000-0000-000000000001','House A'),
 ('fdbbbbbb-0000-0000-0000-000000000001','House B');
insert into household (id, name, cookbook_id) values
 ('fdaaaaaa-0000-0000-0000-0000000000a2','Annex','fdaaaaaa-0000-0000-0000-000000000001');
insert into household_member (id, household_id, display_name, auth_user_id) values
 ('fdaaaaaa-0000-0000-0000-0000000000e1','fdaaaaaa-0000-0000-0000-0000000000a2','Ann','fd111111-1111-1111-1111-111111111111'),
 ('fdbbbbbb-0000-0000-0000-0000000000e1','fdbbbbbb-0000-0000-0000-000000000001','Bo','fd222222-2222-2222-2222-222222222222');
insert into week_plan (id, household_id, week_start_date) values
 ('fdaaaaaa-0000-0000-0000-0000000000b1','fdaaaaaa-0000-0000-0000-000000000001','2026-12-21');
insert into feast (id, household_id, week_plan_id, day_of_week, meal_slot, name, eat_at) values
 ('fdaaaaaa-0000-0000-0000-0000000000f1','fdaaaaaa-0000-0000-0000-000000000001',
  'fdaaaaaa-0000-0000-0000-0000000000b1',4,'Dinner','Christmas dinner','14:00');

-- ---------------------------------------------------------------------------
-- 1 · The shape.
-- ---------------------------------------------------------------------------

select has_table('feast_tick');
select has_table('feast_nudge');
select fk_ok('feast_tick', 'feast_id', 'feast', 'id', 'a tick belongs to a feast');
select fk_ok('feast_nudge', 'feast_id', 'feast', 'id', 'a nudge belongs to a feast');
select col_type_is('feast_nudge', 'kept', 'jsonb', 'the tasks a nudge kept are jsonb');
select col_type_is('feast_nudge', 'minutes', 'smallint', 'a nudge is whole minutes');
select ok(
  (select count(*) from pg_publication_tables
    where pubname = 'powersync' and tablename in ('feast_tick', 'feast_nudge')) = 2,
  'both are in the powersync publication');

-- ---------------------------------------------------------------------------
-- 2 · A tick: one row per feast and task, undone softly.
-- ---------------------------------------------------------------------------

select lives_ok(
  $$ insert into feast_tick (id, household_id, feast_id, task_id, plan_planned_at, ticked_at)
     values ('fdaaaaaa-0000-0000-0000-0000000000c1','fdaaaaaa-0000-0000-0000-000000000001',
             'fdaaaaaa-0000-0000-0000-0000000000f1','parsnips-peel','2026-12-24 20:00Z','2026-12-25 11:29Z') $$,
  'a job ticked off');
insert into feast_tick (id, household_id, feast_id, task_id, plan_planned_at, ticked_at)
values ('fdaaaaaa-0000-0000-0000-0000000000c1','fdaaaaaa-0000-0000-0000-000000000001',
        'fdaaaaaa-0000-0000-0000-0000000000f1','parsnips-peel','2026-12-24 20:00Z','2026-12-25 11:30Z')
on conflict (id) do update set ticked_at = excluded.ticked_at;
select is(
  (select count(*)::int from feast_tick where feast_id = 'fdaaaaaa-0000-0000-0000-0000000000f1'),
  1, 'a second phone''s tick of the derived id lands on the same row');
select throws_ok(
  $$ insert into feast_tick (household_id, feast_id, task_id, plan_planned_at, ticked_at)
     values ('fdaaaaaa-0000-0000-0000-000000000001','fdaaaaaa-0000-0000-0000-0000000000f1',' ',now(),now()) $$,
  '23514', null, 'a tick naming no task is refused');
select throws_ok(
  $$ insert into feast_tick (household_id, feast_id, task_id, ticked_at)
     values ('fdaaaaaa-0000-0000-0000-000000000001','fdaaaaaa-0000-0000-0000-0000000000f1','x',now()) $$,
  '23502', null, 'a tick names the plan it was made on');

-- ---------------------------------------------------------------------------
-- 3 · A nudge: whole minutes, never none, and the tasks it kept.
-- ---------------------------------------------------------------------------

select lives_ok(
  $$ insert into feast_nudge (id, household_id, feast_id, plan_planned_at, minutes, kept, nudged_at)
     values ('fdaaaaaa-0000-0000-0000-0000000000d1','fdaaaaaa-0000-0000-0000-000000000001',
             'fdaaaaaa-0000-0000-0000-0000000000f1','2026-12-24 20:00Z',10,'["nut-roast"]','2026-12-25 12:40Z') $$,
  'ten minutes later, the nut roast kept where it is');
select lives_ok(
  $$ insert into feast_nudge (household_id, feast_id, plan_planned_at, minutes, nudged_at)
     values ('fdaaaaaa-0000-0000-0000-000000000001','fdaaaaaa-0000-0000-0000-0000000000f1',
             '2026-12-24 20:00Z',-5,'2026-12-25 12:45Z') $$,
  'five minutes earlier, keeping nothing');
select throws_ok(
  $$ insert into feast_nudge (household_id, feast_id, plan_planned_at, minutes, nudged_at)
     values ('fdaaaaaa-0000-0000-0000-000000000001','fdaaaaaa-0000-0000-0000-0000000000f1',now(),0,now()) $$,
  '23514', null, 'a nudge of no minutes is refused');
select throws_ok(
  $$ insert into feast_nudge (household_id, feast_id, plan_planned_at, minutes, nudged_at)
     values ('fdaaaaaa-0000-0000-0000-000000000001','fdaaaaaa-0000-0000-0000-0000000000f1',now(),300,now()) $$,
  '23514', null, 'a nudge past four hours is refused');
select throws_ok(
  $$ insert into feast_nudge (household_id, feast_id, plan_planned_at, minutes, kept, nudged_at)
     values ('fdaaaaaa-0000-0000-0000-000000000001','fdaaaaaa-0000-0000-0000-0000000000f1',now(),5,'{}',now()) $$,
  '23514', null, 'kept that is not a list is refused');

select fk_ok('feast_start', 'feast_id', 'feast', 'id', 'a start belongs to a feast');
select fk_ok('feast_edit', 'feast_id', 'feast', 'id', 'an edit belongs to a feast');
select ok(
  (select count(*) from pg_publication_tables
    where pubname = 'powersync' and tablename in ('feast_start', 'feast_edit')) = 2,
  'starts and edits are in the powersync publication');
select lives_ok(
  $$ insert into feast_edit (household_id, feast_id, plan_planned_at, changes, serve_at, edited_at)
     values ('fdaaaaaa-0000-0000-0000-000000000001','fdaaaaaa-0000-0000-0000-0000000000f1',
             '2026-12-24 20:00Z','[{"id":"parsnips-peel","task":null}]',850,'2026-12-25 11:00Z') $$,
  'a step taken out, and dinner ten minutes later');
select throws_ok(
  $$ insert into feast_edit (household_id, feast_id, plan_planned_at, changes, edited_at)
     values ('fdaaaaaa-0000-0000-0000-000000000001','fdaaaaaa-0000-0000-0000-0000000000f1',now(),'{}',now()) $$,
  '23514', null, 'changes that are not a list are refused');
select throws_ok(
  $$ insert into feast_start (household_id, feast_id, task_id, plan_planned_at, started_at)
     values ('fdaaaaaa-0000-0000-0000-000000000001','fdaaaaaa-0000-0000-0000-0000000000f1',' ',now(),now()) $$,
  '23514', null, 'a start naming no task is refused');

-- ---------------------------------------------------------------------------
-- 4 · Any home of the household; no other household.
-- ---------------------------------------------------------------------------

set local role authenticated;
set local request.jwt.claims = '{"sub":"fd111111-1111-1111-1111-111111111111","role":"authenticated","household_id":"fdaaaaaa-0000-0000-0000-0000000000a2"}';

select is((select count(*)::int from feast_tick), 1, 'Ann, in the Annex, reads House A''s tick');
select is((select count(*)::int from feast_nudge), 2, 'and its nudges');
select is((select count(*)::int from feast_edit), 1, 'and its edit');
select lives_ok(
  $$ update feast_tick set deleted_at = now(), updated_at = now()
     where id = 'fdaaaaaa-0000-0000-0000-0000000000c1' $$,
  'and undoes the tick');
select throws_ok(
  $$ delete from feast_nudge where id = 'fdaaaaaa-0000-0000-0000-0000000000d1' $$,
  '42501', null, 'but never hard-deletes a nudge');
select throws_ok(
  $$ insert into feast_tick (household_id, feast_id, task_id, plan_planned_at, ticked_at)
     values ('fdbbbbbb-0000-0000-0000-000000000001','fdaaaaaa-0000-0000-0000-0000000000f1','x',now(),now()) $$,
  '42501', null, 'nor ticks into another household');

set local request.jwt.claims = '{"sub":"fd222222-2222-2222-2222-222222222222","role":"authenticated","household_id":"fdbbbbbb-0000-0000-0000-000000000001"}';
select is((select count(*)::int from feast_tick), 0, 'Bo, in another household, reads no tick');
select is((select count(*)::int from feast_nudge), 0, 'and no nudge');
select is((select count(*)::int from feast_edit), 0, 'nor an edit');

reset role;
select isnt(
  (select deleted_at from feast_tick where id = 'fdaaaaaa-0000-0000-0000-0000000000c1'),
  null, 'the undo stands');
select ok(not has_table_privilege('anon', 'feast_tick', 'select'), 'anon cannot read a tick');

select * from finish();
rollback;
