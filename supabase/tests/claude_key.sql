-- pgTAP: a household's Claude key and the `family` row that holds it (0063).
--
-- What is defended here:
--   * CLOSED: `family` (every column, the four key columns by name),
--     `vault.secrets`, `vault.decrypted_secrets` and Vault's write functions
--     are unreachable by `authenticated` and `anon`; the four claude_key_*
--     doors run for `service_role` only;
--   * THE DOORS: a store writes one Vault secret per household and replaces
--     it in place; a mark records what the last call learned; a clear deletes
--     the secret; my_household() shows the status and last four and never
--     the ciphertext or its Vault id;
--   * THE SHAPE: a status names a key it has, and an unknown status refuses;
--   * THE BACKFILL: every home has its household, under the cookbook id, and
--     a home made on its own starts one.
--
-- Run by `supabase test db`.

begin;
select plan(65);

insert into auth.users (instance_id, id, aud, role, email) values
 ('00000000-0000-0000-0000-000000000000','c1111111-1111-1111-1111-111111111111','authenticated','authenticated','k@x.com');
insert into household (id, name) values
 ('c0aaaaaa-0000-0000-0000-000000000001','Keyed');
insert into household_member (id, household_id, display_name, auth_user_id) values
 ('c0bbbbbb-0000-0000-0000-000000000001','c0aaaaaa-0000-0000-0000-000000000001','Kim','c1111111-1111-1111-1111-111111111111');

-- ---------------------------------------------------------------------------
-- 1 · Closed to clients.
-- ---------------------------------------------------------------------------

select ok(not has_table_privilege(r, 'family', p),
  r || ' has no ' || p || ' on family')
  from unnest(array['authenticated', 'anon']) as r,
       unnest(array['select', 'insert', 'update', 'delete', 'references',
                    'truncate', 'trigger']) as p
 order by r, p;

select ok(not has_column_privilege(r, 'family', c, 'select'),
  r || ' cannot read family.' || c)
  from unnest(array['authenticated', 'anon']) as r,
       unnest(array['ai_key_secret_id', 'ai_key_kek_id', 'ai_key_last4',
                    'ai_key_state']) as c
 order by r, c;

select ok(not has_table_privilege(r, t, 'select'),
  r || ' cannot read ' || t)
  from unnest(array['authenticated', 'anon']) as r,
       unnest(array['vault.secrets', 'vault.decrypted_secrets']) as t
 order by r, t;

select ok(not has_function_privilege(r, f, 'execute'),
  r || ' cannot run ' || f)
  from unnest(array['authenticated', 'anon']) as r,
       unnest(array['vault.create_secret(text, text, text, uuid)',
                    'vault.update_secret(uuid, text, text, text, uuid)',
                    'claude_key_sealed(uuid)',
                    'claude_key_store(uuid, text, text, text)',
                    'claude_key_mark(uuid, text)',
                    'claude_key_clear(uuid)']) as f
 where r = 'authenticated' or f like 'claude_key%'
 order by r, f;

select ok(has_function_privilege('service_role', f, 'execute'),
  'service_role runs ' || f)
  from unnest(array['claude_key_sealed(uuid)',
                    'claude_key_store(uuid, text, text, text)',
                    'claude_key_mark(uuid, text)',
                    'claude_key_clear(uuid)']) as f
 order by f;

set local role authenticated;
set local request.jwt.claims = '{"sub":"c1111111-1111-1111-1111-111111111111","role":"authenticated","household_id":"c0aaaaaa-0000-0000-0000-000000000001"}';
select throws_ok($$ select * from family $$, '42501', null,
  'a member cannot read even their own household''s row');
select throws_ok($$ select decrypted_secret from vault.decrypted_secrets $$,
  '42501', null, 'nor Vault');
select is(my_household() -> 'key', '{"state":"none","last4":null}'::jsonb,
  'my_household(): no key yet');
reset role;

-- ---------------------------------------------------------------------------
-- 2 · The doors, as the edge functions call them.
-- ---------------------------------------------------------------------------

set local role service_role;
select lives_ok(
  $$ select claude_key_store('c0aaaaaa-0000-0000-0000-000000000001', 'iv.cipher.one', 'k1', 'ab12') $$,
  'a sealed key is stored');
select is(
  (select row(sealed, kek_id, state, last4)::text
     from claude_key_sealed('c0aaaaaa-0000-0000-0000-000000000001')),
  '(iv.cipher.one,k1,set,ab12)', 'and read back sealed, with its KEK id');
select lives_ok(
  $$ select claude_key_store('c0aaaaaa-0000-0000-0000-000000000001', 'iv.cipher.two', 'k2', 'cd34') $$,
  'a new key, or a re-seal under the current KEK, replaces it');
reset role;

select is(
  (select count(*)::int from vault.secrets
    where name = 'claude_key:c0aaaaaa-0000-0000-0000-000000000001'),
  1, 'in place: one Vault secret per household');
select is(
  (select decrypted_secret from vault.decrypted_secrets ds
     join family f on f.ai_key_secret_id = ds.id
    where f.id = 'c0aaaaaa-0000-0000-0000-000000000001'),
  'iv.cipher.two', 'holding the latest ciphertext');
select is(
  (select secret <> 'iv.cipher.two' from vault.secrets
    where name = 'claude_key:c0aaaaaa-0000-0000-0000-000000000001'),
  true, 'which Vault itself encrypts at rest');

select set_config('test.secret_id', (select ai_key_secret_id::text from family
  where id = 'c0aaaaaa-0000-0000-0000-000000000001'), true);

set local role authenticated;
set local request.jwt.claims = '{"sub":"c1111111-1111-1111-1111-111111111111","role":"authenticated","household_id":"c0aaaaaa-0000-0000-0000-000000000001"}';
select is(my_household() -> 'key', '{"state":"set","last4":"cd34"}'::jsonb,
  'my_household(): set, ending cd34');
select is(
  my_household()::text ~ ('iv\.cipher|k2|' || current_setting('test.secret_id')),
  false, 'and nothing of the ciphertext, the KEK id or the Vault id');
reset role;

set local role service_role;
select lives_ok(
  $$ select claude_key_mark('c0aaaaaa-0000-0000-0000-000000000001', 'refused') $$,
  'Anthropic refused it');
select is((select state from claude_key_sealed('c0aaaaaa-0000-0000-0000-000000000001')),
  'refused', 'the status says so');
select lives_ok(
  $$ select claude_key_mark('c0aaaaaa-0000-0000-0000-000000000001', 'unreadable') $$,
  'no KEK opens it');
select is(
  (select state || ':' || (sealed is not null) from claude_key_sealed('c0aaaaaa-0000-0000-0000-000000000001')),
  'unreadable:true', 'paste it again; the ciphertext stays until a new key replaces it');
select throws_ok(
  $$ select claude_key_mark('c0aaaaaa-0000-0000-0000-000000000001', 'none') $$,
  '22023', null, 'none is reached only by clearing');
select lives_ok(
  $$ select claude_key_clear('c0aaaaaa-0000-0000-0000-000000000001') $$,
  'Remove');
reset role;

select is(
  (select count(*)::int from vault.secrets
    where name = 'claude_key:c0aaaaaa-0000-0000-0000-000000000001'),
  0, 'the secret leaves Vault');
select is(
  (select row(ai_key_secret_id, ai_key_kek_id, ai_key_last4, ai_key_state)::text
     from family where id = 'c0aaaaaa-0000-0000-0000-000000000001'),
  '(,,,none)', 'and the household reads none');

set local role service_role;
select lives_ok(
  $$ select claude_key_mark('c0aaaaaa-0000-0000-0000-000000000001', 'no_credit') $$,
  'a mark with no key stored');
select is((select state from claude_key_sealed('c0aaaaaa-0000-0000-0000-000000000001')),
  'none', 'leaves it at none');
select throws_ok(
  $$ select claude_key_store('c0aaaaaa-0000-0000-0000-0000000000ff', 'x', 'k1', 'abcd') $$,
  '42704', null, 'a store names a household that exists');
reset role;

select throws_ok(
  $$ update family set ai_key_state = 'set' where id = 'c0aaaaaa-0000-0000-0000-000000000001' $$,
  '23514', null, 'a status of set needs a key');

-- ---------------------------------------------------------------------------
-- 3 · Every home has its household.
-- ---------------------------------------------------------------------------

select is(
  (select count(*)::int from household h
    left join family f on f.id = h.cookbook_id where f.id is null),
  0, 'every home belongs to a household');
select is(
  (select cookbook_id from household where id = 'c0aaaaaa-0000-0000-0000-000000000001'),
  'c0aaaaaa-0000-0000-0000-000000000001'::uuid,
  'a home made on its own starts a household under its own id');

select * from finish();
rollback;
