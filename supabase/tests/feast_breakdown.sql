-- pgTAP: the feast breakdown cache (0064, exec plan 0070).
--
-- A row is one recipe's breakdown under a key (a sha-256, hex) and is the
-- household's: every home of the household reads and writes it, another
-- household neither. A second write of one id changes nothing (the connector's
-- insert-once upload). The key, servings, schema version, model and breakdown
-- are each checked for shape, and a recipe's hard delete leaves its breakdowns.
-- Cross-household isolation is also in `rls_household_isolation.sql`. Run by
-- `supabase test db`.

begin;
select plan(27);

insert into auth.users (instance_id, id, aud, role, email) values
 ('00000000-0000-0000-0000-000000000000','fb111111-1111-1111-1111-111111111111','authenticated','authenticated','fa@x.com'),
 ('00000000-0000-0000-0000-000000000000','fb222222-2222-2222-2222-222222222222','authenticated','authenticated','fb@x.com');
-- House A and its second home, Annex (one household); House B, another.
insert into household (id, name) values
 ('fbaaaaaa-0000-0000-0000-000000000001','House A'),
 ('fbbbbbbb-0000-0000-0000-000000000001','House B');
insert into household (id, name, cookbook_id) values
 ('fbaaaaaa-0000-0000-0000-0000000000a2','Annex','fbaaaaaa-0000-0000-0000-000000000001');
-- Ann lives in the Annex; Bo in House B.
insert into household_member (id, household_id, display_name, auth_user_id) values
 ('fbaaaaaa-0000-0000-0000-0000000000e1','fbaaaaaa-0000-0000-0000-0000000000a2','Ann','fb111111-1111-1111-1111-111111111111'),
 ('fbbbbbbb-0000-0000-0000-0000000000e1','fbbbbbbb-0000-0000-0000-000000000001','Bo','fb222222-2222-2222-2222-222222222222');
insert into recipe (id, household_id, title) values
 ('fbaaaaaa-0000-0000-0000-0000000000c1','fbaaaaaa-0000-0000-0000-000000000001','Roasties'),
 ('fbbbbbbb-0000-0000-0000-0000000000c1','fbbbbbbb-0000-0000-0000-000000000001','Gravy');

-- ---------------------------------------------------------------------------
-- 1 · The shape.
-- ---------------------------------------------------------------------------

select has_table('feast_breakdown');
select col_type_is('feast_breakdown', 'household_id', 'uuid', 'household_id is a uuid');
select col_type_is('feast_breakdown', 'key', 'text', 'key is text');
select col_type_is('feast_breakdown', 'servings', 'numeric', 'servings are numeric');
select col_type_is('feast_breakdown', 'schema_version', 'integer', 'schema_version is an integer');
select col_type_is('feast_breakdown', 'breakdown', 'jsonb', 'breakdown is jsonb');
select fk_ok('feast_breakdown', 'household_id', 'family', 'id',
  'a breakdown is the household''s (family), like its recipes');
select ok(
  exists (select 1 from pg_publication_tables
           where pubname = 'powersync' and tablename = 'feast_breakdown'),
  'feast_breakdown is in the powersync publication');

select lives_ok(
  $$ insert into feast_breakdown (id, household_id, key, recipe_id, servings, schema_version, model, breakdown)
     values ('fbaaaaaa-0000-0000-0000-0000000000f1','fbaaaaaa-0000-0000-0000-000000000001',
             repeat('a', 64),'fbaaaaaa-0000-0000-0000-0000000000c1',6,1,'claude-opus-5-5',
             '{"dish":"roasties","tasks":[]}') $$,
  'a breakdown under a sha-256 key');

select throws_ok(
  $$ insert into feast_breakdown (household_id, key, servings, schema_version, model, breakdown)
     values ('fbaaaaaa-0000-0000-0000-000000000001', repeat('A', 64), 6, 1, 'm', '{}') $$,
  '23514', null, 'a key that is not lower-case hex is refused');
select throws_ok(
  $$ insert into feast_breakdown (household_id, key, servings, schema_version, model, breakdown)
     values ('fbaaaaaa-0000-0000-0000-000000000001', repeat('a', 63), 6, 1, 'm', '{}') $$,
  '23514', null, 'a key that is not 64 characters is refused');
select throws_ok(
  $$ insert into feast_breakdown (household_id, key, servings, schema_version, model, breakdown)
     values ('fbaaaaaa-0000-0000-0000-000000000001', repeat('d', 64), 0, 1, 'm', '{}') $$,
  '23514', null, 'no servings is refused');
select throws_ok(
  $$ insert into feast_breakdown (household_id, key, servings, schema_version, model, breakdown)
     values ('fbaaaaaa-0000-0000-0000-000000000001', repeat('d', 64), 6, 0, 'm', '{}') $$,
  '23514', null, 'schema version 0 is refused');
select throws_ok(
  $$ insert into feast_breakdown (household_id, key, servings, schema_version, model, breakdown)
     values ('fbaaaaaa-0000-0000-0000-000000000001', repeat('d', 64), 6, 1, '  ', '{}') $$,
  '23514', null, 'a blank model is refused');
select throws_ok(
  $$ insert into feast_breakdown (household_id, key, servings, schema_version, model, breakdown)
     values ('fbaaaaaa-0000-0000-0000-000000000001', repeat('d', 64), 6, 1, 'm', '[]') $$,
  '23514', null, 'a breakdown that is not an object is refused');

-- ---------------------------------------------------------------------------
-- 2 · Two phones, one key: the second upload of one id changes nothing.
-- ---------------------------------------------------------------------------

insert into feast_breakdown (id, household_id, key, servings, schema_version, model, breakdown)
values ('fbaaaaaa-0000-0000-0000-0000000000f1','fbaaaaaa-0000-0000-0000-000000000001',
        repeat('a', 64), 6, 1, 'claude-opus-5-5', '{"dish":"roasties","tasks":[{"id":"late"}]}')
on conflict (id) do nothing;
select is(
  (select breakdown ->> 'tasks' from feast_breakdown
    where id = 'fbaaaaaa-0000-0000-0000-0000000000f1'),
  '[]', 'the first breakdown written stays');
select is(
  (select count(*)::int from feast_breakdown where key = repeat('a', 64)),
  1, 'one row for the key');

-- ---------------------------------------------------------------------------
-- 3 · The household's, from any of its homes.
-- ---------------------------------------------------------------------------

set local role authenticated;
set local request.jwt.claims = '{"sub":"fb111111-1111-1111-1111-111111111111","role":"authenticated","household_id":"fbaaaaaa-0000-0000-0000-0000000000a2"}';

select is(
  (select count(*)::int from feast_breakdown), 1,
  'Ann, in the Annex, reads House A''s household''s breakdown');
select lives_ok(
  $$ insert into feast_breakdown (household_id, key, recipe_id, servings, schema_version, model, breakdown)
     values ('fbaaaaaa-0000-0000-0000-000000000001', repeat('e', 64),
             'fbaaaaaa-0000-0000-0000-0000000000c1', 8, 1, 'claude-opus-5-5', '{"dish":"roasties","tasks":[]}') $$,
  'and writes one for it');
select lives_ok(
  $$ update feast_breakdown set deleted_at = now() where key = repeat('e', 64) $$,
  'and may soft-delete one');
select throws_ok(
  $$ delete from feast_breakdown where key = repeat('e', 64) $$,
  '42501', null, 'but never hard-delete one');
select throws_ok(
  $$ insert into feast_breakdown (household_id, key, servings, schema_version, model, breakdown)
     values ('fbbbbbbb-0000-0000-0000-000000000001', repeat('f', 64), 4, 1, 'claude-opus-5-5', '{}') $$,
  '42501', null, 'nor writes one into another household');

set local request.jwt.claims = '{"sub":"fb222222-2222-2222-2222-222222222222","role":"authenticated","household_id":"fbbbbbbb-0000-0000-0000-000000000001"}';
select is(
  (select count(*)::int from feast_breakdown), 0,
  'Bo, in another household, reads none of them');
select lives_ok(
  $$ update feast_breakdown set model = 'x' where key = repeat('a', 64) $$,
  'an update of another household''s breakdown runs');

reset role;
select is(
  (select model from feast_breakdown where key = repeat('a', 64)),
  'claude-opus-5-5', 'but matches no row');
select ok(not has_table_privilege('anon', 'feast_breakdown', 'select'),
  'anon cannot read the cache');

-- ---------------------------------------------------------------------------
-- 4 · The recipe is for a reader: its hard delete leaves the breakdown.
-- ---------------------------------------------------------------------------

delete from recipe where id = 'fbaaaaaa-0000-0000-0000-0000000000c1';
select is(
  (select count(*)::int from feast_breakdown
    where household_id = 'fbaaaaaa-0000-0000-0000-000000000001' and recipe_id is null),
  2, 'a recipe''s hard delete keeps its breakdowns, naming no recipe');

select * from finish();
rollback;
