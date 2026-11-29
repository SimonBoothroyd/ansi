-- pgTAP: a person's own household, invites, switching and leaving (0062).
--
-- What is defended here:
--   * CREATE: one owned household per person; a fork copies the vocabulary
--     and the recipes under fresh ids, re-pointing every reference (a step's
--     ref chips, a component line, a recipe's word, a book and section),
--     keeping tombstones as tombstones, carrying the week start and leaving
--     weeks behind; a base price crosses only when the currency matches;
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
select plan(75);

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
-- 1 · W forks Home into a household of her own, in euros.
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
  (select count(*)::int from ingredient where household_id = current_setting('test.new')::uuid),
  (select count(*)::int from ingredient where household_id = '5aaaaaaa-0000-0000-0000-000000000001'),
  'every ingredient is copied');
select is(
  (select source from ingredient_alias where household_id = current_setting('test.new')::uuid),
  'import_correction',
  'the household''s own alias comes too (it is hers, not the template''s)');
select is(
  (select im.ingredient_id from ingredient_measure im
    where im.household_id = current_setting('test.new')::uuid),
  fork_id(current_setting('test.new')::uuid, '5ccccccc-0000-0000-0000-000000000001'),
  'a measure points at the copied ingredient');
select ok(
  (select base_price_cents is null and base_price_measure_id is null
      and base_price_store is null and base_price_set_at is null
     from ingredient where household_id = current_setting('test.new')::uuid),
  'a dollar base price does not cross into a euro household');
select is(
  (select density_g_per_ml::text || ' ' || (macros ->> 'kcal') from ingredient
    where household_id = current_setting('test.new')::uuid),
  '0.6 40',
  'the row''s facts do');

select is(
  (select count(*)::int from recipe where household_id = current_setting('test.new')::uuid),
  3, 'every recipe is copied, the deleted one included');
select is(
  (select count(*)::int from recipe
    where household_id = current_setting('test.new')::uuid and deleted_at is not null),
  2, 'and the two deleted ones stay deleted');
select ok(
  (select deleted_at is not null from recipe_measure
    where household_id = current_setting('test.new')::uuid),
  'a retired recipe word stays retired');
select is(
  (select book_id::text || ' ' || section_id::text from recipe
    where id = fork_id(current_setting('test.new')::uuid, '5fffffff-0000-0000-0000-000000000002')),
  fork_id(current_setting('test.new')::uuid, '5eeeeeee-0000-0000-0000-000000000001')::text || ' ' ||
  fork_id(current_setting('test.new')::uuid, '5eeeeeee-0000-0000-0000-000000000002')::text,
  'the bread sits in the copied book and section');
select is(
  (select sub_recipe_id::text || ' ' || recipe_measure_id::text || ' ' || group_id::text
     from recipe_line_item
    where id = fork_id(current_setting('test.new')::uuid, '5fffffff-0000-0000-0000-0000000000a2')),
  fork_id(current_setting('test.new')::uuid, '5fffffff-0000-0000-0000-000000000001')::text || ' ' ||
  fork_id(current_setting('test.new')::uuid, '5fffffff-0000-0000-0000-0000000000b1')::text || ' ' ||
  fork_id(current_setting('test.new')::uuid, '5fffffff-0000-0000-0000-0000000000c1')::text,
  'a component line names the copied sauce, its word and its group');
select is(
  (select ingredient_id::text || ' ' || measure_id::text from recipe_line_item
    where id = fork_id(current_setting('test.new')::uuid, '5fffffff-0000-0000-0000-0000000000a1')),
  fork_id(current_setting('test.new')::uuid, '5ccccccc-0000-0000-0000-000000000001')::text || ' ' ||
  fork_id(current_setting('test.new')::uuid, '5ddddddd-0000-0000-0000-000000000001')::text,
  'an ingredient line names the copied row and measure');
select is(
  (select steps -> 0 -> 'tokens' -> 1 -> 'refs' ->> 0 from recipe
    where id = fork_id(current_setting('test.new')::uuid, '5fffffff-0000-0000-0000-000000000002')),
  fork_id(current_setting('test.new')::uuid, '5fffffff-0000-0000-0000-0000000000a1')::text,
  'a step''s chip points at the copied line');
select is(
  (select (steps -> 0 -> 'tokens' -> 0 ->> 's') || '|' || (steps ->> 1) from recipe
    where id = fork_id(current_setting('test.new')::uuid, '5fffffff-0000-0000-0000-000000000002')),
  'Chop the |Bake.',
  'text tokens and a plain-string step pass through');
select is(
  (select count(*)::int from week_plan where household_id = current_setting('test.new')::uuid),
  0, 'weeks stay behind');
select is(
  (select count(*)::int from recipe where household_id = '5aaaaaaa-0000-0000-0000-000000000001'),
  3, 'and Home is untouched');

-- Same currency: the price, its store and its measure come across.
select lives_ok(
  $$ select fork_household_contents('5aaaaaaa-0000-0000-0000-000000000001',
       '5aaaaaaa-0000-0000-0000-000000000099', true) $$,
  'a fork into a same-currency household runs');
select is(
  (select base_price_cents::text || ' ' || base_price_store || ' ' || base_price_measure_id::text
     from ingredient where household_id = '5aaaaaaa-0000-0000-0000-000000000099'),
  '99 TJ''s ' || fork_id('5aaaaaaa-0000-0000-0000-000000000099', '5ddddddd-0000-0000-0000-000000000001')::text,
  'and keeps the base price, re-pointed at its copied measure');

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
-- 5 · The currency column.
-- ---------------------------------------------------------------------------

set local request.jwt.claims = '{"sub":"52222222-2222-2222-2222-222222222222","role":"authenticated","household_id":"5aaaaaaa-0000-0000-0000-000000000001"}';
update household set currency = 'GBP' where id = '5aaaaaaa-0000-0000-0000-000000000001';
reset role;
select is(
  (select currency from household where id = '5aaaaaaa-0000-0000-0000-000000000001'),
  'GBP', 'a member may set the household''s currency');
select throws_ok(
  $$ update household set currency = 'eu' where id = '5aaaaaaa-0000-0000-0000-000000000001' $$,
  '23514', null, 'and it is always a three-letter code');

-- ---------------------------------------------------------------------------
-- 6 · The fork names every column it copies. A column added to one of these
--     tables must be added to fork_household_contents() (0062), or a new
--     household silently loses it. Update the list here in the same change.
-- ---------------------------------------------------------------------------

select is(
  (select string_agg(column_name, ',' order by column_name)
     from information_schema.columns
    where table_schema = 'public' and table_name = 'book'),
  'created_at,deleted_at,household_id,id,name,sort_order,updated_at',
  'book: every column is one fork_household_contents() copies');
select is(
  (select string_agg(column_name, ',' order by column_name)
     from information_schema.columns
    where table_schema = 'public' and table_name = 'book_section'),
  'book_id,created_at,deleted_at,household_id,id,name,sort_order,updated_at',
  'book_section: every column is one fork_household_contents() copies');
select is(
  (select string_agg(column_name, ',' order by column_name)
     from information_schema.columns
    where table_schema = 'public' and table_name = 'ingredient'),
  'allowed_units,base_price_cents,base_price_measure_id,base_price_pack_amount,base_price_pack_basis_amount,base_price_pack_unit,base_price_set_at,base_price_store,canonical_name,category,created_at,default_unit,deleted_at,density_amount,density_g_per_ml,density_unit,density_weighs_amount,density_weighs_unit,household_id,id,macros,macros_basis,match_text,piece_basis_amount,piece_source,source,source_edited,source_label,source_score,status,updated_at',
  'ingredient: every column is one fork_household_contents() copies');
select is(
  (select string_agg(column_name, ',' order by column_name)
     from information_schema.columns
    where table_schema = 'public' and table_name = 'ingredient_alias'),
  'alias_text,created_at,deleted_at,household_id,id,ingredient_id,match_text,source,updated_at',
  'ingredient_alias: every column is one fork_household_contents() copies');
select is(
  (select string_agg(column_name, ',' order by column_name)
     from information_schema.columns
    where table_schema = 'public' and table_name = 'ingredient_group'),
  'created_at,deleted_at,household_id,id,name,recipe_id,sort_order,updated_at',
  'ingredient_group: every column is one fork_household_contents() copies');
select is(
  (select string_agg(column_name, ',' order by column_name)
     from information_schema.columns
    where table_schema = 'public' and table_name = 'ingredient_measure'),
  'basis_amount,created_at,deleted_at,household_id,id,ingredient_id,label,sort_order,source,updated_at',
  'ingredient_measure: every column is one fork_household_contents() copies');
select is(
  (select string_agg(column_name, ',' order by column_name)
     from information_schema.columns
    where table_schema = 'public' and table_name = 'recipe'),
  'book_id,cook_time_seconds,created_at,deleted_at,favorite,freezable,freezer_days,household_id,id,keeps_for_days,section_id,servings_base,steps,title,total_time_seconds,updated_at,yield_qty,yield_qty_2,yield_unit,yield_unit_2',
  'recipe: every column is one fork_household_contents() copies');
select is(
  (select string_agg(column_name, ',' order by column_name)
     from information_schema.columns
    where table_schema = 'public' and table_name = 'recipe_line_item'),
  'created_at,deleted_at,group_id,household_id,id,ingredient_id,measure_id,note,optional,quantity,recipe_measure_id,sort_order,sub_recipe_id,unit,updated_at',
  'recipe_line_item: every column is one fork_household_contents() copies');
select is(
  (select string_agg(column_name, ',' order by column_name)
     from information_schema.columns
    where table_schema = 'public' and table_name = 'recipe_measure'),
  'amount,created_at,deleted_at,household_id,id,label,recipe_id,sort_order,unit,updated_at',
  'recipe_measure: every column is one fork_household_contents() copies');

select * from finish();
rollback;
