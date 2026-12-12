-- pgTAP: Start a household and Join with a code, each one transaction (0063).
--
-- What is defended here:
--   * START: a fresh household with its own family and the starter
--     ingredients; the caller leaves every other home, keeps their usual
--     portion, and lives in the new one; the last one out of a home deletes
--     it, and of a household's last home deletes the household and its key;
--   * JOIN: the caller leaves every home of their old household; a code for
--     a home of their own household leaves nothing; a code that matches
--     nothing is counted and answers null, ten an hour pause joins; used and
--     full codes refuse and change nothing;
--   * ONE TRANSACTION: a failure halfway through either leaves everything as
--     it was;
--   * my_household() marks the caller's own member rows `me`;
--   * only `authenticated` may call either.
--
-- Run by `supabase test db`.

begin;
select plan(42);

-- Fixtures. Oak (A, B) and Lis (A) are two homes of one household; Pine (C)
-- is another household. D has none.
insert into auth.users (instance_id, id, aud, role, email) values
 ('00000000-0000-0000-0000-000000000000','d1111111-1111-1111-1111-111111111111','authenticated','authenticated','a@sj.test'),
 ('00000000-0000-0000-0000-000000000000','d2222222-2222-2222-2222-222222222222','authenticated','authenticated','b@sj.test'),
 ('00000000-0000-0000-0000-000000000000','d3333333-3333-3333-3333-333333333333','authenticated','authenticated','c@sj.test'),
 ('00000000-0000-0000-0000-000000000000','d4444444-4444-4444-4444-444444444444','authenticated','authenticated','d@sj.test');

insert into household (id, name, created_at) values
 ('d0aaaaaa-0000-0000-0000-000000000001','Oak', now() - interval '3 days'),
 ('d0aaaaaa-0000-0000-0000-000000000003','Pine', now() - interval '3 days');
insert into household (id, name, cookbook_id, created_at) values
 ('d0aaaaaa-0000-0000-0000-000000000002','Lis','d0aaaaaa-0000-0000-0000-000000000001', now() - interval '2 days');

insert into household_member (id, household_id, display_name, auth_user_id, sort_order, portion_factor, here, created_at) values
 ('d0bbbbbb-0000-0000-0000-000000000001','d0aaaaaa-0000-0000-0000-000000000001','Ann','d1111111-1111-1111-1111-111111111111',0,0.5,true, now() - interval '3 days'),
 ('d0bbbbbb-0000-0000-0000-000000000002','d0aaaaaa-0000-0000-0000-000000000001','Ben','d2222222-2222-2222-2222-222222222222',1,1,true, now() - interval '3 days'),
 ('d0bbbbbb-0000-0000-0000-000000000003','d0aaaaaa-0000-0000-0000-000000000002','Ann','d1111111-1111-1111-1111-111111111111',0,0.5,false, now() - interval '2 days'),
 ('d0bbbbbb-0000-0000-0000-000000000004','d0aaaaaa-0000-0000-0000-000000000003','Cy','d3333333-3333-3333-3333-333333333333',0,1,true, now() - interval '3 days');

-- Oak's household has a Claude key.
select claude_key_store('d0aaaaaa-0000-0000-0000-000000000001', 'sealed', 'k1', 'ab12');

-- ---------------------------------------------------------------------------
-- 0 · Who may call them.
-- ---------------------------------------------------------------------------

select ok(has_function_privilege('authenticated', f, 'execute'), 'authenticated may call ' || f)
  from unnest(array['start_new_household(text, text)', 'join_other_household(text)']) as f;
select ok(not has_function_privilege('anon', f, 'execute'), 'anon may not call ' || f)
  from unnest(array['start_new_household(text, text)', 'join_other_household(text)']) as f;

-- Every deliberate refusal raises one of the four codes the app shows as a
-- sentence (22023, 23505, 23514, 42501); the ones below, and in each section.
set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated"}';
select throws_ok($$ select start_new_household('X', 'USD') $$, '42501',
  'Sign in to start a household.', 'a start with no person is refused as 42501');
select throws_ok($$ select join_other_household('ABCDEFGH') $$, '42501',
  'Sign in to join a household.', 'and so is a join');
reset role;

-- ---------------------------------------------------------------------------
-- 1 · my_household() marks the caller's own rows.
-- ---------------------------------------------------------------------------

set local role authenticated;
set local request.jwt.claims = '{"sub":"d1111111-1111-1111-1111-111111111111","role":"authenticated","household_id":"d0aaaaaa-0000-0000-0000-000000000001"}';
select is(
  (select string_agg(h ->> 'name' || ':' || (m ->> 'name') || ':' || (m ->> 'me'), ',')
     from jsonb_array_elements(my_household() -> 'homes') h,
          jsonb_array_elements(h -> 'members') m),
  'Oak:Ann:true,Oak:Ben:false,Lis:Ann:true',
  'Ann''s rows in both homes are hers; Ben''s is not');

-- ---------------------------------------------------------------------------
-- 2 · Start: a failure halfway changes nothing.
-- ---------------------------------------------------------------------------

reset role;
create function sj_boom() returns trigger language plpgsql as $$
begin
  raise exception 'boom';
end $$;
create trigger sj_boom before update of deleted_at on household
  for each row when (new.name in ('Lis', 'Solo')) execute function sj_boom();

set local role authenticated;
set local request.jwt.claims = '{"sub":"d1111111-1111-1111-1111-111111111111","role":"authenticated","household_id":"d0aaaaaa-0000-0000-0000-000000000001"}';
select throws_ok(
  $$ select start_new_household('Fresh', 'EUR') $$,
  'P0001', 'boom', 'a start that fails as it closes Lis is refused');
reset role;
select is(
  (select count(*)::int from household where name = 'Fresh'), 0,
  'and no new home is left behind');
select is(
  (select count(*)::int from household_member
    where auth_user_id = 'd1111111-1111-1111-1111-111111111111' and deleted_at is null),
  2, 'and Ann is still in Oak and Lis');
select is(
  (select count(*)::int from household where name = 'Lis' and deleted_at is null), 1,
  'and Lis still stands');

-- ---------------------------------------------------------------------------
-- 3 · Start.
-- ---------------------------------------------------------------------------

drop trigger sj_boom on household;
create trigger sj_boom before update of deleted_at on household
  for each row when (new.name = 'Solo') execute function sj_boom();

set local role authenticated;
set local request.jwt.claims = '{"sub":"d1111111-1111-1111-1111-111111111111","role":"authenticated","household_id":"d0aaaaaa-0000-0000-0000-000000000001"}';
select throws_ok($$ select start_new_household('  ', 'EUR') $$, '22023', 'A home needs a name.',
  'a home needs a name');
select throws_ok($$ select start_new_household('Fresh', 'euro') $$, '22023', null,
  'and a currency code');
do $$ begin
  perform set_config('test.fresh', start_new_household(' Fresh ', 'eur')::text, true);
end $$;
reset role;

select is(
  (select name || ' ' || currency || ' ' || (cookbook_id = id) from household
    where id = current_setting('test.fresh')::uuid),
  'Fresh EUR true', 'Ann starts Fresh, in euros, with a household of its own');
select is(
  (select count(*)::int from family
    where id = current_setting('test.fresh')::uuid and deleted_at is null),
  1, 'a fresh family under the home''s id');
select is(
  (select count(*)::int from ingredient where household_id = current_setting('test.fresh')::uuid),
  (select count(*)::int from ingredient i join household t on t.id = i.household_id
    where t.is_template and t.deleted_at is null and i.deleted_at is null
      and i.source is distinct from 'manual'),
  'with the starter ingredients');
select is(
  (select string_agg(h.name || ':' || (m.deleted_at is null) || ':' || m.here || ':' || m.portion_factor,
                     ',' order by h.name)
     from household_member m join household h on h.id = m.household_id
    where m.auth_user_id = 'd1111111-1111-1111-1111-111111111111'),
  'Fresh:true:true:0.50,Lis:false:false:0.50,Oak:false:false:0.50',
  'she left Oak and Lis, lives in Fresh, and keeps her usual portion');
select is(
  (select string_agg(name || ':' || (deleted_at is not null), ',' order by name)
     from household where name in ('Oak', 'Lis')),
  'Lis:true,Oak:false',
  'Lis, which she was last out of, is deleted; Oak stays for Ben');
select is(
  (select (deleted_at is null) || ':' || ai_key_state from family
    where id = 'd0aaaaaa-0000-0000-0000-000000000001'),
  'true:set', 'Oak''s household and its key stay too');
select is(
  (add_household_claim('{"user_id":"d1111111-1111-1111-1111-111111111111","claims":{}}'::jsonb)
     -> 'claims' ->> 'household_id'),
  current_setting('test.fresh'), 'her next token names Fresh');

-- Ben, last out of the household, takes it and its key with him.
set local role authenticated;
set local request.jwt.claims = '{"sub":"d2222222-2222-2222-2222-222222222222","role":"authenticated","household_id":"d0aaaaaa-0000-0000-0000-000000000001"}';
do $$ begin
  perform set_config('test.solo', start_new_household('Solo', 'USD')::text, true);
end $$;
reset role;
select is(
  (select (h.deleted_at is not null) || ':' || (f.deleted_at is not null) || ':' || f.ai_key_state
     from household h join family f on f.id = h.cookbook_id
    where h.id = 'd0aaaaaa-0000-0000-0000-000000000001'),
  'true:true:none', 'Ben, last out, deletes Oak and its household, and clears the key');
select is(
  (select count(*)::int from vault.secrets
    where name = 'claude_key:d0aaaaaa-0000-0000-0000-000000000001'),
  0, 'the key leaves Vault');

-- ---------------------------------------------------------------------------
-- 4 · Join: refusals.
-- ---------------------------------------------------------------------------

set local role authenticated;
set local request.jwt.claims = '{"sub":"d4444444-4444-4444-4444-444444444444","role":"authenticated"}';
select is(join_other_household('NOPE-NOPE'), null::uuid, 'a code that matches nothing answers null');
reset role;
select is(
  (select count(*)::int from household_invite_miss
    where auth_user_id = 'd4444444-4444-4444-4444-444444444444'),
  1, 'and is counted');

-- A live code on Pine, which then fills.
insert into household_invite (household_id, code, created_by, expires_at) values
 ('d0aaaaaa-0000-0000-0000-000000000003', 'PINEFULL', 'd3333333-3333-3333-3333-333333333333', now() + interval '1 day'),
 ('d0aaaaaa-0000-0000-0000-000000000003', 'PINEUSED', 'd3333333-3333-3333-3333-333333333333', now() + interval '1 day'),
 ('d0aaaaaa-0000-0000-0000-000000000003', 'PINEOLDX', 'd3333333-3333-3333-3333-333333333333', now() - interval '1 minute');
update household_invite set used_at = now(), used_by = 'd3333333-3333-3333-3333-333333333333'
 where code = 'PINEUSED';

set local role authenticated;
set local request.jwt.claims = '{"sub":"d4444444-4444-4444-4444-444444444444","role":"authenticated"}';
select throws_ok($$ select join_other_household('PINEUSED') $$, '23514',
  'That code has been used. Ask for a new one.', 'a used code refuses');
select throws_ok($$ select join_other_household('PINEOLDX') $$, '23514',
  'That code has expired. Ask for a new one.', 'an expired code refuses');

-- ---------------------------------------------------------------------------
-- 5 · Join another household.
-- ---------------------------------------------------------------------------

set local request.jwt.claims = '{"sub":"d1111111-1111-1111-1111-111111111111","role":"authenticated"}';
select is(
  join_other_household('pine-full'), 'd0aaaaaa-0000-0000-0000-000000000003'::uuid,
  'Ann joins Pine, typing the code in lower case with a dash');
reset role;
select is(
  (select string_agg(h.name || ':' || (m.deleted_at is null) || ':' || m.here, ',' order by h.name)
     from household_member m join household h on h.id = m.household_id
    where m.auth_user_id = 'd1111111-1111-1111-1111-111111111111' and h.name in ('Fresh', 'Pine')),
  'Fresh:false:false,Pine:true:true', 'she left Fresh and lives in Pine');
select is(
  (select (h.deleted_at is not null) || ':' || (f.deleted_at is not null)
     from household h join family f on f.id = h.cookbook_id
    where h.id = current_setting('test.fresh')::uuid),
  'true:true', 'Fresh, which she was last out of, goes with its household');
select is(
  (select used_by from household_invite where code = 'PINEFULL'),
  'd1111111-1111-1111-1111-111111111111'::uuid, 'and the code is used');

update household_invite set used_at = null, used_by = null where code = 'PINEFULL';
set local role authenticated;
set local request.jwt.claims = '{"sub":"d4444444-4444-4444-4444-444444444444","role":"authenticated"}';
select throws_ok($$ select join_other_household('PINEFULL') $$, '23514',
  'That home already has two people.', 'a full home refuses');
reset role;
select is(
  (select count(*)::int from household_member
    where auth_user_id = 'd4444444-4444-4444-4444-444444444444'),
  0, 'and D is still nowhere');

-- ---------------------------------------------------------------------------
-- 6 · A code for a home of your own household leaves nothing.
-- ---------------------------------------------------------------------------

set local role authenticated;
set local request.jwt.claims = '{"sub":"d3333333-3333-3333-3333-333333333333","role":"authenticated"}';
do $$ begin
  perform set_config('test.cabin',
    create_household('Cabin', 'USD', 'd0aaaaaa-0000-0000-0000-000000000003')::text, true);
  perform set_config('test.cabin_code',
    create_household_invite(current_setting('test.cabin')::uuid) ->> 'code', true);
end $$;
set local request.jwt.claims = '{"sub":"d1111111-1111-1111-1111-111111111111","role":"authenticated"}';
select is(join_other_household(current_setting('test.cabin_code'))::text,
  current_setting('test.cabin'), 'Ann, in Pine, joins Cabin, another home of Pine''s household');
reset role;
select is(
  (select string_agg(h.name || ':' || (m.deleted_at is null) || ':' || m.here, ',' order by h.name)
     from household_member m join household h on h.id = m.household_id
    where m.auth_user_id = 'd1111111-1111-1111-1111-111111111111'
      and h.name in ('Cabin', 'Pine')),
  'Cabin:true:true,Pine:true:false', 'she leaves nothing: still in Pine, and lives in Cabin');

-- ---------------------------------------------------------------------------
-- 7 · Join: a failure halfway changes nothing; then the join itself.
-- ---------------------------------------------------------------------------

set local role authenticated;
set local request.jwt.claims = '{"sub":"d3333333-3333-3333-3333-333333333333","role":"authenticated"}';
do $$ begin
  perform set_config('test.barn',
    create_household('Barn', 'USD', 'd0aaaaaa-0000-0000-0000-000000000003')::text, true);
  perform set_config('test.barn_code',
    create_household_invite(current_setting('test.barn')::uuid) ->> 'code', true);
end $$;
set local request.jwt.claims = '{"sub":"d2222222-2222-2222-2222-222222222222","role":"authenticated"}';
select throws_ok(
  format('select join_other_household(%L)', current_setting('test.barn_code')),
  'P0001', 'boom', 'a join that fails as it closes Solo is refused');
reset role;
select is(
  (select count(*)::int from household_member
    where household_id = current_setting('test.barn')::uuid
      and auth_user_id = 'd2222222-2222-2222-2222-222222222222'),
  0, 'Ben was never seated in Barn');
select is(
  (select used_at is null from household_invite where code = current_setting('test.barn_code')),
  true, 'the code is still unused');
select is(
  (select (deleted_at is null)::text from household where id = current_setting('test.solo')::uuid),
  'true', 'and Solo still stands, with Ben in it');

drop trigger sj_boom on household;
set local role authenticated;
set local request.jwt.claims = '{"sub":"d2222222-2222-2222-2222-222222222222","role":"authenticated"}';
select is(join_other_household(current_setting('test.barn_code'))::text,
  current_setting('test.barn'), 'Ben joins Barn');
reset role;
select is(
  (select (h.deleted_at is not null) || ':' || (f.deleted_at is not null)
     from household h join family f on f.id = h.cookbook_id
    where h.id = current_setting('test.solo')::uuid),
  'true:true', 'and Solo, which he was last out of, goes with its household');
select is(
  (select count(distinct h.cookbook_id)::int
     from household_member m join household h on h.id = m.household_id
    where m.auth_user_id in ('d1111111-1111-1111-1111-111111111111',
                             'd2222222-2222-2222-2222-222222222222',
                             'd3333333-3333-3333-3333-333333333333')
      and m.deleted_at is null),
  1, 'Ann, Ben and Cy are each in exactly one household, the same one');

-- ---------------------------------------------------------------------------
-- 8 · The pause.
-- ---------------------------------------------------------------------------

insert into household_invite_miss (auth_user_id)
select 'd4444444-4444-4444-4444-444444444444' from generate_series(1, 9);
set local role authenticated;
set local request.jwt.claims = '{"sub":"d4444444-4444-4444-4444-444444444444","role":"authenticated"}';
select throws_ok($$ select join_other_household('PINEFULL') $$, '23514',
  'Too many codes didn''t match. Try again in an hour.',
  'ten misses in an hour pause joins');
reset role;

select * from finish();
rollback;
