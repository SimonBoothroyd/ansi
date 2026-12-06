-- 0062_households.sql — each person may own one household, join another by
-- invite code, and move a phone between theirs; households can share one
-- cookbook (exec plan 0066, ADR-0019).
--
-- Joining is no longer automatic: a sign-up gets a household of their own,
-- and a second person arrives only with a code a member made. Which household
-- a phone is in is chosen per sign-in (`household_session`). The token hook
-- stamps it, and `current_household_id()` trusts that claim while the caller
-- is still a member. A household started from another shares its COOKBOOK
-- (`household.cookbook_id`): recipes, books and ingredients are keyed by the
-- cookbook, everything else by the household. Prices move off the shared
-- ingredient into `ingredient_price`, per household, because currencies differ.
--
-- THE LAST RELEASE: `ensure_onboarded` answers an existing member as before.
-- Every cookbook id equals its household's id until someone shares one, so its
-- reads and writes are unchanged. It still writes `ingredient.base_price_*`, so
-- a trigger copies those writes into `ingredient_price`.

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

alter table household_member
  add column here boolean not null default true;

comment on column household_member.here is
  'Whether this person is in this household now: it was their latest choice '
  '(choose_household). A new meal lists the members who are here. Someone '
  'in two households is here in one at a time. Synced; written only by the '
  'server.';

-- The cookbook a household reads and writes recipes, books and ingredients
-- in: the id of the household whose rows they are. Its own id unless it was
-- started sharing another's. Set once, at creation, by the server.
alter table household add column cookbook_id uuid references household(id);
update household set cookbook_id = id where cookbook_id is null;
alter table household alter column cookbook_id set not null;

create or replace function household_cookbook_default()
returns trigger
language plpgsql
as $$
begin
  new.cookbook_id := coalesce(new.cookbook_id, new.id);
  return new;
end;
$$;

create trigger household_cookbook_default
  before insert on household
  for each row execute function household_cookbook_default();

comment on column household.cookbook_id is
  'The household whose recipes, books and ingredients this one uses: itself, '
  'or the one it was started from (create_household p_share_from). Never '
  'changes. Cookbook rows carry the cookbook''s id in household_id.';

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

  -- The person is here, and nowhere else. `updated_at` moves only on the rows
  -- that change, so the partner's phone re-syncs just those.
  update household_member
     set here = (household_id = p_household), updated_at = now()
   where auth_user_id = p_uid
     and deleted_at is null
     and here is distinct from (household_id = p_household);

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
-- 3. Filling a new household's own cookbook: the starter vocabulary.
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
-- With p_share_from (a household they are a member of), it shares that
-- household's cookbook and starts on its week start; nothing is copied.
-- Without it, it gets a cookbook of its own with the starter vocabulary. The
-- new household becomes the one they are in.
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
    sort_order, owns, portion_factor)
  values (hh, member_display_name(uid), uid, 0, true, coalesce(factor, 1));
  perform choose_household(uid, hh);

  return hh;
end;
$$;

comment on function create_household(text, text, uuid) is
  'Makes the caller''s one own household and puts them in it. Shares the '
  'cookbook of p_share_from when given, else clones the starter vocabulary.';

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

-- ---------------------------------------------------------------------------
-- 6. The cookbook: who may read and write recipes, books and ingredients.
-- ---------------------------------------------------------------------------

create or replace function cookbook_of(p_household uuid)
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select cookbook_id from household where id = p_household;
$$;

comment on function cookbook_of(uuid) is
  'The cookbook a household uses (household.cookbook_id). The import and '
  'receipt functions match against it.';

revoke execute on function cookbook_of(uuid) from public, anon, authenticated;
grant execute on function cookbook_of(uuid) to service_role;

-- The cookbook this request reads and writes in: the current household's.
create or replace function current_cookbook_id()
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select cookbook_of(current_household_id());
$$;

comment on function current_cookbook_id() is
  'The cookbook of current_household_id(). The RLS anchor of the nine '
  'cookbook tables and of recipe_share.';

-- The nine cookbook tables' policies, from current_household_id() to
-- current_cookbook_id(). Same names, same shape (0002, 0003, 0004, 0009, 0048).
do $$
declare
  t record;
begin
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
      'create policy %I on %I for select using (household_id = current_cookbook_id())',
      t.pre || '_read', t.tbl);
    execute format(
      'create policy %I on %I for insert with check (household_id = current_cookbook_id())',
      t.pre || '_write', t.tbl);
    execute format(
      'create policy %I on %I for update using (household_id = current_cookbook_id()) '
      'with check (household_id = current_cookbook_id())',
      t.pre || '_update', t.tbl);
  end loop;
end;
$$;

-- A share link belongs to its recipe, so to the cookbook.
drop policy recipe_share_read on recipe_share;
create policy recipe_share_read on recipe_share
  for select using (household_id = current_cookbook_id());

-- 0054's two functions, reading the cookbook instead of the household.
create or replace function share_recipe(p_recipe_id uuid)
returns text
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_household uuid := current_cookbook_id();
  v_token     text;
begin
  if v_household is null
     or not exists (
       select 1 from recipe r
        where r.id = p_recipe_id
          and r.household_id = v_household
          and r.deleted_at is null) then
    raise exception 'no recipe % you can share', p_recipe_id
      using errcode = '42501';
  end if;

  perform pg_advisory_xact_lock(hashtext('share_recipe:' || p_recipe_id::text));

  select s.token into v_token
    from recipe_share s
   where s.recipe_id = p_recipe_id
     and s.deleted_at is null;

  if v_token is null then
    v_token := rtrim(translate(
      encode(gen_random_bytes(16), 'base64'), '+/', '-_'), '=');
    insert into recipe_share (household_id, recipe_id, token)
    values (v_household, p_recipe_id, v_token);
  end if;

  return v_token;
end
$$;

create or replace function unshare_recipe(p_recipe_id uuid)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_household uuid := current_cookbook_id();
begin
  if v_household is null
     or not exists (
       select 1 from recipe r
        where r.id = p_recipe_id
          and r.household_id = v_household) then
    raise exception 'no recipe % you can unshare', p_recipe_id
      using errcode = '42501';
  end if;

  update recipe_share
     set deleted_at = now()
   where recipe_id = p_recipe_id
     and deleted_at is null;

  return found;
end
$$;

-- 0048's fence, comparing the measure with the writer's cookbook: a week's
-- override row belongs to the household, the measure to its cookbook. A
-- recipe line is itself a cookbook row, whose cookbook is itself. Security
-- definer now, to read cookbook_of(); the comparison below is the whole fence.
create or replace function recipe_measure_line_is_the_components_own()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  m_recipe    uuid;
  m_household uuid;
  m_deleted   timestamptz;
  pointing_at_it_now boolean;
begin
  if tg_op = 'INSERT' then
    pointing_at_it_now := true;
  else
    pointing_at_it_now :=
      old.recipe_measure_id is distinct from new.recipe_measure_id;
  end if;

  select rm.recipe_id, rm.household_id, rm.deleted_at
    into m_recipe, m_household, m_deleted
  from recipe_measure rm
  where rm.id = new.recipe_measure_id;

  if not found or m_household is distinct from cookbook_of(new.household_id) then
    raise exception
      'recipe_measure % is not a measure in this household',
      new.recipe_measure_id
      using errcode = '23503';
  end if;

  if new.sub_recipe_id is distinct from m_recipe then
    raise exception
      'recipe_measure % belongs to recipe %, not to the component recipe %',
      new.recipe_measure_id, m_recipe, new.sub_recipe_id
      using errcode = '23514';
  end if;

  if m_deleted is not null and pointing_at_it_now then
    raise exception
      'recipe_measure % has been retired — a line cannot be pointed at it',
      new.recipe_measure_id
      using errcode = '23514';
  end if;

  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- 7. Prices are the household's: `ingredient_price`.
-- ---------------------------------------------------------------------------

-- A base price (0051, 0052) on a shared ingredient would be one household's
-- dollars and the other's euros in one slot. So it moves to its own row per
-- household. No unique key (0011's doctrine): two phones setting a price
-- offline both land, and the latest `set_at` is the price.
create table ingredient_price (
  id                uuid primary key default gen_random_uuid(),
  household_id      uuid not null references household(id),
  ingredient_id     uuid not null references ingredient(id),
  cents             int not null check (cents > 0),
  pack_basis_amount numeric not null check (pack_basis_amount > 0),
  pack_amount       numeric check (pack_amount > 0),
  pack_unit         text,
  measure_id        uuid references ingredient_measure(id),
  store             text,
  set_at            timestamptz not null,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  deleted_at        timestamptz,
  constraint ingredient_price_unit_needs_an_amount
    check (pack_unit is null or pack_amount is not null)
);

comment on table ingredient_price is
  'What a household usually pays for a pack of an ingredient, in its own '
  'currency (0051''s base price, per household since 0062). The latest live '
  'set_at wins; clearing soft-deletes.';

create index ingredient_price_household_idx on ingredient_price (household_id);
create index ingredient_price_ingredient_idx on ingredient_price (ingredient_id);

-- The ingredient must be in the household's cookbook.
create or replace function ingredient_price_is_the_cookbooks()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if (select household_id from ingredient where id = new.ingredient_id)
     is distinct from cookbook_of(new.household_id) then
    raise exception 'ingredient % is not in this household''s cookbook',
      new.ingredient_id using errcode = '23503';
  end if;
  return new;
end;
$$;

create trigger ingredient_price_is_the_cookbooks
  before insert or update of ingredient_id, household_id on ingredient_price
  for each row execute function ingredient_price_is_the_cookbooks();

alter table ingredient_price enable row level security;

create policy ingredient_price_read on ingredient_price
  for select using (household_id = current_household_id());
create policy ingredient_price_write on ingredient_price
  for insert with check (household_id = current_household_id());
create policy ingredient_price_update on ingredient_price
  for update using (household_id = current_household_id())
  with check (household_id = current_household_id());

grant select, insert, update on ingredient_price to authenticated;
grant all on ingredient_price to service_role;

alter publication powersync add table ingredient_price;

-- Every base price there is, into the household whose ingredient it is.
insert into ingredient_price (household_id, ingredient_id, cents,
  pack_basis_amount, pack_amount, pack_unit, measure_id, store, set_at,
  created_at, updated_at)
select i.household_id, i.id, i.base_price_cents, i.base_price_pack_basis_amount,
  i.base_price_pack_amount, i.base_price_pack_unit, i.base_price_measure_id,
  i.base_price_store, i.base_price_set_at, i.updated_at, i.updated_at
from ingredient i
join household h on h.id = i.household_id and not h.is_template
where i.base_price_cents is not null;

-- The last release still writes `ingredient.base_price_*`. Each such write
-- becomes the price of the ingredient's own household, which is the only
-- household that build can be in. Nothing on this build writes those columns.
create or replace function ingredient_base_price_follows()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update ingredient_price
     set deleted_at = now(), updated_at = now()
   where household_id = new.household_id
     and ingredient_id = new.id
     and deleted_at is null;
  if new.base_price_cents is not null then
    insert into ingredient_price (household_id, ingredient_id, cents,
      pack_basis_amount, pack_amount, pack_unit, measure_id, store, set_at)
    values (new.household_id, new.id, new.base_price_cents,
      new.base_price_pack_basis_amount, new.base_price_pack_amount,
      new.base_price_pack_unit, new.base_price_measure_id,
      new.base_price_store, new.base_price_set_at);
  end if;
  return null;
end;
$$;

create trigger ingredient_base_price_follows
  after update of base_price_cents, base_price_pack_basis_amount,
    base_price_pack_amount, base_price_pack_unit, base_price_measure_id,
    base_price_set_at, base_price_store on ingredient
  for each row
  when ((old.base_price_cents, old.base_price_pack_basis_amount,
         old.base_price_pack_amount, old.base_price_pack_unit,
         old.base_price_measure_id, old.base_price_set_at,
         old.base_price_store)
        is distinct from
        (new.base_price_cents, new.base_price_pack_basis_amount,
         new.base_price_pack_amount, new.base_price_pack_unit,
         new.base_price_measure_id, new.base_price_set_at,
         new.base_price_store))
  execute function ingredient_base_price_follows();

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
