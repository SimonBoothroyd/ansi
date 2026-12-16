-- pgTAP: a feast, its plan and the home's kitchen (0065, 0067, exec plan
-- 0070).
--
-- A feast is a home's row, as the Week's meals are: any home of the household
-- reads and writes it, another household neither. Its dishes are plan_entry
-- rows pointing at it, and its cooks are a count, 1 to 4. A plan's row is written by its derived id, so a second
-- upload of one id is an update, never a second row. The kitchen is a column
-- on the home that a member may set and nothing else beside it. Cross-household
-- isolation is also in `rls_household_isolation.sql`. Run by
-- `supabase test db`.

begin;
select plan(37);

insert into auth.users (instance_id, id, aud, role, email) values
 ('00000000-0000-0000-0000-000000000000','fe111111-1111-1111-1111-111111111111','authenticated','authenticated','fa@x.com'),
 ('00000000-0000-0000-0000-000000000000','fe222222-2222-2222-2222-222222222222','authenticated','authenticated','fb@x.com');
-- House A and its second home, Annex (one household); House B, another.
insert into household (id, name) values
 ('feaaaaaa-0000-0000-0000-000000000001','House A'),
 ('febbbbbb-0000-0000-0000-000000000001','House B');
insert into household (id, name, cookbook_id) values
 ('feaaaaaa-0000-0000-0000-0000000000a2','Annex','feaaaaaa-0000-0000-0000-000000000001');
insert into household_member (id, household_id, display_name, auth_user_id) values
 ('feaaaaaa-0000-0000-0000-0000000000e1','feaaaaaa-0000-0000-0000-0000000000a2','Ann','fe111111-1111-1111-1111-111111111111'),
 ('febbbbbb-0000-0000-0000-0000000000e1','febbbbbb-0000-0000-0000-000000000001','Bo','fe222222-2222-2222-2222-222222222222');
insert into recipe (id, household_id, title, servings_base) values
 ('feaaaaaa-0000-0000-0000-0000000000c1','feaaaaaa-0000-0000-0000-000000000001','Nut Roast',6),
 ('feaaaaaa-0000-0000-0000-0000000000c2','feaaaaaa-0000-0000-0000-000000000001','Roasties',4);
insert into week_plan (id, household_id, week_start_date) values
 ('feaaaaaa-0000-0000-0000-0000000000b1','feaaaaaa-0000-0000-0000-000000000001','2026-12-21');

-- ---------------------------------------------------------------------------
-- 1 · The shape.
-- ---------------------------------------------------------------------------

select has_table('feast');
select has_table('feast_plan');
select col_type_is('feast', 'eaters', 'jsonb', 'eaters are jsonb');
select col_type_is('feast', 'cooks', 'smallint', 'cooks are a count');
select col_default_is('feast', 'cooks', '1', 'one cook unless the feast says more');
select col_type_is('plan_entry', 'feast_id', 'uuid', 'a meal names its feast');
select fk_ok('plan_entry', 'feast_id', 'feast', 'id', 'a dish points at its feast');
select fk_ok('feast_plan', 'feast_id', 'feast', 'id', 'a plan belongs to a feast');
select col_type_is('household', 'kitchen', 'jsonb', 'the kitchen is the home''s');
select ok(
  (select count(*) from pg_publication_tables
    where pubname = 'powersync' and tablename in ('feast', 'feast_plan')) = 2,
  'feast and feast_plan are in the powersync publication');

select lives_ok(
  $$ insert into feast (id, household_id, week_plan_id, day_of_week, meal_slot, name, eat_at,
                        eaters, guests, cooks, scale_to_recipe_id)
     values ('feaaaaaa-0000-0000-0000-0000000000f1','feaaaaaa-0000-0000-0000-000000000001',
             'feaaaaaa-0000-0000-0000-0000000000b1',4,'Dinner','Christmas dinner','14:00',
             '["feaaaaaa-0000-0000-0000-0000000000e1"]',2,
             2,
             'feaaaaaa-0000-0000-0000-0000000000c1') $$,
  'a feast with its cooks, guests and Scale to');
select lives_ok(
  $$ insert into plan_entry (household_id, week_plan_id, day_of_week, meal_slot, recipe_id, portions, feast_id)
     values ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000b1',4,'Dinner',
             'feaaaaaa-0000-0000-0000-0000000000c2',6,'feaaaaaa-0000-0000-0000-0000000000f1') $$,
  'a dish is an ordinary meal pointing at it');

select throws_ok(
  $$ insert into feast (household_id, week_plan_id, day_of_week, meal_slot, name, eat_at)
     values ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000b1',4,'Dinner','x','2pm') $$,
  '23514', null, 'a time that is not HH:MM is refused');
select throws_ok(
  $$ insert into feast (household_id, week_plan_id, day_of_week, meal_slot, name, eat_at)
     values ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000b1',4,'Dinner','  ','14:00') $$,
  '23514', null, 'a blank name is refused');
select throws_ok(
  $$ insert into feast (household_id, week_plan_id, day_of_week, meal_slot, name, eat_at)
     values ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000b1',7,'Dinner','x','14:00') $$,
  '23514', null, 'a day past the week is refused');
select throws_ok(
  $$ insert into feast (household_id, week_plan_id, day_of_week, meal_slot, name, eat_at, cooks)
     values ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000b1',4,'Dinner','x','14:00',0) $$,
  '23514', null, 'no cooks is refused');
select throws_ok(
  $$ insert into feast (household_id, week_plan_id, day_of_week, meal_slot, name, eat_at, cooks)
     values ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000b1',4,'Dinner','x','14:00',5) $$,
  '23514', null, 'more than four cooks is refused');
select throws_ok(
  $$ insert into feast (household_id, week_plan_id, day_of_week, meal_slot, name, eat_at, guests)
     values ('feaaaaaa-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000b1',4,'Dinner','x','14:00',-1) $$,
  '23514', null, 'fewer than no guests is refused');

-- ---------------------------------------------------------------------------
-- 2 · The plan: one row per feast, whole or empty.
-- ---------------------------------------------------------------------------

select lives_ok(
  $$ insert into feast_plan (id, household_id, feast_id, planning_member_id, planning_device, planning_started_at)
     values ('feaaaaaa-0000-0000-0000-0000000000d1','feaaaaaa-0000-0000-0000-000000000001',
             'feaaaaaa-0000-0000-0000-0000000000f1','feaaaaaa-0000-0000-0000-0000000000e1','phone-1',now()) $$,
  'planning under way, before any plan');
select throws_ok(
  $$ update feast_plan set plan = '{"tasks":[]}' where id = 'feaaaaaa-0000-0000-0000-0000000000d1' $$,
  '23514', null, 'a plan without its setup and fingerprint is refused');
select throws_ok(
  $$ update feast_plan set planning_started_at = null where id = 'feaaaaaa-0000-0000-0000-0000000000d1' $$,
  '23514', null, 'an under-way marker without its start is refused');
select throws_ok(
  $$ update feast_plan set plan = '{"tasks":[]}', setup = '{}', fingerprint = 'nope'
     where id = 'feaaaaaa-0000-0000-0000-0000000000d1' $$,
  '23514', null, 'a fingerprint that is not a sha-256 is refused');
select lives_ok(
  $$ update feast_plan set plan = '{"tasks":[]}', setup = '{}', fingerprint = repeat('a', 64),
       clashes = '[]', spent_usd = 0.94, planned_at = now(),
       planning_member_id = null, planning_device = null, planning_started_at = null
     where id = 'feaaaaaa-0000-0000-0000-0000000000d1' $$,
  'a saved plan clears the marker');
insert into feast_plan (id, household_id, feast_id)
values ('feaaaaaa-0000-0000-0000-0000000000d1','feaaaaaa-0000-0000-0000-000000000001',
        'feaaaaaa-0000-0000-0000-0000000000f1')
on conflict (id) do update set spent_usd = 1.10;
select is(
  (select count(*)::int from feast_plan where feast_id = 'feaaaaaa-0000-0000-0000-0000000000f1'),
  1, 'a second phone''s upload of the derived id lands on the same row');

-- ---------------------------------------------------------------------------
-- 3 · Any home of the household, and the kitchen.
-- ---------------------------------------------------------------------------

set local role authenticated;
set local request.jwt.claims = '{"sub":"fe111111-1111-1111-1111-111111111111","role":"authenticated","household_id":"feaaaaaa-0000-0000-0000-0000000000a2"}';

select is((select count(*)::int from feast), 1, 'Ann, in the Annex, reads House A''s feast');
select is((select count(*)::int from feast_plan), 1, 'and its plan');
select lives_ok(
  $$ update feast set name = 'Boxing Day' where id = 'feaaaaaa-0000-0000-0000-0000000000f1' $$,
  'and edits it');
select throws_ok(
  $$ delete from feast where id = 'feaaaaaa-0000-0000-0000-0000000000f1' $$,
  '42501', null, 'but never hard-deletes it');
select lives_ok(
  $$ update household set kitchen = '{"ovens":[{"shelves":2,"sheets":2}],"rings":{"small":1,"medium":2,"large":2}}',
       updated_at = now()
     where id = 'feaaaaaa-0000-0000-0000-0000000000a2' $$,
  'a member sets their home''s kitchen');
select throws_ok(
  $$ update household set kitchen = '[]' where id = 'feaaaaaa-0000-0000-0000-0000000000a2' $$,
  '23514', null, 'a kitchen that is not an object is refused');
select throws_ok(
  $$ update household set is_template = true where id = 'feaaaaaa-0000-0000-0000-0000000000a2' $$,
  '42501', null, 'the kitchen''s grant opens no other column');
select throws_ok(
  $$ insert into feast (household_id, week_plan_id, day_of_week, meal_slot, name, eat_at)
     values ('febbbbbb-0000-0000-0000-000000000001','feaaaaaa-0000-0000-0000-0000000000b1',4,'Dinner','x','14:00') $$,
  '42501', null, 'nor writes a feast into another household');

set local request.jwt.claims = '{"sub":"fe222222-2222-2222-2222-222222222222","role":"authenticated","household_id":"febbbbbb-0000-0000-0000-000000000001"}';
select is((select count(*)::int from feast), 0, 'Bo, in another household, reads no feast');
select is((select count(*)::int from feast_plan), 0, 'and no plan');
select lives_ok(
  $$ update household set kitchen = '{}' where id = 'feaaaaaa-0000-0000-0000-0000000000a2' $$,
  'an update of another household''s kitchen runs');

reset role;
select is(
  (select kitchen -> 'rings' ->> 'medium' from household where id = 'feaaaaaa-0000-0000-0000-0000000000a2'),
  '2', 'but matches no row');
select ok(not has_table_privilege('anon', 'feast', 'select'), 'anon cannot read a feast');

select * from finish();
rollback;
