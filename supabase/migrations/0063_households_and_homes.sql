-- 0063_households_and_homes.sql — one household, many homes; RLS asks "is
-- this row in the caller's household?"; a household's own Claude key, sealed
-- (plan 0068, ADR-0020). THE READER RELEASE: it only widens.
--
-- `family` is the household, and its id is the old cookbook id. A `household`
-- row is a home. The nine cookbook tables and `recipe_share` point at the
-- family. Members are equal: no owners and no start cap. An invite names its
-- home, and Start and Join each move a person in one transaction. Each family
-- holds a sealed Claude key in Vault (functions only).
--
-- THE LAST RELEASE (v0.43.x) keeps working. Every RLS policy becomes a
-- superset of the one it replaces: a row whose home or family is the
-- caller's, instead of the claim's one home. So a write queued before a move
-- lands after it. Every column it parses stays, `owns` reads false, and
-- every RPC it calls keeps its arguments and shape. `create_household_invite`
-- gains an optional argument, which its no-argument call still resolves to.

-- ---------------------------------------------------------------------------
-- 1. No owners: anyone may start another household.
-- ---------------------------------------------------------------------------

drop index household_member_owns_one;

update household_member set owns = false where owns;

comment on column household_member.owns is
  'Unused since 0063: every member is equal. Always false and written by '
  'nothing; kept because v0.43 reads it through my_households(). Dropped by '
  'the cleanup migration.';

-- ---------------------------------------------------------------------------
-- 2. `family`: the household. One per old cookbook id.
-- ---------------------------------------------------------------------------

create extension if not exists supabase_vault with schema vault;

create table family (
  id               uuid primary key default gen_random_uuid(),
  ai_key_secret_id uuid,
  ai_key_kek_id    text,
  ai_key_last4     text
                   constraint family_ai_key_last4_shape
                   check (ai_key_last4 is null or char_length(ai_key_last4) = 4),
  ai_key_state     text not null default 'none'
                   constraint family_ai_key_state_known
                   check (ai_key_state in ('none', 'set', 'refused', 'no_credit',
                                           'unreadable')),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  deleted_at       timestamptz,
  -- A sealed key travels with the id of the KEK that sealed it and its last
  -- four. `none` means no key; set, refused and no_credit each name one.
  -- `unreadable` may keep the ciphertext it can no longer open, or not.
  constraint family_ai_key_whole check (
    (ai_key_secret_id is null) = (ai_key_kek_id is null)
    and (ai_key_secret_id is null) = (ai_key_last4 is null)
    and (ai_key_state <> 'none' or ai_key_secret_id is null)
    and (ai_key_state not in ('set', 'refused', 'no_credit')
         or ai_key_secret_id is not null))
);

comment on table family is
  'A household: its people, its shared food (the nine cookbook tables and '
  'recipe_share point here) and its homes (household rows whose cookbook_id '
  'is this id). The id is the cookbook id of 0062. No name: a household is '
  'shown by its homes. No client grant: the app reads id, ai_key_last4, '
  'ai_key_state and updated_at through the sync streams and my_household().';
comment on column family.ai_key_secret_id is
  'The vault.secrets row holding this household''s Anthropic key, sealed with '
  'AES-256-GCM under a KEK only the edge functions hold, with the family id '
  'as additional data. Server-only; never synced.';
comment on column family.ai_key_kek_id is
  'The id of the KEK that sealed the key (CLAUDE_KEY_KEK or _PREVIOUS). A '
  'function that opens a key under the previous KEK re-seals it. Server-only.';
comment on column family.ai_key_last4 is
  'The key''s last four characters, shown as "set · ends in ab12". Synced.';
comment on column family.ai_key_state is
  'none | set | refused (Anthropic said 401/403) | no_credit (credit too low) '
  '| unreadable (no KEK opens it: paste it again). Synced.';

alter table family enable row level security;
revoke all on family from public, anon, authenticated;
grant all on family to service_role;

insert into family (id, created_at, updated_at, deleted_at)
select h.cookbook_id, min(h.created_at), now(),
       case when bool_and(h.deleted_at is not null) then max(h.deleted_at) end
  from household h
 group by h.cookbook_id;

-- A home made without a family (every insert but create_household's
-- p_share_from, and every test fixture) starts its own, under its own id.
create or replace function household_cookbook_default()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.cookbook_id is null then
    new.cookbook_id := new.id;
    insert into family (id) values (new.id) on conflict (id) do nothing;
  end if;
  return new;
end;
$$;

revoke execute on function household_cookbook_default()
  from public, anon, authenticated;

alter table household
  drop constraint household_cookbook_id_fkey,
  add constraint household_cookbook_id_fkey
    foreign key (cookbook_id) references family(id);

comment on column household.cookbook_id is
  'The household (family) this home belongs to. Its recipes, books and '
  'ingredients carry this id in household_id. Set once, at creation, by the '
  'server; a home made on its own starts a family under its own id.';

do $$
declare
  t text;
begin
  foreach t in array array['ingredient', 'ingredient_alias', 'ingredient_measure',
    'book', 'book_section', 'recipe', 'ingredient_group', 'recipe_line_item',
    'recipe_measure', 'recipe_share']
  loop
    execute format('alter table %I drop constraint %I', t, t || '_household_id_fkey');
    execute format('alter table %I add constraint %I foreign key (household_id) '
                   'references family(id)', t, t || '_household_id_fkey');
  end loop;
end;
$$;

alter publication powersync add table family;

-- ---------------------------------------------------------------------------
-- 3. RLS: the row's home, or its family, is the caller's.
-- ---------------------------------------------------------------------------

-- Every family the caller has a live member row in. One after the writer
-- release; in this one, a person who joined a second household has two.
create or replace function my_family_ids()
returns setof uuid
language sql
stable
security definer
set search_path = public
as $$
  select distinct h.cookbook_id
    from household_member m
    join household h on h.id = m.household_id
   where m.auth_user_id = auth.uid()
     and m.deleted_at is null;
$$;

comment on function my_family_ids() is
  'The households (family ids) the caller is a live member of. The RLS anchor '
  'of the nine cookbook tables and recipe_share.';

-- Every home of those families, live or not, so a write queued in a home the
-- caller has since moved out of still lands where it was made.
create or replace function my_home_ids()
returns setof uuid
language sql
stable
security definer
set search_path = public
as $$
  select h.id
    from household h
   where h.cookbook_id in (select my_family_ids());
$$;

comment on function my_home_ids() is
  'Every home of the caller''s households. The RLS anchor of every per-home '
  'table, and of household and household_member.';

create or replace function my_member_ids()
returns setof uuid
language sql
stable
security definer
set search_path = public
as $$
  select m.id
    from household_member m
   where m.auth_user_id = auth.uid()
     and m.deleted_at is null;
$$;

comment on function my_member_ids() is
  'The caller''s own live household_member rows. meal_eaten''s write '
  'policies read it: only that person ticks.';

revoke execute on function my_family_ids() from public, anon;
revoke execute on function my_home_ids() from public, anon;
revoke execute on function my_member_ids() from public, anon;
grant execute on function my_family_ids() to authenticated, service_role;
grant execute on function my_home_ids() to authenticated, service_role;
grant execute on function my_member_ids() to authenticated, service_role;

do $$
declare
  t record;
begin
  -- The nine cookbook tables (0062's names): the household's.
  for t in
    select * from (values
      ('ingredient', 'ingredient'), ('ingredient_alias', 'alias'),
      ('ingredient_measure', 'measure'), ('book', 'book'),
      ('book_section', 'book_section'), ('recipe', 'recipe'),
      ('ingredient_group', 'group'), ('recipe_line_item', 'line_item'),
      ('recipe_measure', 'recipe_measure')
    ) as v(tbl, pre)
  loop
    execute format('drop policy %I on %I', t.pre || '_read', t.tbl);
    execute format('drop policy %I on %I', t.pre || '_write', t.tbl);
    execute format('drop policy %I on %I', t.pre || '_update', t.tbl);
    execute format(
      'create policy %I on %I for select '
      'using (household_id in (select my_family_ids()))', t.pre || '_read', t.tbl);
    execute format(
      'create policy %I on %I for insert '
      'with check (household_id in (select my_family_ids()))', t.pre || '_write', t.tbl);
    execute format(
      'create policy %I on %I for update '
      'using (household_id in (select my_family_ids())) '
      'with check (household_id in (select my_family_ids()))', t.pre || '_update', t.tbl);
  end loop;

  -- The per-home tables: any home of the household.
  for t in
    select * from unnest(array['week_plan', 'plan_entry', 'batch_leftover',
      'leftover', 'cooking', 'cooking_change', 'week_recipe_line_override',
      'shopping_list_entry', 'shopping_list_contribution', 'receipt',
      'receipt_line', 'ingredient_price']) as v(tbl)
  loop
    execute format('drop policy %I on %I', t.tbl || '_read', t.tbl);
    execute format('drop policy %I on %I', t.tbl || '_write', t.tbl);
    execute format('drop policy %I on %I', t.tbl || '_update', t.tbl);
    execute format(
      'create policy %I on %I for select '
      'using (household_id in (select my_home_ids()))', t.tbl || '_read', t.tbl);
    execute format(
      'create policy %I on %I for insert '
      'with check (household_id in (select my_home_ids()))', t.tbl || '_write', t.tbl);
    execute format(
      'create policy %I on %I for update '
      'using (household_id in (select my_home_ids())) '
      'with check (household_id in (select my_home_ids()))', t.tbl || '_update', t.tbl);
  end loop;
end;
$$;

drop policy recipe_share_read on recipe_share;
create policy recipe_share_read on recipe_share
  for select using (household_id in (select my_family_ids()));

drop policy household_read on household;
drop policy household_update on household;
create policy household_read on household
  for select using (id in (select my_home_ids()));
create policy household_update on household
  for update using (id in (select my_home_ids()))
  with check (id in (select my_home_ids()));

drop policy household_member_read on household_member;
drop policy household_member_update on household_member;
create policy household_member_read on household_member
  for select using (household_id in (select my_home_ids()));
create policy household_member_update on household_member
  for update using (household_id in (select my_home_ids()))
  with check (household_id in (select my_home_ids()));

-- Who ate what: any home of the household, and only the person ticks.
drop policy meal_eaten_read on meal_eaten;
drop policy meal_eaten_write on meal_eaten;
drop policy meal_eaten_update on meal_eaten;
create policy meal_eaten_read on meal_eaten
  for select using (household_id in (select my_home_ids()));
create policy meal_eaten_write on meal_eaten
  for insert with check (household_id in (select my_home_ids())
                         and member_id in (select my_member_ids()));
create policy meal_eaten_update on meal_eaten
  for update using (household_id in (select my_home_ids())
                    and member_id in (select my_member_ids()))
  with check (household_id in (select my_home_ids())
              and member_id in (select my_member_ids()));

-- ---------------------------------------------------------------------------
-- 4. The Claude key: four server-only doors for the edge functions.
-- ---------------------------------------------------------------------------

-- The sealed key, the KEK id that sealed it, and its status. The database
-- holds only ciphertext: opening it needs the functions' KEK.
create or replace function claude_key_sealed(p_family uuid)
returns table (sealed text, kek_id text, state text, last4 text)
language sql
stable
security definer
set search_path = public
as $$
  select ds.decrypted_secret, f.ai_key_kek_id, f.ai_key_state, f.ai_key_last4
    from family f
    left join vault.decrypted_secrets ds on ds.id = f.ai_key_secret_id
   where f.id = p_family
     and f.deleted_at is null;
$$;

comment on function claude_key_sealed(uuid) is
  'The household''s sealed Claude key (AES-256-GCM ciphertext, as the '
  'functions wrote it), its KEK id, state and last four. No row for an '
  'unknown or deleted household. service_role only.';

-- Stores a sealed key, replacing any before it, and marks it set. Also the
-- re-seal under a new KEK, and the one-time adoption of the server's key.
create or replace function claude_key_store(
  p_family uuid,
  p_sealed text,
  p_kek_id text,
  p_last4  text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_secret uuid;
  v_name   text := 'claude_key:' || p_family::text;
begin
  if coalesce(p_sealed, '') = '' or coalesce(p_kek_id, '') = '' then
    raise exception 'claude_key_store() needs a sealed key and its KEK id'
      using errcode = '22023';
  end if;

  select ai_key_secret_id into v_secret
    from family
   where id = p_family and deleted_at is null
     for update;
  if not found then
    raise exception 'no household %', p_family using errcode = '42704';
  end if;

  -- A secret left by an earlier store whose row update never landed.
  if v_secret is null then
    select id into v_secret from vault.secrets where name = v_name;
  end if;

  if v_secret is null then
    v_secret := vault.create_secret(p_sealed, v_name,
      'A household''s Anthropic key, sealed by the edge functions (0063).');
  else
    perform vault.update_secret(v_secret, p_sealed);
  end if;

  update family
     set ai_key_secret_id = v_secret,
         ai_key_kek_id = p_kek_id,
         ai_key_last4 = p_last4,
         ai_key_state = 'set',
         updated_at = now()
   where id = p_family;
end;
$$;

comment on function claude_key_store(uuid, text, text, text) is
  'Stores a household''s sealed Claude key in Vault (one secret per household, '
  'replaced in place) with its KEK id and last four, and marks it set. '
  'service_role only.';

-- What the last call learned: refused, no_credit, unreadable, or set again.
create or replace function claude_key_mark(p_family uuid, p_state text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if p_state not in ('set', 'refused', 'no_credit', 'unreadable') then
    raise exception 'not a key state: %', coalesce(p_state, 'null')
      using errcode = '22023';
  end if;

  update family
     set ai_key_state = p_state, updated_at = now()
   where id = p_family
     and deleted_at is null
     and ai_key_secret_id is not null
     and ai_key_state is distinct from p_state;
end;
$$;

comment on function claude_key_mark(uuid, text) is
  'Records what the latest Claude call said of a stored key: set, refused, '
  'no_credit or unreadable. A household with no key is left at none. '
  'service_role only.';

-- Remove: the secret goes, and the household reads none.
create or replace function claude_key_clear(p_family uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_secret uuid;
begin
  select ai_key_secret_id into v_secret from family where id = p_family for update;
  if v_secret is not null then
    delete from vault.secrets where id = v_secret;
  end if;
  update family
     set ai_key_secret_id = null, ai_key_kek_id = null, ai_key_last4 = null,
         ai_key_state = 'none', updated_at = now()
   where id = p_family
     and (ai_key_secret_id is not null or ai_key_state <> 'none');
end;
$$;

comment on function claude_key_clear(uuid) is
  'Deletes a household''s Claude key from Vault and sets it to none. '
  'service_role only.';

revoke execute on function claude_key_sealed(uuid) from public, anon, authenticated;
revoke execute on function claude_key_store(uuid, text, text, text) from public, anon, authenticated;
revoke execute on function claude_key_mark(uuid, text) from public, anon, authenticated;
revoke execute on function claude_key_clear(uuid) from public, anon, authenticated;
grant execute on function claude_key_sealed(uuid) to service_role;
grant execute on function claude_key_store(uuid, text, text, text) to service_role;
grant execute on function claude_key_mark(uuid, text) to service_role;
grant execute on function claude_key_clear(uuid) to service_role;

-- ---------------------------------------------------------------------------
-- 5. my_household(): the caller's household, for Account.
-- ---------------------------------------------------------------------------

create or replace function my_household()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  with fam as (
    select f.id, f.ai_key_state, f.ai_key_last4
      from family f
     where f.id = cookbook_of(current_household_id())
  )
  select jsonb_build_object(
    'homes', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', h.id,
               'name', h.name,
               'currency', h.currency,
               'week_starts_on', h.week_starts_on,
               'members', coalesce((
                 select jsonb_agg(jsonb_build_object(
                          'id', m.id, 'name', m.display_name, 'here', m.here,
                          'me', m.auth_user_id is not distinct from auth.uid())
                          order by m.sort_order, m.created_at, m.id)
                   from household_member m
                  where m.household_id = h.id and m.deleted_at is null),
                 '[]'::jsonb))
               order by h.created_at, h.id)
        from household h
       where h.cookbook_id = (select id from fam)
         and h.deleted_at is null
         and not h.is_template), '[]'::jsonb),
    'key', jsonb_build_object(
      'state', coalesce((select ai_key_state from fam), 'none'),
      'last4', (select ai_key_last4 from fam)));
$$;

comment on function my_household() is
  'The caller''s household: {homes: [{id, name, currency, week_starts_on, '
  'members: [{id, name, here, me}]}], key: {state, last4}}. `me` marks the '
  'caller''s own rows. Never an account id, '
  'never the key or its Vault id. Online-only.';

revoke execute on function my_household() from public, anon;
grant execute on function my_household() to authenticated;

-- ---------------------------------------------------------------------------
-- 6. The doors, without owners. v0.43 calls each with the arguments it
--    always sent.
-- ---------------------------------------------------------------------------

-- 0062's body without the `owns` writes.
create or replace function ensure_onboarded()
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  hh  uuid;
  src uuid;
begin
  if uid is null then
    raise exception 'ensure_onboarded() requires an authenticated caller';
  end if;

  -- One lock for every membership change (0008).
  perform pg_advisory_xact_lock(hashtext('ensure_onboarded'));

  hh := current_household_id();
  if hh is not null then
    -- Run-once measure backfill (0011), as before.
    if exists (
      select 1 from household
      where id = hh and backfilled_at is null
    ) then
      if not exists (
        select 1 from ingredient_measure im
        where im.household_id = hh and im.deleted_at is null
      ) then
        select id into src
        from household
        where is_template and deleted_at is null
        order by created_at
        limit 1;

        if src is not null then
          insert into ingredient_measure (household_id, ingredient_id, label,
            basis_amount, sort_order, source)
          select hh, di.id, im.label, im.basis_amount, im.sort_order, im.source
          from ingredient_measure im
          join ingredient si on si.id = im.ingredient_id
            and si.household_id = src and si.deleted_at is null
            and si.source is distinct from 'manual'
          join ingredient di on di.household_id = hh
            and di.match_text = si.match_text and di.deleted_at is null
          where im.household_id = src and im.deleted_at is null;
        end if;
      end if;
      update household set backfilled_at = now() where id = hh;
    end if;
    perform pin_session_household(uid, hh);
    return hh;
  end if;

  -- A first sign-in: a household of their own, with the starter vocabulary.
  insert into household (name, backfilled_at) values ('Home', now())
  returning id into hh;
  perform clone_template_vocab(hh);

  insert into household_member (household_id, display_name, auth_user_id,
    sort_order)
  values (hh, member_display_name(uid), uid, 0);
  perform choose_household(uid, hh);

  return hh;
end;
$$;

-- 0062's body without the one-each refusal and the `owns` writes. With
-- p_share_from it adds a home to that household.
create or replace function create_household(
  p_name       text,
  p_currency   text default 'USD',
  p_share_from uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  uid      uuid := auth.uid();
  v_name   text := nullif(btrim(coalesce(p_name, '')), '');
  v_cur    text := upper(btrim(coalesce(p_currency, '')));
  hh       uuid;
  v_book   uuid;
  src_week smallint;
  factor   numeric;
begin
  if uid is null then
    raise exception 'create_household() requires an authenticated caller';
  end if;
  if v_name is null then
    raise exception 'A household needs a name.' using errcode = '22023';
  end if;
  if v_cur !~ '^[A-Z]{3}$' then
    raise exception 'Not a currency code: %', coalesce(p_currency, 'null')
      using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtext('ensure_onboarded'));

  if p_share_from is not null then
    select h.cookbook_id, h.week_starts_on, m.portion_factor
      into v_book, src_week, factor
      from household_member m
      join household h on h.id = m.household_id and h.deleted_at is null
     where m.household_id = p_share_from
       and m.auth_user_id = uid
       and m.deleted_at is null;
    if not found then
      raise exception 'You can only share a cookbook from a household you are in.'
        using errcode = '42501';
    end if;
  end if;

  insert into household (name, currency, backfilled_at, week_starts_on,
    cookbook_id)
  values (v_name, v_cur, now(), coalesce(src_week, 1), v_book)
  returning id into hh;

  if v_book is null then
    perform clone_template_vocab(hh);
  end if;

  insert into household_member (household_id, display_name, auth_user_id,
    sort_order, portion_factor)
  values (hh, member_display_name(uid), uid, 0, coalesce(factor, 1));
  perform choose_household(uid, hh);

  return hh;
end;
$$;

comment on function create_household(text, text, uuid) is
  'Makes a home with the caller as its member and puts them in it. With '
  'p_share_from, the home joins that home''s household (family); without, '
  'it starts a household with the starter vocabulary. No limit (0063).';

-- An invite names its home: p_household_id, default the one the request acts
-- in (what v0.43 sends, by calling with no arguments).
drop function create_household_invite();

create function create_household_invite(p_household_id uuid default null)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  uid      uuid := auth.uid();
  hh       uuid := coalesce(p_household_id, current_household_id());
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  bytes    bytea;
  v_code   text;
  v_until  timestamptz := now() + interval '2 days';
  i        int;
begin
  if uid is null or hh is null or not exists (
    select 1
      from household_member m
      join household h on h.id = m.household_id and h.deleted_at is null
     where m.household_id = hh and m.auth_user_id = uid
       and m.deleted_at is null
  ) then
    raise exception 'You are not in that household.' using errcode = '42501';
  end if;

  perform pg_advisory_xact_lock(hashtext('ensure_onboarded'));

  if (select count(*) from household_member
       where household_id = hh and deleted_at is null) >= 2 then
    raise exception 'This household already has two people.'
      using errcode = '23514';
  end if;

  update household_invite
     set expires_at = now()
   where household_id = hh and used_at is null and expires_at > now();

  loop
    -- 32 symbols, so a byte mod 32 is uniform. A v4 uuid's random bytes,
    -- skipping its version (6) and variant (8) bytes.
    bytes := uuid_send(gen_random_uuid());
    v_code := '';
    foreach i in array array[0, 1, 2, 3, 4, 5, 9, 10] loop
      v_code := v_code || substr(alphabet, get_byte(bytes, i) % 32 + 1, 1);
    end loop;
    exit when not exists (select 1 from household_invite where code = v_code);
  end loop;

  insert into household_invite (household_id, code, created_by, expires_at)
  values (hh, v_code, uid, v_until);

  return jsonb_build_object('code', v_code, 'expires_at', v_until);
end;
$$;

comment on function create_household_invite(uuid) is
  'A new one-use, two-day code for the home p_household_id (default the '
  'caller''s current one), replacing any unused one. Refused when the home '
  'is full or the caller is not in it.';

revoke execute on function create_household_invite(uuid) from public, anon;
grant execute on function create_household_invite(uuid) to authenticated;

-- 0062's body; a returning member's row no longer has `owns` cleared.
create or replace function join_household(p_code text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  uid    uuid := auth.uid();
  v_code text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
  inv    household_invite;
  seats  int;
  prior  household_member;
begin
  if uid is null then
    raise exception 'join_household() requires an authenticated caller';
  end if;

  perform pg_advisory_xact_lock(hashtext('ensure_onboarded'));

  if (select count(*) from household_invite_miss
       where auth_user_id = uid and at > now() - interval '1 hour') >= 10 then
    return jsonb_build_object('error', 'slow_down');
  end if;

  select i.* into inv
    from household_invite i
    join household h on h.id = i.household_id and h.deleted_at is null
   where i.code = v_code;

  if not found then
    insert into household_invite_miss (auth_user_id) values (uid);
    return jsonb_build_object('error', 'unknown');
  end if;

  -- Already in it: the code has nothing to do but put them there.
  if exists (select 1 from household_member
              where household_id = inv.household_id and auth_user_id = uid
                and deleted_at is null) then
    perform choose_household(uid, inv.household_id);
    return jsonb_build_object('household_id', inv.household_id);
  end if;

  if inv.used_at is not null then
    return jsonb_build_object('error', 'used');
  end if;
  if inv.expires_at <= now() then
    return jsonb_build_object('error', 'expired');
  end if;

  select count(*) into seats
    from household_member
   where household_id = inv.household_id and deleted_at is null;
  if seats >= 2 then
    return jsonb_build_object('error', 'full');
  end if;

  select * into prior
    from household_member
   where household_id = inv.household_id and auth_user_id = uid;

  if found then
    update household_member
       set deleted_at = null, sort_order = seats, updated_at = now()
     where id = prior.id;
  else
    insert into household_member (household_id, display_name, auth_user_id,
      sort_order)
    values (inv.household_id, member_display_name(uid), uid, seats);
  end if;

  update household_invite set used_at = now(), used_by = uid where id = inv.id;
  perform choose_household(uid, inv.household_id);

  return jsonb_build_object('household_id', inv.household_id);
end;
$$;

-- One person out of one home. The last live member out deletes the home
-- (soft) and expires its codes; when that was its household's last live home,
-- the household goes too, and its Claude key leaves Vault. Every door that
-- takes someone out of a home goes through it. Server-only.
create or replace function leave_home(p_uid uuid, p_home uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_fam uuid;
begin
  update household_member
     set deleted_at = now(), here = false, updated_at = now()
   where household_id = p_home and auth_user_id = p_uid and deleted_at is null;

  if not exists (select 1 from household_member
                  where household_id = p_home and deleted_at is null) then
    update household set deleted_at = now(), updated_at = now()
     where id = p_home and deleted_at is null
    returning cookbook_id into v_fam;
    update household_invite set expires_at = now()
     where household_id = p_home and used_at is null
       and expires_at > now();

    if v_fam is not null and not exists (
      select 1 from household where cookbook_id = v_fam and deleted_at is null
    ) then
      perform claude_key_clear(v_fam);
      update family set deleted_at = now(), updated_at = now() where id = v_fam;
    end if;
  end if;
end;
$$;

revoke execute on function leave_home(uuid, uuid) from public, anon, authenticated;

-- Leaves a home, never the caller's last (v0.43's door). When the caller was
-- here, they are here where they land.
create or replace function leave_household(p_household_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  uid    uuid := auth.uid();
  mem    household_member;
  v_next uuid;
begin
  if uid is null then
    raise exception 'leave_household() requires an authenticated caller';
  end if;

  perform pg_advisory_xact_lock(hashtext('ensure_onboarded'));

  select m.* into mem
    from household_member m
    join household h on h.id = m.household_id and h.deleted_at is null
   where m.household_id = p_household_id
     and m.auth_user_id = uid
     and m.deleted_at is null;
  if not found then
    raise exception 'You are not in that household.' using errcode = '42501';
  end if;

  if not exists (
    select 1
      from household_member m
      join household h on h.id = m.household_id and h.deleted_at is null
     where m.auth_user_id = uid and m.deleted_at is null
       and m.household_id <> p_household_id
  ) then
    raise exception 'This is your only household.' using errcode = '23514';
  end if;

  perform leave_home(uid, p_household_id);

  v_next := current_household_id();
  if mem.here then
    perform choose_household(uid, v_next);
  end if;
  return v_next;
end;
$$;

comment on function leave_household(uuid) is
  'Leaves a home the caller is in, never their last. The last live member '
  'out deletes it, and its household with its Claude key when no live home '
  'is left (0063). Returns the home this sign-in is in afterwards.';

-- ---------------------------------------------------------------------------
-- 7. Start and Join, each one transaction: the person lands in exactly one
--    household, or nothing changes.
-- ---------------------------------------------------------------------------

-- A new household with its own family and the starter ingredients. The
-- caller leaves every other home they are in (leave_home's rules), lives in
-- the new one, and keeps their usual portion.
create or replace function start_new_household(p_name text, p_currency text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  uid    uuid := auth.uid();
  v_name text := nullif(btrim(coalesce(p_name, '')), '');
  v_cur  text := upper(btrim(coalesce(p_currency, '')));
  factor numeric;
  hh     uuid;
  old    uuid;
begin
  if uid is null then
    raise exception 'Sign in to start a household.' using errcode = '42501';
  end if;
  if v_name is null then
    raise exception 'A home needs a name.' using errcode = '22023';
  end if;
  if v_cur !~ '^[A-Z]{3}$' then
    raise exception 'Not a currency code: %', coalesce(p_currency, 'null')
      using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtext('ensure_onboarded'));

  select m.portion_factor into factor
    from household_member m
   where m.id = current_member_id();

  insert into household (name, currency, backfilled_at)
  values (v_name, v_cur, now())
  returning id into hh;
  perform clone_template_vocab(hh);

  insert into household_member (household_id, display_name, auth_user_id,
    sort_order, portion_factor)
  values (hh, member_display_name(uid), uid, 0, coalesce(factor, 1));

  for old in
    select m.household_id from household_member m
     where m.auth_user_id = uid and m.deleted_at is null
       and m.household_id <> hh
  loop
    perform leave_home(uid, old);
  end loop;

  perform choose_household(uid, hh);
  return hh;
end;
$$;

comment on function start_new_household(text, text) is
  'Starts a household (a fresh family, the starter ingredients, one home '
  'named p_name in p_currency) and moves the caller there, out of every '
  'other home they were in, in one transaction. Returns the new home''s id.';

-- Joins the home a code names. Out of every home of any other household in
-- the same transaction; a code for a home of the caller's own household
-- leaves nothing. A code that matches nothing is counted and answers null
-- (a raise would roll the count back); every other refusal raises.
create or replace function join_other_household(p_code text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  uid    uuid := auth.uid();
  v_code text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
  inv    household_invite;
  v_fam  uuid;
  seats  int;
  prior  household_member;
  old    uuid;
begin
  if uid is null then
    raise exception 'Sign in to join a household.' using errcode = '42501';
  end if;

  perform pg_advisory_xact_lock(hashtext('ensure_onboarded'));

  if (select count(*) from household_invite_miss
       where auth_user_id = uid and at > now() - interval '1 hour') >= 10 then
    raise exception 'Too many codes didn''t match. Try again in an hour.'
      using errcode = '23514';
  end if;

  select i.* into inv
    from household_invite i
    join household h on h.id = i.household_id and h.deleted_at is null
   where i.code = v_code;

  if not found then
    insert into household_invite_miss (auth_user_id) values (uid);
    return null;
  end if;

  select cookbook_id into v_fam from household where id = inv.household_id;

  if not exists (select 1 from household_member
                  where household_id = inv.household_id and auth_user_id = uid
                    and deleted_at is null) then
    if inv.used_at is not null then
      raise exception 'That code has been used. Ask for a new one.'
        using errcode = '23514';
    end if;
    if inv.expires_at <= now() then
      raise exception 'That code has expired. Ask for a new one.'
        using errcode = '23514';
    end if;

    select count(*) into seats
      from household_member
     where household_id = inv.household_id and deleted_at is null;
    if seats >= 2 then
      raise exception 'That home already has two people.'
        using errcode = '23514';
    end if;

    select * into prior
      from household_member
     where household_id = inv.household_id and auth_user_id = uid;
    if found then
      update household_member
         set deleted_at = null, sort_order = seats, updated_at = now()
       where id = prior.id;
    else
      insert into household_member (household_id, display_name, auth_user_id,
        sort_order)
      values (inv.household_id, member_display_name(uid), uid, seats);
    end if;

    update household_invite set used_at = now(), used_by = uid where id = inv.id;
  end if;

  for old in
    select m.household_id
      from household_member m
      join household h on h.id = m.household_id
     where m.auth_user_id = uid and m.deleted_at is null
       and h.cookbook_id <> v_fam
  loop
    perform leave_home(uid, old);
  end loop;

  perform choose_household(uid, inv.household_id);
  return inv.household_id;
end;
$$;

comment on function join_other_household(text) is
  'Joins the home an invite code names and moves the caller there, out of '
  'every home of any other household, in one transaction. A code for the '
  'caller''s own household leaves nothing. Returns the home''s id; null for '
  'a code that matches nothing (counted: ten an hour pause joins).';

revoke execute on function start_new_household(text, text) from public, anon;
revoke execute on function join_other_household(text) from public, anon;
grant execute on function start_new_household(text, text) to authenticated;
grant execute on function join_other_household(text) to authenticated;
