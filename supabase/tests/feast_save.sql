-- pgTAP: the feast form's save (`feast_save`, 0071, exec plan 0072).
--
-- One transaction the server validates: a new feast with its week and its
-- dishes, the same save sent twice making one, an edit that keeps, adds and
-- takes off dishes, and every refusal leaving the feast as it was: a draft it
-- cannot read, a home not the caller's, a feast taken off the Week, and a
-- change to what Claude is planning. Run by `supabase test db`.

begin;
select plan(24);

insert into auth.users (instance_id, id, aud, role, email) values
 ('00000000-0000-0000-0000-000000000000','f5111111-1111-1111-1111-111111111111','authenticated','authenticated','sa@x.com'),
 ('00000000-0000-0000-0000-000000000000','f5222222-2222-2222-2222-222222222222','authenticated','authenticated','sb@x.com');
insert into household (id, name) values
 ('f5aaaaaa-0000-0000-0000-000000000001','House A'),
 ('f5bbbbbb-0000-0000-0000-000000000001','House B');
insert into household_member (id, household_id, display_name, auth_user_id) values
 ('f5aaaaaa-0000-0000-0000-0000000000e1','f5aaaaaa-0000-0000-0000-000000000001','Ada','f5111111-1111-1111-1111-111111111111'),
 ('f5bbbbbb-0000-0000-0000-0000000000e1','f5bbbbbb-0000-0000-0000-000000000001','Bo','f5222222-2222-2222-2222-222222222222');
insert into recipe (id, household_id, title) values
 ('f5aaaaaa-0000-0000-0000-0000000000c1','f5aaaaaa-0000-0000-0000-000000000001','Roast potatoes'),
 ('f5aaaaaa-0000-0000-0000-0000000000c2','f5aaaaaa-0000-0000-0000-000000000001','Gravy'),
 ('f5aaaaaa-0000-0000-0000-0000000000c3','f5aaaaaa-0000-0000-0000-000000000001','Stuffing');

-- A draft as the form sends it, with what each case changes.
create function pg_temp.draft(
  p_dishes text[] default array['f5aaaaaa-0000-0000-0000-0000000000c1','f5aaaaaa-0000-0000-0000-0000000000c2'],
  p_guests integer default 2, p_cooks integer default 2, p_name text default 'Christmas dinner')
returns jsonb language sql as $$
  select jsonb_build_object(
    'name', p_name, 'meal_slot', 'Dinner', 'eat_at', '14:00',
    'eaters', '["f5aaaaaa-0000-0000-0000-0000000000e1"]'::jsonb,
    'guests', p_guests, 'cooks', p_cooks, 'servings', 1 + p_guests,
    'scale_to_recipe_id', null, 'dishes', to_jsonb(p_dishes)) $$;
create function pg_temp.save(p_draft jsonb, p_feast text default 'f5aaaaaa-0000-0000-0000-0000000000f1')
returns jsonb language sql as $$
  select feast_save(p_feast::uuid, 'f5aaaaaa-0000-0000-0000-000000000001',
                    date '2026-12-21', 6, p_draft) $$;
grant execute on function pg_temp.draft(text[], integer, integer, text) to authenticated;
grant execute on function pg_temp.save(jsonb, text) to authenticated;

select ok(has_function_privilege('authenticated', 'feast_save(uuid, uuid, date, integer, jsonb)', 'execute'),
  'a cook saves');
select ok(not has_function_privilege('anon', 'feast_save(uuid, uuid, date, integer, jsonb)', 'execute'),
  'nobody signed out does');

-- ---------------------------------------------------------------------------
-- A new feast, and the same save sent twice.
-- ---------------------------------------------------------------------------

set local role authenticated;
set local request.jwt.claims = '{"sub":"f5111111-1111-1111-1111-111111111111","role":"authenticated"}';
select is(pg_temp.save(pg_temp.draft()) ->> 'feast_id', 'f5aaaaaa-0000-0000-0000-0000000000f1',
  'a new feast is saved under the id the form gave it');
select is((select count(*)::int from week_plan
            where household_id = 'f5aaaaaa-0000-0000-0000-000000000001'
              and week_start_date = '2026-12-21'), 1, 'on its week, made for it');
select is((select count(*)::int from plan_entry
            where feast_id = 'f5aaaaaa-0000-0000-0000-0000000000f1' and deleted_at is null), 2,
  'a meal for each dish');
select is((select array_agg(portions order by sort_order) from plan_entry
            where feast_id = 'f5aaaaaa-0000-0000-0000-0000000000f1'), array[3, 3],
  'each made for everyone eating');
select is((select array_agg(sort_order order by sort_order) from plan_entry
            where feast_id = 'f5aaaaaa-0000-0000-0000-0000000000f1'), array[0, 1],
  'in the order the form lists them');
select lives_ok($$ select pg_temp.save(pg_temp.draft()) $$, 'the same save sent again');
select is((select count(*)::int from feast where id = 'f5aaaaaa-0000-0000-0000-0000000000f1'), 1,
  'makes no second feast');
select is((select count(*)::int from plan_entry
            where feast_id = 'f5aaaaaa-0000-0000-0000-0000000000f1'), 2,
  'and no second meals');

-- ---------------------------------------------------------------------------
-- An edit: one dish kept, one taken off, one added.
-- ---------------------------------------------------------------------------

select lives_ok(
  $$ select pg_temp.save(pg_temp.draft(
       array['f5aaaaaa-0000-0000-0000-0000000000c1','f5aaaaaa-0000-0000-0000-0000000000c3'], 4)) $$,
  'an edit saves');
select is((select array_agg(r.title order by e.sort_order) from plan_entry e join recipe r on r.id = e.recipe_id
            where e.feast_id = 'f5aaaaaa-0000-0000-0000-0000000000f1' and e.deleted_at is null),
  array['Roast potatoes', 'Stuffing'], 'the kept dish stays, the new one joins at the end');
select isnt((select deleted_at from plan_entry e
              where e.feast_id = 'f5aaaaaa-0000-0000-0000-0000000000f1'
                and e.recipe_id = 'f5aaaaaa-0000-0000-0000-0000000000c2'), null,
  'the dish taken off is a soft delete');
select is((select guests from feast where id = 'f5aaaaaa-0000-0000-0000-0000000000f1'), 4::smallint,
  'the feast takes the change');
select is((select array_agg(distinct portions) from plan_entry
            where feast_id = 'f5aaaaaa-0000-0000-0000-0000000000f1' and deleted_at is null), array[5],
  'and so does every dish still on it');

-- ---------------------------------------------------------------------------
-- Refusals, each leaving the feast as it was.
-- ---------------------------------------------------------------------------

select throws_ok($$ select pg_temp.save(pg_temp.draft(p_cooks => 9)) $$, '22023', null,
  'a draft it cannot read');
select throws_ok($$ select pg_temp.save(pg_temp.draft(array[]::text[])) $$, '22023', null,
  'a feast of no dishes');

set local request.jwt.claims = '{"sub":"f5222222-2222-2222-2222-222222222222","role":"authenticated"}';
select throws_ok($$ select pg_temp.save(pg_temp.draft(p_guests => 9)) $$, '42501', null,
  'a stranger cannot save into the home');

-- Claude plans it.
reset role;
insert into feast_run (household_id, feast_id, fingerprint, inputs)
values ('f5aaaaaa-0000-0000-0000-000000000001','f5aaaaaa-0000-0000-0000-0000000000f1', repeat('a', 64), '{}');
set local role authenticated;
set local request.jwt.claims = '{"sub":"f5111111-1111-1111-1111-111111111111","role":"authenticated"}';
select throws_ok(
  $$ select pg_temp.save(pg_temp.draft(
       array['f5aaaaaa-0000-0000-0000-0000000000c1','f5aaaaaa-0000-0000-0000-0000000000c3'], 6)) $$,
  '23514', 'Claude is planning this feast', 'a change Claude plans from is refused while it plans');
select is((select guests from feast where id = 'f5aaaaaa-0000-0000-0000-0000000000f1'), 4::smallint,
  'and nothing of it is kept');
select lives_ok(
  $$ select pg_temp.save(pg_temp.draft(
       array['f5aaaaaa-0000-0000-0000-0000000000c1','f5aaaaaa-0000-0000-0000-0000000000c3'], 4,
       p_name => 'Christmas lunch')) $$,
  'its name still saves');
select is((select name from feast where id = 'f5aaaaaa-0000-0000-0000-0000000000f1'), 'Christmas lunch',
  'and is kept');

-- Taken off the Week.
reset role;
update feast_run set status = 'stopped', finished_at = now()
 where feast_id = 'f5aaaaaa-0000-0000-0000-0000000000f1';
update feast set deleted_at = now() where id = 'f5aaaaaa-0000-0000-0000-0000000000f1';
set local role authenticated;
set local request.jwt.claims = '{"sub":"f5111111-1111-1111-1111-111111111111","role":"authenticated"}';
select throws_ok($$ select pg_temp.save(pg_temp.draft()) $$, 'P0002', null,
  'a feast taken off the Week is not saved back');
select is((select deleted_at is not null from feast where id = 'f5aaaaaa-0000-0000-0000-0000000000f1'), true,
  'it stays off');

select * from finish();
rollback;
