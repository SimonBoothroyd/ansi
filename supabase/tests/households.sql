-- pgTAP: a person's own household, invites, switching and leaving (0062).
--
-- What is defended here:
--   * CREATE: one owned household per person; started from another, it
--     shares that cookbook (nothing copied) and carries the week start;
--   * THE COOKBOOK: a member of the sharing household reads and writes the
--     recipes, plans them in its own weeks and overrides them by the
--     cookbook's words; a recipe is never filed under the household;
--   * PRICES: per household, fenced to the cookbook's ingredients, and an old
--     build's base-price write lands as the cookbook household's price;
--   * WHO EATS: a member may take another off new meals;
--   * WHICH HOUSEHOLD: the token hook stamps the chosen household; RLS trusts
--     a token's claim only while the caller is still a member of it;
--   * INVITES: a code's shape, one live code per household, a seat taken
--     once, the four refusals, the miss counter, and a returning member
--     getting their old row back;
--   * LEAVE: never the last household, never your own while someone else
--     lives there, and your own goes with you when you are its only member;
--   * the BOUNDARY: invites are unreadable by the app, the currency is a code.
--
-- Run by `supabase test db`.

begin;
select plan(69);

-- ---------------------------------------------------------------------------
-- Fixtures. Home (USD, Sunday weeks) holds S, who owns it, and W. X and Y are
-- strangers with no household yet.
-- ---------------------------------------------------------------------------

insert into auth.users (instance_id, id, aud, role, email) values
 ('00000000-0000-0000-0000-000000000000','51111111-1111-1111-1111-111111111111','authenticated','authenticated','s@x.com'),
 ('00000000-0000-0000-0000-000000000000','52222222-2222-2222-2222-222222222222','authenticated','authenticated','w@x.com'),
 ('00000000-0000-0000-0000-000000000000','53333333-3333-3333-3333-333333333333','authenticated','authenticated','x@x.com'),
 ('00000000-0000-0000-0000-000000000000','54444444-4444-4444-4444-444444444444','authenticated','authenticated','y@x.com');

insert into household (id, name, week_starts_on) values
 ('5aaaaaaa-0000-0000-0000-000000000001','Home',7),
 ('5aaaaaaa-0000-0000-0000-000000000099','Scratch',1);

insert into household_member (id, household_id, display_name, auth_user_id, sort_order, owns, portion_factor, created_at) values
 ('5bbbbbbb-0000-0000-0000-000000000001','5aaaaaaa-0000-0000-0000-000000000001','Simon','51111111-1111-1111-1111-111111111111',0,true,1, now() - interval '2 days'),
 ('5bbbbbbb-0000-0000-0000-000000000002','5aaaaaaa-0000-0000-0000-000000000001','Wren','52222222-2222-2222-2222-222222222222',1,false,0.75, now() - interval '1 day');

-- Vocabulary: an onion with a measure, a base price paid in that measure, and
-- an alias the household taught it.
insert into ingredient (id, household_id, canonical_name, default_unit, status, source, match_text,
  density_g_per_ml, macros) values
 ('5ccccccc-0000-0000-0000-000000000001','5aaaaaaa-0000-0000-0000-000000000001','Onion','piece','complete','seed','onion',
  0.6, '{"kcal":40}'::jsonb);
insert into ingredient_measure (id, household_id, ingredient_id, label, basis_amount) values
 ('5ddddddd-0000-0000-0000-000000000001','5aaaaaaa-0000-0000-0000-000000000001','5ccccccc-0000-0000-0000-000000000001','medium',150);
update ingredient
   set base_price_cents = 99, base_price_pack_basis_amount = 150,
       base_price_set_at = now(), base_price_store = 'TJ''s',
       base_price_measure_id = '5ddddddd-0000-0000-0000-000000000001'
 where id = '5ccccccc-0000-0000-0000-000000000001';
insert into ingredient_alias (household_id, ingredient_id, alias_text, match_text, source) values
 ('5aaaaaaa-0000-0000-0000-000000000001','5ccccccc-0000-0000-0000-000000000001','yellow onion','yellow onion','import_correction');

-- A book with a section; a sauce with a word; a bread in the section that
-- uses the onion and two blobs of the sauce; a recipe already deleted.
insert into book (id, household_id, name) values
 ('5eeeeeee-0000-0000-0000-000000000001','5aaaaaaa-0000-0000-0000-000000000001','Breads');
insert into book_section (id, household_id, book_id, name) values
 ('5eeeeeee-0000-0000-0000-000000000002','5aaaaaaa-0000-0000-0000-000000000001','5eeeeeee-0000-0000-0000-000000000001','Flat');
insert into recipe (id, household_id, title, yield_qty, yield_unit, book_id, section_id, steps) values
 ('5fffffff-0000-0000-0000-000000000001','5aaaaaaa-0000-0000-0000-000000000001','Sauce',300,'g',null,null,'[]'),
 ('5fffffff-0000-0000-0000-000000000002','5aaaaaaa-0000-0000-0000-000000000001','Bread',null,null,
  '5eeeeeee-0000-0000-0000-000000000001','5eeeeeee-0000-0000-0000-000000000002',
  '[{"tokens":[{"t":"text","s":"Chop the "},{"t":"ref","refs":["5fffffff-0000-0000-0000-0000000000a1"],"label":"onion"}]},"Bake."]'),
 ('5fffffff-0000-0000-0000-000000000003','5aaaaaaa-0000-0000-0000-000000000001','Gone',null,null,null,null,'[]');
insert into recipe_measure (id, household_id, recipe_id, label, amount, unit) values
 ('5fffffff-0000-0000-0000-0000000000b1','5aaaaaaa-0000-0000-0000-000000000001','5fffffff-0000-0000-0000-000000000001','blob',50,'g');
insert into ingredient_group (id, household_id, recipe_id) values
 ('5fffffff-0000-0000-0000-0000000000c1','5aaaaaaa-0000-0000-0000-000000000001','5fffffff-0000-0000-0000-000000000002');
insert into recipe_line_item (id, household_id, group_id, ingredient_id, quantity, unit, measure_id, sort_order) values
 ('5fffffff-0000-0000-0000-0000000000a1','5aaaaaaa-0000-0000-0000-000000000001','5fffffff-0000-0000-0000-0000000000c1',
  '5ccccccc-0000-0000-0000-000000000001',1,'piece','5ddddddd-0000-0000-0000-000000000001',0);
insert into recipe_line_item (id, household_id, group_id, sub_recipe_id, quantity, recipe_measure_id, sort_order) values
 ('5fffffff-0000-0000-0000-0000000000a2','5aaaaaaa-0000-0000-0000-000000000001','5fffffff-0000-0000-0000-0000000000c1',
  '5fffffff-0000-0000-0000-000000000001',2,'5fffffff-0000-0000-0000-0000000000b1',1);
-- Retired after they were linked: the live line still names both, which the
-- insert guards would refuse on a naive copy.
update recipe set deleted_at = now()
 where id in ('5fffffff-0000-0000-0000-000000000001','5fffffff-0000-0000-0000-000000000003');
update recipe_measure set deleted_at = now()
 where id = '5fffffff-0000-0000-0000-0000000000b1';
insert into week_plan (household_id, week_start_date) values
 ('5aaaaaaa-0000-0000-0000-000000000001','2026-11-29');

-- ---------------------------------------------------------------------------
-- 1 · W starts a household of her own, in euros, sharing Home's cookbook.
-- ---------------------------------------------------------------------------

set local role authenticated;
set local request.jwt.claims = '{"sub":"52222222-2222-2222-2222-222222222222","role":"authenticated","email":"w@x.com"}';

select is(
  (select count(*)::int from my_households()), 1,
  'before: W is in one household');
select is(
  (select owns::text || active::text from my_households()), 'falsetrue',
  'which she does not own, and is in');

do $$ begin
  perform set_config('test.new',
    create_household(' Abroad ', 'eur', '5aaaaaaa-0000-0000-0000-000000000001')::text, true);
end $$;

select throws_ok(
  $$ select create_household('Another', 'EUR', null) $$,
  '23505', 'You already have a household of your own.',
  'a second household of her own is refused');

reset role;

select is(
  (select name || ' ' || currency || ' ' || week_starts_on from household
    where id = current_setting('test.new')::uuid),
  'Abroad EUR 7',
  'the name is trimmed, the code upper-cased, and the week start carried');
select is(
  (select display_name || ' ' || owns || ' ' || portion_factor::text from household_member
    where household_id = current_setting('test.new')::uuid),
  'Wren true 0.75',
  'W is its owner, under her own name and usual portion');
select is(
  (add_household_claim(
    '{"user_id":"52222222-2222-2222-2222-222222222222","claims":{}}'::jsonb)
    -> 'claims' ->> 'household_id'),
  current_setting('test.new'),
  'the next token is stamped with the new household');

select is(
  (select cookbook_id from household where id = current_setting('test.new')::uuid),
  '5aaaaaaa-0000-0000-0000-000000000001'::uuid,
  'Abroad uses Home''s cookbook');
select is(
  (select cookbook_id from household where id = '5aaaaaaa-0000-0000-0000-000000000001'),
  '5aaaaaaa-0000-0000-0000-000000000001'::uuid,
  'and Home''s cookbook is its own');
select is(
  (select count(*)::int from ingredient where household_id = current_setting('test.new')::uuid)
  + (select count(*)::int from recipe where household_id = current_setting('test.new')::uuid),
  0, 'nothing is copied');
select is(
  (select string_agg(cents::text, ',') from ingredient_price
    where household_id = '5aaaaaaa-0000-0000-0000-000000000001' and deleted_at is null),
  '99', 'Home''s base price is a price of Home''s');

-- W, in Abroad, works in the shared cookbook.
set local role authenticated;
set local request.jwt.claims = '{"sub":"52222222-2222-2222-2222-222222222222","role":"authenticated","household_id":"__NEW__"}';
select set_config('request.jwt.claims',
  replace(current_setting('request.jwt.claims'), '__NEW__', current_setting('test.new')), true);

select is((select count(*)::int from recipe), 3, 'she reads Home''s recipes');
select is((select count(*)::int from ingredient_alias), 1, 'and its learned names');
select lives_ok(
  $$ insert into recipe (id, household_id, title, yield_qty, yield_unit) values
       ('5fffffff-0000-0000-0000-000000000004','5aaaaaaa-0000-0000-0000-000000000001','Pesto',200,'g') $$,
  'she adds a recipe to the cookbook');
select lives_ok(
  $$ insert into recipe_measure (id, household_id, recipe_id, label, amount, unit) values
       ('5fffffff-0000-0000-0000-0000000000b2','5aaaaaaa-0000-0000-0000-000000000001',
        '5fffffff-0000-0000-0000-000000000004','spoon',15,'g') $$,
  'and a word for it');
select throws_ok(
  $$ insert into recipe (household_id, title) values (current_setting('test.new')::uuid, 'Stray') $$,
  '42501', null, 'a recipe is never filed under the household instead');
select lives_ok(
  $$ update recipe set favorite = true where id = '5fffffff-0000-0000-0000-000000000002' $$,
  'she edits Home''s recipes as her own');

-- Her week is Abroad's, and plans the cookbook's recipes.
select lives_ok(
  $$ insert into week_plan (id, household_id, week_start_date) values
       ('5a99a99a-0000-0000-0000-000000000001', current_setting('test.new')::uuid, '2026-12-06');
     insert into plan_entry (household_id, week_plan_id, day_of_week, meal_slot, recipe_id) values
       (current_setting('test.new')::uuid, '5a99a99a-0000-0000-0000-000000000001', 0, 'Dinner',
        '5fffffff-0000-0000-0000-000000000002') $$,
  'she plans the bread in Abroad''s week');
select lives_ok(
  $$ insert into week_recipe_line_override (household_id, week_plan_id, recipe_id, action,
       sub_recipe_id, quantity, recipe_measure_id) values
       (current_setting('test.new')::uuid, '5a99a99a-0000-0000-0000-000000000001',
        '5fffffff-0000-0000-0000-000000000002', 'add',
        '5fffffff-0000-0000-0000-000000000004', 2, '5fffffff-0000-0000-0000-0000000000b2') $$,
  'and adds two spoons of the pesto this week, by the cookbook''s word');

-- Prices are the household's own.
select is((select count(*)::int from ingredient_price), 0,
  'she sees none of Home''s prices');
select lives_ok(
  $$ insert into ingredient_price (household_id, ingredient_id, cents, pack_basis_amount, set_at, store)
     values (current_setting('test.new')::uuid, '5ccccccc-0000-0000-0000-000000000001', 295, 150, now(), 'Lidl') $$,
  'she prices the onion in euros, for Abroad');
reset role;
insert into ingredient (id, household_id, canonical_name, default_unit, match_text) values
 ('5ccccccc-0000-0000-0000-000000000099','5aaaaaaa-0000-0000-0000-000000000099','Other','g','other');
set local role authenticated;
select throws_ok(
  $$ insert into ingredient_price (household_id, ingredient_id, cents, pack_basis_amount, set_at)
     values (current_setting('test.new')::uuid, '5ccccccc-0000-0000-0000-000000000099', 100, 100, now()) $$,
  '23503', null, 'a price names an ingredient of the household''s cookbook only');
reset role;

-- The last release writes the old columns; that becomes Home's price.
update ingredient set base_price_cents = 120, base_price_set_at = now()
 where id = '5ccccccc-0000-0000-0000-000000000001';
select is(
  (select string_agg(household_id::text || ':' || cents, ',' order by cents)
     from ingredient_price where deleted_at is null),
  '5aaaaaaa-0000-0000-0000-000000000001:120,' || current_setting('test.new') || ':295',
  'an old build''s price write lands as Home''s, and Abroad''s stays');

-- Who is here: W's latest choice was Abroad, so she is here there and not in
-- Home, which is what Home's new meals read.
select is(
  (select string_agg(h.name || ':' || m.here, ',' order by h.name)
     from household_member m join household h on h.id = m.household_id
    where m.auth_user_id = '52222222-2222-2222-2222-222222222222'
      and m.deleted_at is null),
  'Abroad:true,Home:false',
  'starting Abroad puts W there, and takes her out of Home''s new meals');
select is(
  (select here from household_member where id = '5bbbbbbb-0000-0000-0000-000000000001'),
  true, 'S, who never moved, is here at Home');
set local role authenticated;
set local request.jwt.claims = '{"sub":"51111111-1111-1111-1111-111111111111","role":"authenticated","household_id":"5aaaaaaa-0000-0000-0000-000000000001"}';
select throws_ok(
  $$ update household_member set here = true
      where id = '5bbbbbbb-0000-0000-0000-000000000002' $$,
  '42501', null, 'nobody sets it by hand: it follows where the person is');
reset role;

-- ---------------------------------------------------------------------------
-- 2 · Which household a request acts in.
-- ---------------------------------------------------------------------------

set local role authenticated;
set local request.jwt.claims = '{"sub":"52222222-2222-2222-2222-222222222222","role":"authenticated"}';
select is(current_household_id()::text, current_setting('test.new'),
  'no claim: the household she chose');
set local request.jwt.claims = '{"sub":"52222222-2222-2222-2222-222222222222","role":"authenticated","household_id":"5aaaaaaa-0000-0000-0000-000000000001"}';
select is(current_household_id(), '5aaaaaaa-0000-0000-0000-000000000001'::uuid,
  'an older token''s claim still holds while she is a member there');
select is(current_member_id(), '5bbbbbbb-0000-0000-0000-000000000002'::uuid,
  'and names her membership there');
set local request.jwt.claims = '{"sub":"52222222-2222-2222-2222-222222222222","role":"authenticated","household_id":"5aaaaaaa-0000-0000-0000-000000000099"}';
select is(current_household_id()::text, current_setting('test.new'),
  'a claim for a household she is not in is ignored');

select is(switch_household('5aaaaaaa-0000-0000-0000-000000000001'),
  '5aaaaaaa-0000-0000-0000-000000000001'::uuid, 'she switches back home');
select is(
  (select here::text from household_member where id = '5bbbbbbb-0000-0000-0000-000000000002'),
  'true', 'home for a visit, she is on Home''s new meals again');
select is(
  (select household_id from my_households() where active),
  '5aaaaaaa-0000-0000-0000-000000000001'::uuid,
  'and the list says so');
select throws_ok(
  $$ select switch_household('5aaaaaaa-0000-0000-0000-000000000099') $$,
  '42501', 'You are not in that household.',
  'a household she is not in cannot be switched to');
select is(switch_household(current_setting('test.new')::uuid)::text,
  current_setting('test.new'), 'and she switches abroad again');

-- Two phones: each sign-in keeps its own household.
set local request.jwt.claims = '{"sub":"52222222-2222-2222-2222-222222222222","role":"authenticated","session_id":"5a11a11a-0000-0000-0000-000000000001"}';
select is(switch_household('5aaaaaaa-0000-0000-0000-000000000001'),
  '5aaaaaaa-0000-0000-0000-000000000001'::uuid, 'phone one goes home');
set local request.jwt.claims = '{"sub":"52222222-2222-2222-2222-222222222222","role":"authenticated","session_id":"5a11a11a-0000-0000-0000-000000000002"}';
select is(switch_household(current_setting('test.new')::uuid)::text,
  current_setting('test.new'), 'phone two goes abroad');
reset role;
select is(
  (add_household_claim(
    '{"user_id":"52222222-2222-2222-2222-222222222222","claims":{"session_id":"5a11a11a-0000-0000-0000-000000000001"}}'::jsonb)
    -> 'claims' ->> 'household_id'),
  '5aaaaaaa-0000-0000-0000-000000000001',
  'phone one''s next token is still stamped home');
select is(
  (add_household_claim(
    '{"user_id":"52222222-2222-2222-2222-222222222222","claims":{"session_id":"5a11a11a-0000-0000-0000-000000000002"}}'::jsonb)
    -> 'claims' ->> 'household_id'),
  current_setting('test.new'),
  'phone two''s abroad');
select is(
  (add_household_claim(
    '{"user_id":"52222222-2222-2222-2222-222222222222","claims":{"session_id":"5a11a11a-0000-0000-0000-000000000003"}}'::jsonb)
    -> 'claims' ->> 'household_id'),
  current_setting('test.new'),
  'and a new sign-in starts where she chose last');
set local role authenticated;
-- A sign-in that never chose is pinned where it is by ensure_onboarded (every
-- launch), so a later choice elsewhere leaves it be.
set local request.jwt.claims = '{"sub":"52222222-2222-2222-2222-222222222222","role":"authenticated","session_id":"5a11a11a-0000-0000-0000-000000000004"}';
select is(ensure_onboarded()::text, current_setting('test.new'),
  'phone four starts abroad, and is pinned there');
set local request.jwt.claims = '{"sub":"52222222-2222-2222-2222-222222222222","role":"authenticated","session_id":"5a11a11a-0000-0000-0000-000000000001"}';
select is(switch_household('5aaaaaaa-0000-0000-0000-000000000001'),
  '5aaaaaaa-0000-0000-0000-000000000001'::uuid, 'phone one chooses home again');
set local request.jwt.claims = '{"sub":"52222222-2222-2222-2222-222222222222","role":"authenticated","session_id":"5a11a11a-0000-0000-0000-000000000004"}';
select is(current_household_id()::text, current_setting('test.new'),
  'phone four stays abroad');
set local request.jwt.claims = '{"sub":"52222222-2222-2222-2222-222222222222","role":"authenticated","session_id":"5a11a11a-0000-0000-0000-000000000002"}';
select is(switch_household(current_setting('test.new')::uuid)::text,
  current_setting('test.new'), 'and phone two makes abroad her latest again');

-- ---------------------------------------------------------------------------
-- 3 · Invites.
-- ---------------------------------------------------------------------------

set local request.jwt.claims = '{"sub":"52222222-2222-2222-2222-222222222222","role":"authenticated"}';
do $$ begin
  perform set_config('test.code_1', create_household_invite() ->> 'code', true);
  perform set_config('test.code', create_household_invite() ->> 'code', true);
end $$;
select matches(current_setting('test.code'), '^[A-Z2-9]{8}$',
  'a code is eight unambiguous characters');
select throws_ok(
  $$ select * from household_invite $$,
  '42501', null, 'the app cannot read invites');

reset role;
select is(
  (select count(*)::int from household_invite
    where household_id = current_setting('test.new')::uuid and expires_at > now()),
  1, 'a new code retires the unused one before it');
select ok(
  (select expires_at between now() + interval '47 hours' and now() + interval '49 hours'
     from household_invite where code = current_setting('test.code')),
  'a code lasts two days');

set local role authenticated;
set local request.jwt.claims = '{"sub":"53333333-3333-3333-3333-333333333333","role":"authenticated","email":"x@x.com"}';
select is(join_household('NOPE-NOPE') ->> 'error', 'unknown', 'a code that matches nothing');
select is(join_household(current_setting('test.code_1')) ->> 'error', 'expired',
  'the retired code no longer seats anyone');
select is(
  join_household(lower(substr(current_setting('test.code'), 1, 4)) || ' - ' || substr(current_setting('test.code'), 5))
    ->> 'household_id',
  current_setting('test.new'),
  'X joins, typing the code in lower case with a dash');
select is(join_household(current_setting('test.code')) ->> 'household_id',
  current_setting('test.new'), 'the same code again only puts X back there');
select is(current_household_id()::text, current_setting('test.new'),
  'X is in the household he joined');

set local request.jwt.claims = '{"sub":"54444444-4444-4444-4444-444444444444","role":"authenticated","email":"y@x.com"}';
select is(join_household(current_setting('test.code')) ->> 'error', 'used', 'a used code');

set local request.jwt.claims = '{"sub":"52222222-2222-2222-2222-222222222222","role":"authenticated"}';
select throws_ok(
  $$ select create_household_invite() $$,
  '23514', 'This household already has two people.',
  'a full household makes no codes');

reset role;
select is(
  (select sort_order::text || ' ' || owns from household_member
    where household_id = current_setting('test.new')::uuid
      and auth_user_id = '53333333-3333-3333-3333-333333333333'),
  '1 false', 'X takes the second seat and owns nothing');
-- A code left live on a household that has since filled.
insert into household_invite (household_id, code, created_by, expires_at) values
 (current_setting('test.new')::uuid, 'FULLFULL', '52222222-2222-2222-2222-222222222222', now() + interval '1 day');
insert into household_invite_miss (auth_user_id)
select '54444444-4444-4444-4444-444444444444' from generate_series(1, 8);

set local role authenticated;
set local request.jwt.claims = '{"sub":"54444444-4444-4444-4444-444444444444","role":"authenticated","email":"y@x.com"}';
select is(join_household('FULLFULL') ->> 'error', 'full', 'a full household seats no one');
select is(join_household('ZZZZZZZZ') ->> 'error', 'unknown', 'Y''s ninth miss');
select is(join_household('ZZZZZZZY') ->> 'error', 'unknown', 'Y''s tenth miss');
select is(join_household('FULLFULL') ->> 'error', 'slow_down',
  'ten misses in an hour pause Y''s joins');

-- ---------------------------------------------------------------------------
-- 4 · Leaving.
-- ---------------------------------------------------------------------------

set local request.jwt.claims = '{"sub":"53333333-3333-3333-3333-333333333333","role":"authenticated"}';
select throws_ok(
  $$ select leave_household(current_setting('test.new')::uuid) $$,
  '23514', 'This is your only household.', 'X cannot leave his only household');

set local request.jwt.claims = '{"sub":"52222222-2222-2222-2222-222222222222","role":"authenticated"}';
select throws_ok(
  $$ select leave_household(current_setting('test.new')::uuid) $$,
  '23514', 'Someone else still lives in your household.',
  'W cannot leave her own household while X lives there');
select is(leave_household('5aaaaaaa-0000-0000-0000-000000000001')::text,
  current_setting('test.new'), 'W leaves Home, and is abroad');

-- S invites her back; she gets her old member row, so old meals know her.
set local request.jwt.claims = '{"sub":"51111111-1111-1111-1111-111111111111","role":"authenticated"}';
do $$ begin
  perform set_config('test.home_code', create_household_invite() ->> 'code', true);
end $$;
set local request.jwt.claims = '{"sub":"52222222-2222-2222-2222-222222222222","role":"authenticated"}';
select is(join_household(current_setting('test.home_code')) ->> 'household_id',
  '5aaaaaaa-0000-0000-0000-000000000001', 'W rejoins Home with a code');
reset role;
select is(
  (select id from household_member
    where household_id = '5aaaaaaa-0000-0000-0000-000000000001'
      and auth_user_id = '52222222-2222-2222-2222-222222222222' and deleted_at is null),
  '5bbbbbbb-0000-0000-0000-000000000002'::uuid,
  'and has her old member row back');

-- X makes a household of his own (the starter vocabulary), then leaves it:
-- it goes with him, and he may make another.
set local role authenticated;
set local request.jwt.claims = '{"sub":"53333333-3333-3333-3333-333333333333","role":"authenticated","email":"x@x.com"}';
do $$ begin
  perform set_config('test.x_own', create_household('Mine', 'USD', null)::text, true);
end $$;
select throws_ok(
  $$ select create_household('Theirs', 'USD', '5aaaaaaa-0000-0000-0000-000000000001') $$,
  '23505', null, 'X already owns one');
select is(leave_household(current_setting('test.x_own')::uuid)::text,
  current_setting('test.new'), 'X leaves his own, and is back abroad');
select lives_ok(
  $$ select create_household('Mine again', 'GBP', null) $$,
  'with it gone he may make another');

-- ---------------------------------------------------------------------------
-- 5 · The currency column: chosen once, a three-letter code.
-- ---------------------------------------------------------------------------

set local role authenticated;
set local request.jwt.claims = '{"sub":"52222222-2222-2222-2222-222222222222","role":"authenticated","household_id":"5aaaaaaa-0000-0000-0000-000000000001"}';
select throws_ok(
  $$ update household set currency = 'GBP' where id = '5aaaaaaa-0000-0000-0000-000000000001' $$,
  '42501', null, 'nobody changes a household''s currency: it is chosen when it is made');
reset role;
select throws_ok(
  $$ update household set currency = 'eu' where id = '5aaaaaaa-0000-0000-0000-000000000001' $$,
  '23514', null, 'and it is always a three-letter code');

select * from finish();
rollback;
