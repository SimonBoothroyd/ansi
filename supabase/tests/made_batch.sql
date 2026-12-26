-- pgTAP: made_batch (0074, exec plan 0075).
--
-- A batch made ahead is of a recipe, on a day, more than none of it, and
-- there until `gone_at` says otherwise. Published to PowerSync. Isolation
-- between homes is in rls_household_isolation.sql. Run by `supabase test db`.

begin;
select plan(9);

insert into household (id, name) values
 ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','House A');
insert into recipe (id, household_id, title) values
 ('aaaaaaaa-0000-0000-0000-000000000004','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','Garam Masala');

select fk_ok('made_batch', 'household_id', 'household', 'id', 'a batch belongs to a home');
select fk_ok('made_batch', 'recipe_id', 'recipe', 'id', 'and is of a recipe');

select lives_ok(
  $$ insert into made_batch (id, household_id, recipe_id, batches, made_on)
     values ('aaaaaaaa-0000-0000-0000-000000000031','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
             'aaaaaaaa-0000-0000-0000-000000000004',0.5,'2026-09-06') $$,
  'half a batch on a day'
);
select is(
  (select gone_at from made_batch where id = 'aaaaaaaa-0000-0000-0000-000000000031'),
  null::timestamptz,
  'there until it is said to be gone'
);
select throws_ok(
  $$ update made_batch set batches = 0
     where id = 'aaaaaaaa-0000-0000-0000-000000000031' $$,
  '23514', null, 'no batches is refused'
);
select throws_ok(
  $$ update made_batch set batches = -1
     where id = 'aaaaaaaa-0000-0000-0000-000000000031' $$,
  '23514', null, 'fewer than none is refused'
);
select throws_ok(
  $$ insert into made_batch (household_id, recipe_id, batches)
     values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000004',1) $$,
  '23502', null, 'a batch with no day is refused'
);
select lives_ok(
  $$ update made_batch set gone_at = now()
     where id = 'aaaaaaaa-0000-0000-0000-000000000031' $$,
  'all gone'
);
select is(
  (select count(*)::int from pg_publication_tables
   where pubname = 'powersync' and tablename = 'made_batch'),
  1,
  'published to PowerSync'
);

select * from finish();
rollback;
