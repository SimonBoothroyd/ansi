-- pgTAP: recipe.servings_base may be null (0073, exec plan 0075).
--
-- Null means the recipe does not say what it serves. It is accepted, a row
-- that states nothing reads as null rather than as one serving, and the check
-- from 0003 still refuses a count nobody can be served.
-- Run by `supabase test db`.

begin;
select plan(6);

insert into household (id, name) values
 ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'House A');

select lives_ok(
  $$ insert into recipe (id, household_id, title, servings_base) values
     ('a1000000-0000-0000-0000-000000000001',
      'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'Garam Masala', null) $$,
  'a recipe may say no servings'
);
insert into recipe (id, household_id, title) values
 ('a1000000-0000-0000-0000-000000000002',
  'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'Mincemeat');
select is(
  (select servings_base from recipe
    where id = 'a1000000-0000-0000-0000-000000000002'),
  null::numeric,
  'one that states nothing is unstated, never one serving'
);
select throws_ok(
  $$ update recipe set servings_base = 0
      where id = 'a1000000-0000-0000-0000-000000000001' $$,
  '23514', null, 'zero servings is refused'
);
select throws_ok(
  $$ update recipe set servings_base = -2
      where id = 'a1000000-0000-0000-0000-000000000001' $$,
  '23514', null, 'a negative count is refused'
);
select lives_ok(
  $$ update recipe set servings_base = 4
      where id = 'a1000000-0000-0000-0000-000000000001' $$,
  'servings can be set later'
);
select lives_ok(
  $$ update recipe set servings_base = null
      where id = 'a1000000-0000-0000-0000-000000000001' $$,
  'and cleared again'
);

select * from finish();
rollback;
