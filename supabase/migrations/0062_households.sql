-- 0062_households.sql — each person may own one household, join another by
-- invite code, and switch between theirs (exec plan 0066, ADR-0019).
--
-- Joining is no longer automatic: a sign-up gets a household of their own,
-- and a second person arrives only with a code a member made. `owns` marks the
-- one household a person may own. Which one a phone is in is chosen per sign-in
-- (`household_session`, keyed by the token's session_id), so switching on one
-- phone never moves another; the latest choice (`chosen_at`) seeds a new
-- sign-in. The token hook stamps it, and `current_household_id()` trusts that
-- claim while the caller is still a member. A new household can fork its
-- vocabulary and recipes; `household.currency` is new.
--
-- THE LAST RELEASE calls only `ensure_onboarded`. For anyone already a member
-- its answer does not change. A brand-new sign-up on an old build now gets
-- their own household instead of an empty seat. The three new columns are
-- additive, and that build never reads them.

-- ---------------------------------------------------------------------------
-- 1. Columns.
-- ---------------------------------------------------------------------------

alter table household
  add column currency text not null default 'USD'
    constraint household_currency_code check (currency ~ '^[A-Z]{3}$');

comment on column household.currency is
  'The ISO 4217 code every money figure in this household is in, USD unless '
  'set. Integer minor units throughout, so only two-decimal currencies are '
  'offered. Changing it converts nothing.';

-- 0008 narrowed the client's UPDATE to name/updated_at/deleted_at.
grant update (currency) on household to authenticated;

alter table household_member
  add column owns boolean not null default false,
  add column chosen_at timestamptz;

comment on column household_member.owns is
  'This member made the household (or was its first member). A person owns '
  'at most one live household (household_member_owns_one). Server-side only: '
  'the sync rules list household_member''s columns and this is not one.';
comment on column household_member.chosen_at is
  'When this person last chose this household on any device. The latest live '
  'one is where a new sign-in starts (active_household_member). Server-side '
  'only.';
-- choose_household() writes it with clock_timestamp(), not now(): two
-- choices inside one transaction must still be ordered.

-- The first member of each live household owns it. A person who was first in
-- two (dev data) owns the older one.
with firsts as (
  select distinct on (m.household_id) m.id, m.auth_user_id, m.created_at
    from household_member m
    join household h on h.id = m.household_id
   where m.deleted_at is null and h.deleted_at is null and not h.is_template
   order by m.household_id, m.created_at, m.id
), one_each as (
  select distinct on (auth_user_id) id
    from firsts
   order by auth_user_id, created_at, id
)
update household_member set owns = true
 where id in (select id from one_each);

create unique index household_member_owns_one
  on household_member (auth_user_id)
  where owns and deleted_at is null;

-- ---------------------------------------------------------------------------
-- 2. Which household a person is in.
-- ---------------------------------------------------------------------------

-- Latest choice wins. With nothing chosen, the oldest membership wins, which is
-- 0008's rule, so every existing person resolves exactly as before.
-- (household_session, below, is checked first wherever a session is known.)
create or replace function active_household_member(p_uid uuid)
returns household_member
language sql
stable
security definer
set search_path = public
as $$
  select m.*
    from household_member m
    join household h on h.id = m.household_id and h.deleted_at is null
   where m.auth_user_id = p_uid
     and m.deleted_at is null
   order by m.chosen_at desc nulls last, m.created_at, m.id
   limit 1;
$$;

comment on function active_household_member(uuid) is
  'A person''s default membership: the live one they chose most recently on '
  'any device, else their oldest. Where a sign-in with no choice of its own '
  'starts.';

revoke execute on function active_household_member(uuid)
  from public, anon, authenticated;

-- One row per sign-in that has chosen a household. A phone is one Supabase
-- session, so this is "which household this phone is in". Server-only; no FK
-- to auth.sessions, so a test or an operator can write one without a real
-- session, and a stale row is harmless (it is only read for its own session).
create table household_session (
  session_id   uuid primary key,
  auth_user_id uuid not null references auth.users(id) on delete cascade,
  household_id uuid not null references household(id),
  chosen_at    timestamptz not null default clock_timestamp()
);

comment on table household_session is
  'The household one sign-in (one device) chose, keyed by the token''s '
  'session_id. Read by the token hook before the person''s default. '
  'Server-only.';

alter table household_session enable row level security;
grant all on household_session to service_role;

-- Every sign-in already open is pinned where it is now, so the first switch
-- anyone makes moves only the phone they make it on. Guarded: an operator
-- role that cannot read auth.sessions skips the pin, and an open sign-in
-- then follows its person's latest choice at its next token, which the app
-- notices and moves for.
do $$
begin
  insert into household_session (session_id, auth_user_id, household_id)
  select s.id, s.user_id, (active_household_member(s.user_id)).household_id
    from auth.sessions s
   where (active_household_member(s.user_id)).household_id is not null
  on conflict do nothing;
exception when insufficient_privilege or undefined_table then
  raise notice '0062: open sign-ins not pinned (%)', sqlerrm;
end;
$$;

-- The membership a sign-in is in: its own choice while still a live member
-- there, else the person's default.
create or replace function session_household_member(p_uid uuid, p_session text)
returns household_member
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select m
       from household_session hs
       join household_member m on m.household_id = hs.household_id
        and m.auth_user_id = p_uid and m.deleted_at is null
       join household h on h.id = m.household_id and h.deleted_at is null
      where hs.session_id::text = p_session
        and hs.auth_user_id = p_uid
      limit 1),
    active_household_member(p_uid)
  );
$$;

revoke execute on function session_household_member(uuid, text)
  from public, anon, authenticated;

-- Records a choice: for this sign-in when the token names one, and as the
-- person's latest. Every door that puts someone in a household calls it.
create or replace function choose_household(p_uid uuid, p_household uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session text := auth.jwt() ->> 'session_id';
begin
  update household_member
     set chosen_at = clock_timestamp()
   where household_id = p_household and auth_user_id = p_uid
     and deleted_at is null;

  if v_session ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    insert into household_session (session_id, auth_user_id, household_id)
    values (v_session::uuid, p_uid, p_household)
    on conflict (session_id) do update
      set household_id = excluded.household_id,
          chosen_at = clock_timestamp()
      where household_session.auth_user_id = excluded.auth_user_id;
  end if;
end;
$$;

revoke execute on function choose_household(uuid, uuid)
  from public, anon, authenticated;

-- Pins this sign-in where it already is, if it has no choice of its own yet,
-- so a later choice on another phone does not move it. ensure_onboarded()
-- calls it, and the app calls that on every launch.
create or replace function pin_session_household(p_uid uuid, p_household uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session text := auth.jwt() ->> 'session_id';
begin
  if p_household is not null
     and v_session ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    insert into household_session (session_id, auth_user_id, household_id)
    values (v_session::uuid, p_uid, p_household)
    on conflict (session_id) do nothing;
  end if;
end;
$$;

revoke execute on function pin_session_household(uuid, uuid)
  from public, anon, authenticated;

-- The RLS anchor. A token names the household that device syncs. If the
-- caller is still a member there, that is the household, so a write a phone
-- queued under that token lands where it was made. Otherwise (no claim, a
-- household since left) the sign-in's own choice, then the person's default.
create or replace function current_household_id()
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select m.household_id
       from household_member m
      where m.auth_user_id = auth.uid()
        and m.deleted_at is null
        and m.household_id::text = auth.jwt() ->> 'household_id'
      limit 1),
    (session_household_member(auth.uid(), auth.jwt() ->> 'session_id')).household_id
  );
$$;

comment on function current_household_id() is
  'The household this request acts in: the token''s household_id claim while '
  'the caller is a live member of it, else the sign-in''s own choice, else the '
  'person''s default.';

create or replace function current_member_id()
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select m.id
    from household_member m
   where m.auth_user_id = auth.uid()
     and m.deleted_at is null
     and m.household_id = current_household_id()
   order by m.created_at
   limit 1;
$$;

comment on function current_member_id() is
  'The caller''s own household_member id in current_household_id(), so the '
  'two always name the same membership. meal_eaten''s write policies read it.';

-- 0055's hook, reading the sign-in's household.
create or replace function add_household_claim(event jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  claims jsonb := event -> 'claims';
  mem    household_member;
begin
  mem := session_household_member((event ->> 'user_id')::uuid,
                                  claims ->> 'session_id');

  if mem.household_id is not null then
    claims := jsonb_set(claims, '{household_id}', to_jsonb(mem.household_id::text));
    claims := jsonb_set(claims, '{member_id}', to_jsonb(mem.id::text));
    event := jsonb_set(event, '{claims}', claims);
  end if;

  return event;
end;
$$;

-- ---------------------------------------------------------------------------
-- 3. Filling a new household: the starter vocabulary, or a fork.
-- ---------------------------------------------------------------------------

-- 0042's create-path clone, unchanged, as a helper. Template rows only, and
-- never a household's private typed-in rows (0008).
create or replace function clone_template_vocab(p_household uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  src uuid;
begin
  select id into src
    from household
   where is_template and deleted_at is null
   order by created_at
   limit 1;

  if src is null then
    return;
  end if;

  with cloned as (
    insert into ingredient (household_id, canonical_name, category,
      default_unit, density_g_per_ml, macros, macros_basis, status,
      source, source_label, source_score, match_text, allowed_units,
      piece_basis_amount, piece_source)
    select p_household, canonical_name, category, default_unit,
      density_g_per_ml, macros, macros_basis, status, source, source_label,
      source_score, match_text, allowed_units, piece_basis_amount, piece_source
    from ingredient
    where household_id = src and deleted_at is null
      and source is distinct from 'manual'
    returning id, match_text
  ),
  alias_clone as (
    insert into ingredient_alias (household_id, ingredient_id, alias_text,
      match_text, source)
    select p_household, c.id, a.alias_text, a.match_text, a.source
    from ingredient_alias a
    join ingredient si on si.id = a.ingredient_id and si.household_id = src
    join cloned c on c.match_text = si.match_text
    where a.deleted_at is null
      and a.source <> 'import_correction'
  )
  insert into ingredient_measure (household_id, ingredient_id, label,
    basis_amount, sort_order, source)
  select p_household, c.id, im.label, im.basis_amount, im.sort_order, im.source
  from ingredient_measure im
  join ingredient si on si.id = im.ingredient_id and si.household_id = src
  join cloned c on c.match_text = si.match_text
  where im.household_id = src and im.deleted_at is null;
end;
$$;

revoke execute on function clone_template_vocab(uuid)
  from public, anon, authenticated;

-- A forked row's id: derived from the new household and the old id, so every
-- reference is remapped by applying the same function. No lookup table is
-- needed, and null stays null.
create or replace function fork_id(p_dst uuid, p_old uuid)
returns uuid
language sql
immutable
as $$
  select md5(p_dst::text || p_old::text)::uuid;
$$;

-- recipe.steps carries line-item ids inside `ref` tokens (import spec §4.6),
-- so a fork rewrites them. A legacy plain-string step and every other token
-- kind pass through untouched.
create or replace function fork_steps(p_dst uuid, p_steps jsonb)
returns jsonb
language sql
immutable
as $$
  select case
    when jsonb_typeof(p_steps) <> 'array' then p_steps
    else coalesce((
      select jsonb_agg(
        case
          when jsonb_typeof(step) = 'object'
               and jsonb_typeof(step -> 'tokens') = 'array' then
            jsonb_set(step, '{tokens}', (
              select coalesce(jsonb_agg(
                case
                  when tok ->> 't' = 'ref'
                       and jsonb_typeof(tok -> 'refs') = 'array' then
                    jsonb_set(tok, '{refs}', (
                      select coalesce(jsonb_agg(
                        case
                          when ref #>> '{}' ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                            then to_jsonb(fork_id(p_dst, (ref #>> '{}')::uuid)::text)
                          else ref
                        end order by ri), '[]'::jsonb)
                      from jsonb_array_elements(tok -> 'refs')
                           with ordinality as r(ref, ri)))
                  else tok
                end order by ti), '[]'::jsonb)
              from jsonb_array_elements(step -> 'tokens')
                   with ordinality as t(tok, ti)))
          else step
        end order by si)
      from jsonb_array_elements(p_steps) with ordinality as s(step, si)
    ), '[]'::jsonb)
  end;
$$;

comment on function fork_steps(uuid, jsonb) is
  'recipe.steps with every ref token''s line-item ids re-pointed at the fork '
  '(fork_id). Plain-string steps and other tokens pass through.';

-- Copies the vocabulary and the recipes (ingredients, aliases, measures,
-- books, sections, recipes, groups, lines, recipe measures) from p_src into
-- p_dst under fork_id ids. Tombstones come too, so every reference a live row
-- holds still resolves, and the copy reads exactly as the original did.
-- Weeks, shopping, receipts, leftovers and share links stay behind. A base
-- price is kept only when the two currencies match (invariant 3: a price in
-- the wrong currency is an invented number).
--
-- Order matters for 0017's and 0048's guards. A live line may name a recipe or
-- a recipe measure that was retired after it was linked. The guards refuse that
-- on insert, so recipes and recipe measures land live, and their tombstones are
-- put back once the lines are in.
create or replace function fork_household_contents(
  p_src uuid,
  p_dst uuid,
  p_keep_prices boolean
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into ingredient (id, household_id, canonical_name, category,
    default_unit, density_g_per_ml, macros, status, source, match_text,
    created_at, updated_at, deleted_at, macros_basis, allowed_units,
    source_label, source_score, source_edited, piece_basis_amount,
    piece_source, base_price_cents, base_price_pack_basis_amount,
    base_price_pack_amount, base_price_pack_unit, base_price_set_at,
    base_price_store, density_amount, density_unit, density_weighs_amount,
    density_weighs_unit)
  select fork_id(p_dst, id), p_dst, canonical_name, category, default_unit,
    density_g_per_ml, macros, status, source, match_text, created_at,
    updated_at, deleted_at, macros_basis, allowed_units, source_label,
    source_score, source_edited, piece_basis_amount, piece_source,
    case when p_keep_prices then base_price_cents end,
    case when p_keep_prices then base_price_pack_basis_amount end,
    case when p_keep_prices then base_price_pack_amount end,
    case when p_keep_prices then base_price_pack_unit end,
    case when p_keep_prices then base_price_set_at end,
    case when p_keep_prices then base_price_store end,
    density_amount, density_unit, density_weighs_amount, density_weighs_unit
  from ingredient
  where household_id = p_src;

  insert into ingredient_alias (id, household_id, ingredient_id, alias_text,
    match_text, source, created_at, updated_at, deleted_at)
  select fork_id(p_dst, id), p_dst, fork_id(p_dst, ingredient_id), alias_text,
    match_text, source, created_at, updated_at, deleted_at
  from ingredient_alias
  where household_id = p_src;

  insert into ingredient_measure (id, household_id, ingredient_id, label,
    sort_order, created_at, updated_at, deleted_at, source, basis_amount)
  select fork_id(p_dst, id), p_dst, fork_id(p_dst, ingredient_id), label,
    sort_order, created_at, updated_at, deleted_at, source, basis_amount
  from ingredient_measure
  where household_id = p_src;

  -- The base price's measure exists only now.
  if p_keep_prices then
    update ingredient d
       set base_price_measure_id = fork_id(p_dst, s.base_price_measure_id)
      from ingredient s
     where s.household_id = p_src
       and s.base_price_measure_id is not null
       and d.id = fork_id(p_dst, s.id);
  end if;

  insert into book (id, household_id, name, sort_order, created_at,
    updated_at, deleted_at)
  select fork_id(p_dst, id), p_dst, name, sort_order, created_at, updated_at,
    deleted_at
  from book
  where household_id = p_src;

  insert into book_section (id, household_id, book_id, name, sort_order,
    created_at, updated_at, deleted_at)
  select fork_id(p_dst, id), p_dst, fork_id(p_dst, book_id), name, sort_order,
    created_at, updated_at, deleted_at
  from book_section
  where household_id = p_src;

  -- Live for now; tombstones restored below.
  insert into recipe (id, household_id, title, servings_base, steps,
    keeps_for_days, freezable, freezer_days, created_at, updated_at,
    deleted_at, book_id, section_id, favorite, cook_time_seconds,
    total_time_seconds, yield_qty, yield_unit, yield_qty_2, yield_unit_2)
  select fork_id(p_dst, id), p_dst, title, servings_base,
    fork_steps(p_dst, steps), keeps_for_days, freezable, freezer_days,
    created_at, updated_at, null, fork_id(p_dst, book_id),
    fork_id(p_dst, section_id), favorite, cook_time_seconds,
    total_time_seconds, yield_qty, yield_unit, yield_qty_2, yield_unit_2
  from recipe
  where household_id = p_src;

  insert into recipe_measure (id, household_id, recipe_id, label, amount, unit,
    sort_order, created_at, updated_at, deleted_at)
  select fork_id(p_dst, id), p_dst, fork_id(p_dst, recipe_id), label, amount,
    unit, sort_order, created_at, updated_at, null
  from recipe_measure
  where household_id = p_src;

  insert into ingredient_group (id, household_id, recipe_id, name, sort_order,
    created_at, updated_at, deleted_at)
  select fork_id(p_dst, id), p_dst, fork_id(p_dst, recipe_id), name,
    sort_order, created_at, updated_at, deleted_at
  from ingredient_group
  where household_id = p_src;

  insert into recipe_line_item (id, household_id, group_id, ingredient_id,
    quantity, unit, note, sort_order, created_at, updated_at, deleted_at,
    measure_id, sub_recipe_id, optional, recipe_measure_id)
  select fork_id(p_dst, id), p_dst, fork_id(p_dst, group_id),
    fork_id(p_dst, ingredient_id), quantity, unit, note, sort_order,
    created_at, updated_at, deleted_at, fork_id(p_dst, measure_id),
    fork_id(p_dst, sub_recipe_id), optional, fork_id(p_dst, recipe_measure_id)
  from recipe_line_item
  where household_id = p_src;

  update recipe d
     set deleted_at = s.deleted_at
    from recipe s
   where s.household_id = p_src
     and s.deleted_at is not null
     and d.id = fork_id(p_dst, s.id);

  update recipe_measure d
     set deleted_at = s.deleted_at
    from recipe_measure s
   where s.household_id = p_src
     and s.deleted_at is not null
     and d.id = fork_id(p_dst, s.id);
end;
$$;

revoke execute on function fork_household_contents(uuid, uuid, boolean)
  from public, anon, authenticated;

-- The name a new membership carries: what the person is already called in a
-- household of theirs, else what the token says, as 0007 did.
create or replace function member_display_name(p_uid uuid)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select m.display_name
       from household_member m
      where m.auth_user_id = p_uid
      order by (m.deleted_at is null) desc, m.chosen_at desc nulls last,
               m.created_at
      limit 1),
    auth.jwt() -> 'user_metadata' ->> 'full_name',
    split_part(auth.jwt() ->> 'email', '@', 1),
    'Member'
  );
$$;

revoke execute on function member_display_name(uuid)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 4. ensure_onboarded(): never joins, only creates a household of one's own.
-- ---------------------------------------------------------------------------

-- 0042's body. The existing-member path and its run-once measure backfill are
-- unchanged, except that it resolves the ACTIVE membership. The join leg is
-- gone, and the create leg owns and chooses what it makes.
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

  -- One lock for every membership change (0008), so two devices onboarding at
  -- once, or an onboard racing a create, never both write.
  perform pg_advisory_xact_lock(hashtext('ensure_onboarded'));

  -- The household this sign-in is in (its token's, its own choice, else the
  -- person's default).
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

  -- A household deleted out from under its membership (a client may set
  -- household.deleted_at) leaves an `owns` that would block the one below.
  update household_member m set owns = false
    from household h
   where h.id = m.household_id and h.deleted_at is not null
     and m.auth_user_id = uid and m.owns;

  -- A first sign-in: a household of their own, with the starter vocabulary.
  -- `backfilled_at` is stamped because the clone IS the measure backfill.
  insert into household (name, backfilled_at) values ('Home', now())
  returning id into hh;
  perform clone_template_vocab(hh);

  insert into household_member (household_id, display_name, auth_user_id,
    sort_order, owns)
  values (hh, member_display_name(uid), uid, 0, true);
  perform choose_household(uid, hh);

  return hh;
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. The doors: list, create, switch, invite, join, leave.
-- ---------------------------------------------------------------------------

-- Every household the caller is a live member of, for the switcher. RLS shows
-- only the household the request acts in, so this reads past it, and it
-- returns names, never account ids.
create or replace function my_households()
returns table (
  household_id uuid,
  name         text,
  currency     text,
  owns         boolean,
  active       boolean,
  member_names text[],
  joined_at    timestamptz
)
language sql
stable
security definer
set search_path = public
as $$
  select h.id, h.name, h.currency, m.owns,
         h.id = current_household_id(),
         array(select o.display_name
                 from household_member o
                where o.household_id = h.id and o.deleted_at is null
                order by o.sort_order, o.created_at),
         m.created_at
    from household_member m
    join household h on h.id = m.household_id and h.deleted_at is null
   where m.auth_user_id = auth.uid()
     and m.deleted_at is null
   order by m.created_at;
$$;

comment on function my_households() is
  'The caller''s live households: name, currency, whether they own it, which '
  'one they are in now, and its members'' display names. Online-only.';

-- Makes the caller's own household. Refused if they already own a live one.
-- With p_fork_from (a household they are a member of), its vocabulary and
-- recipes come too, with the week start. Without it, the starter vocabulary.
-- The new household becomes the one they are in.
create or replace function create_household(
  p_name      text,
  p_currency  text default 'USD',
  p_fork_from uuid default null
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
  src_cur  text;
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

  -- A household deleted out from under its membership (a client may set
  -- household.deleted_at) leaves an `owns` that would block this one.
  update household_member m set owns = false
    from household h
   where h.id = m.household_id and h.deleted_at is not null
     and m.auth_user_id = uid and m.owns;

  if exists (
    select 1
      from household_member m
      join household h on h.id = m.household_id and h.deleted_at is null
     where m.auth_user_id = uid and m.owns and m.deleted_at is null
  ) then
    raise exception 'You already have a household of your own.'
      using errcode = '23505',
            hint = 'Each person may make one household.';
  end if;

  if p_fork_from is not null then
    select h.currency, h.week_starts_on, m.portion_factor
      into src_cur, src_week, factor
      from household_member m
      join household h on h.id = m.household_id and h.deleted_at is null
     where m.household_id = p_fork_from
       and m.auth_user_id = uid
       and m.deleted_at is null;
    if not found then
      raise exception 'You can only copy from a household you are in.'
        using errcode = '42501';
    end if;
  end if;

  insert into household (name, currency, backfilled_at, week_starts_on)
  values (v_name, v_cur, now(), coalesce(src_week, 1))
  returning id into hh;

  if p_fork_from is not null then
    perform fork_household_contents(p_fork_from, hh, src_cur = v_cur);
  else
    perform clone_template_vocab(hh);
  end if;

  insert into household_member (household_id, display_name, auth_user_id,
    sort_order, owns, portion_factor)
  values (hh, member_display_name(uid), uid, 0, true, coalesce(factor, 1));
  perform choose_household(uid, hh);

  return hh;
end;
$$;

comment on function create_household(text, text, uuid) is
  'Makes the caller''s one own household and puts them in it. Forks the '
  'vocabulary and recipes of p_fork_from when given (prices only when the '
  'currency matches), else clones the starter vocabulary.';

-- Puts the caller in another of their households. Idempotent.
create or replace function switch_household(p_household_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'switch_household() requires an authenticated caller';
  end if;

  if not exists (
    select 1
      from household_member m
      join household h on h.id = m.household_id and h.deleted_at is null
     where m.household_id = p_household_id
       and m.auth_user_id = uid
       and m.deleted_at is null
  ) then
    raise exception 'You are not in that household.' using errcode = '42501';
  end if;

  perform choose_household(uid, p_household_id);
  return p_household_id;
end;
$$;

comment on function switch_household(uuid) is
  'Puts this sign-in (and the caller''s next new one) in p_household_id: the '
  'next token is stamped with it. The app refreshes its session and re-syncs.';

-- Invites: server-only, reached through the two functions below.
create table household_invite (
  id           uuid primary key default gen_random_uuid(),
  household_id uuid not null references household(id),
  code         text not null unique
               constraint household_invite_code_shape check (code ~ '^[A-Z2-9]{8}$'),
  created_by   uuid not null references auth.users(id),
  created_at   timestamptz not null default now(),
  expires_at   timestamptz not null,
  used_at      timestamptz,
  used_by      uuid references auth.users(id)
);

comment on table household_invite is
  'A one-use code that seats one person in a household, made by a member and '
  'good for two days. Server-only: no client grant, reached through '
  'create_household_invite() and join_household().';

-- A miss is a code that matched nothing. Counted per person, so a code cannot
-- be guessed by brute force from one account.
create table household_invite_miss (
  auth_user_id uuid not null references auth.users(id),
  at           timestamptz not null default now()
);

comment on table household_invite_miss is
  'One row per join_household() code that matched nothing. Ten in an hour '
  'pause that person''s joins. Server-only.';

create index household_invite_miss_user_at on household_invite_miss (auth_user_id, at);

alter table household_invite enable row level security;
alter table household_invite_miss enable row level security;
grant all on household_invite, household_invite_miss to service_role;

-- A fresh code for the household the request acts in, replacing any unused
-- one. Refused once both seats are taken.
create or replace function create_household_invite()
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  uid      uuid := auth.uid();
  hh       uuid := current_household_id();
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  bytes    bytea;
  v_code   text;
  v_until  timestamptz := now() + interval '2 days';
  i        int;
begin
  if uid is null or hh is null then
    raise exception 'create_household_invite() requires a member'
      using errcode = '42501';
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

comment on function create_household_invite() is
  'A new one-use, two-day code for the caller''s current household, '
  'replacing any unused one. Refused when the household is full.';

-- Seats the caller with a code and puts them in that household. Expected
-- refusals come back as {"error": …} rather than raised, so the miss counter
-- commits: unknown, expired, used, full, slow_down. Success is
-- {"household_id": …}. Someone who left and comes back gets their old member
-- row (and so their place on old meals) back.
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
       set deleted_at = null, owns = false, sort_order = seats,
           updated_at = now()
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

comment on function join_household(text) is
  'Seats the caller in the household an invite code names and puts them in '
  'it. Returns {"household_id"} or {"error": unknown|expired|used|full|'
  'slow_down}; a miss is counted, ten an hour pause the caller.';

-- Leaves a household. Never the caller's last one. Their own household only
-- while nobody else is in it, and then the household goes too, which frees
-- the one they may own. Returns the household they are in afterwards.
create or replace function leave_household(p_household_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  mem household_member;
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

  if mem.owns then
    if exists (select 1 from household_member
                where household_id = p_household_id and deleted_at is null
                  and id <> mem.id) then
      raise exception 'Someone else still lives in your household.'
        using errcode = '23514',
              hint = 'Your own household can only go once you are its only member.';
    end if;
    update household set deleted_at = now(), updated_at = now()
     where id = p_household_id;
    update household_invite set expires_at = now()
     where household_id = p_household_id and used_at is null
       and expires_at > now();
  end if;

  update household_member
     set deleted_at = now(), updated_at = now()
   where id = mem.id;

  return current_household_id();
end;
$$;

comment on function leave_household(uuid) is
  'Leaves a household the caller is in, never their last. Their own one only '
  'while they are its only member, and then it is deleted too.';

revoke execute on function my_households() from public, anon;
revoke execute on function create_household(text, text, uuid) from public, anon;
revoke execute on function switch_household(uuid) from public, anon;
revoke execute on function create_household_invite() from public, anon;
revoke execute on function join_household(text) from public, anon;
revoke execute on function leave_household(uuid) from public, anon;
grant execute on function my_households() to authenticated;
grant execute on function create_household(text, text, uuid) to authenticated;
grant execute on function switch_household(uuid) to authenticated;
grant execute on function create_household_invite() to authenticated;
grant execute on function join_household(text) to authenticated;
grant execute on function leave_household(uuid) to authenticated;
