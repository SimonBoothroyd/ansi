-- pgTAP: household isolation + usda_food server-only (docs/SECURITY.md).
--
-- RLS keeps one household out of another's rows, and usda_food never reaches a
-- client role. Within one household, RLS asks whether a row's home is one of
-- the household's, not whether it is the claim's (0063), so a write queued
-- in one home lands after its person moves to another. Data-driven: `iso_case` lists EVERY household-scoped table with
-- a cross-household insert to reject, and the assertions fan out over it — a
-- new table costs one setup row + one case row (do add it: the sync rules in
-- docker/powersync.yaml mirror exactly these boundaries). Run by
-- `supabase test db`.

begin;
-- 35 tables x (select isolation + cross-household insert rejection)
-- + current_household_id + 4 recipe.favorite checks + 2 usda_food checks
-- + 2 household column-grant checks + 4 usda_search_* denials
-- + 9 two-homes checks + 3 feast planning functions.
select plan(97);

-- Two households, one member each, and one row per household in every
-- household-scoped table (A-side ids aaaaaaaa-…, B-side bbbbbbbb-…).
insert into auth.users (instance_id, id, aud, role, email) values
 ('00000000-0000-0000-0000-000000000000','11111111-1111-1111-1111-111111111111','authenticated','authenticated','a@x.com'),
 ('00000000-0000-0000-0000-000000000000','22222222-2222-2222-2222-222222222222','authenticated','authenticated','b@x.com');
insert into household (id, name) values
 ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','House A'),
 ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','House B');
insert into household_member (id, household_id, display_name, auth_user_id) values
 ('aaaaaaaa-0000-0000-0000-000000000016','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','A1','11111111-1111-1111-1111-111111111111'),
 ('bbbbbbbb-0000-0000-0000-000000000016','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','B1','22222222-2222-2222-2222-222222222222');
insert into ingredient (id, household_id, canonical_name, default_unit, match_text) values
 ('aaaaaaaa-0000-0000-0000-000000000001','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','Flour','g','flour'),
 ('bbbbbbbb-0000-0000-0000-000000000001','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','Sugar','g','sugar');
insert into ingredient_alias (household_id, ingredient_id, alias_text, match_text, source) values
 ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000001','plain flour','plain flour','manual'),
 ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000001','caster sugar','caster sugar','manual');
insert into ingredient_measure (id, household_id, ingredient_id, label, basis_amount) values
 ('aaaaaaaa-0000-0000-0000-000000000011','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000001','bag',1000),
 ('bbbbbbbb-0000-0000-0000-000000000011','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000001','bag',500);
insert into book (id, household_id, name) values
 ('aaaaaaaa-0000-0000-0000-000000000002','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','Book A'),
 ('bbbbbbbb-0000-0000-0000-000000000002','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','Book B');
insert into book_section (id, household_id, book_id, name) values
 ('aaaaaaaa-0000-0000-0000-000000000003','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000002','Weeknight'),
 ('bbbbbbbb-0000-0000-0000-000000000003','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000002','Weeknight');
insert into recipe (id, household_id, title) values
 ('aaaaaaaa-0000-0000-0000-000000000004','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','Bread A'),
 ('bbbbbbbb-0000-0000-0000-000000000004','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','Bread B');
insert into ingredient_group (id, household_id, recipe_id) values
 ('aaaaaaaa-0000-0000-0000-000000000005','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000004'),
 ('bbbbbbbb-0000-0000-0000-000000000005','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000004');
insert into recipe_line_item (id, household_id, group_id, ingredient_id, unit) values
 ('aaaaaaaa-0000-0000-0000-000000000006','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000005','aaaaaaaa-0000-0000-0000-000000000001','g'),
 ('bbbbbbbb-0000-0000-0000-000000000006','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000005','bbbbbbbb-0000-0000-0000-000000000001','g');
insert into recipe_measure (id, household_id, recipe_id, label, amount, unit) values
 ('aaaaaaaa-0000-0000-0000-000000000014','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000004','loaf',900,'g'),
 ('bbbbbbbb-0000-0000-0000-000000000014','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000004','roll',75,'g');
insert into recipe_share (id, household_id, recipe_id, token) values
 ('aaaaaaaa-0000-0000-0000-000000000015','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000004','aaaaaaaaaaaaaaaaaaaaaa'),
 ('bbbbbbbb-0000-0000-0000-000000000015','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000004','bbbbbbbbbbbbbbbbbbbbbb');
insert into week_plan (id, household_id, week_start_date) values
 ('aaaaaaaa-0000-0000-0000-000000000007','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','2026-01-05'),
 ('bbbbbbbb-0000-0000-0000-000000000007','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','2026-01-05');
insert into plan_entry (id, household_id, week_plan_id, day_of_week, meal_slot, recipe_id) values
 ('aaaaaaaa-0000-0000-0000-000000000008','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000007',0,'Dinner','aaaaaaaa-0000-0000-0000-000000000004'),
 ('bbbbbbbb-0000-0000-0000-000000000008','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000007',0,'Dinner','bbbbbbbb-0000-0000-0000-000000000004');
insert into meal_eaten (id, household_id, plan_entry_id, member_id, eaten_at) values
 ('aaaaaaaa-0000-0000-0000-000000000017','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000008','aaaaaaaa-0000-0000-0000-000000000016','2026-01-05T19:00:00Z'),
 ('bbbbbbbb-0000-0000-0000-000000000017','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000008','bbbbbbbb-0000-0000-0000-000000000016','2026-01-05T19:00:00Z');
insert into batch_leftover (id, household_id, plan_entry_id, binned) values
 ('aaaaaaaa-0000-0000-0000-000000000018','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000008',1),
 ('bbbbbbbb-0000-0000-0000-000000000018','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000008',1);
insert into leftover (id, household_id, place, recipe_id, portions, since) values
 ('aaaaaaaa-0000-0000-0000-000000000019','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','freezer','aaaaaaaa-0000-0000-0000-000000000004',2,'2026-01-05'),
 ('bbbbbbbb-0000-0000-0000-000000000019','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','freezer','bbbbbbbb-0000-0000-0000-000000000004',2,'2026-01-05');
insert into cooking (id, household_id, recipe_id) values
 ('aaaaaaaa-0000-0000-0000-00000000001a','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000004'),
 ('bbbbbbbb-0000-0000-0000-00000000001a','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000004');
insert into cooking_change (id, household_id, cooking_id, fridge) values
 ('aaaaaaaa-0000-0000-0000-00000000001b','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-00000000001a',-1),
 ('bbbbbbbb-0000-0000-0000-00000000001b','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-00000000001a',-1);
insert into made_batch (id, household_id, recipe_id, batches, made_on) values
 ('aaaaaaaa-0000-0000-0000-000000000031','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000004',1,'2026-01-05'),
 ('bbbbbbbb-0000-0000-0000-000000000031','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000004',1,'2026-01-05');
insert into made_batch_change (id, household_id, made_batch_id, batches) values
 ('aaaaaaaa-0000-0000-0000-000000000032','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000031',-0.5),
 ('bbbbbbbb-0000-0000-0000-000000000032','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000031',-0.5);
insert into feast_breakdown (id, household_id, key, recipe_id, servings, schema_version, model, breakdown) values
 ('aaaaaaaa-0000-0000-0000-00000000001c','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',repeat('a',64),'aaaaaaaa-0000-0000-0000-000000000004',4,1,'claude-opus-5-5','{"dish":"bread-a","tasks":[]}'),
 ('bbbbbbbb-0000-0000-0000-00000000001c','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',repeat('b',64),'bbbbbbbb-0000-0000-0000-000000000004',4,1,'claude-opus-5-5','{"dish":"bread-b","tasks":[]}');
insert into feast (id, household_id, week_plan_id, day_of_week, meal_slot, name, eat_at) values
 ('aaaaaaaa-0000-0000-0000-00000000001d','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000007',0,'Dinner','Feast A','14:00'),
 ('bbbbbbbb-0000-0000-0000-00000000001d','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000007',0,'Dinner','Feast B','14:00');
insert into feast_plan (id, household_id, feast_id) values
 ('aaaaaaaa-0000-0000-0000-00000000001e','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-00000000001d'),
 ('bbbbbbbb-0000-0000-0000-00000000001e','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-00000000001d');
insert into feast_tick (id, household_id, feast_id, task_id, plan_planned_at, ticked_at) values
 ('aaaaaaaa-0000-0000-0000-00000000001f','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-00000000001d','peel','2026-01-05T09:00:00Z','2026-01-05T12:00:00Z'),
 ('bbbbbbbb-0000-0000-0000-00000000001f','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-00000000001d','peel','2026-01-05T09:00:00Z','2026-01-05T12:00:00Z');
insert into feast_nudge (id, household_id, feast_id, plan_planned_at, minutes, nudged_at) values
 ('aaaaaaaa-0000-0000-0000-000000000020','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-00000000001d','2026-01-05T09:00:00Z',5,'2026-01-05T12:00:00Z'),
 ('bbbbbbbb-0000-0000-0000-000000000020','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-00000000001d','2026-01-05T09:00:00Z',5,'2026-01-05T12:00:00Z');
insert into feast_run (id, household_id, feast_id, fingerprint, inputs) values
 ('aaaaaaaa-0000-0000-0000-000000000021','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-00000000001d',repeat('a',64),'{}'),
 ('bbbbbbbb-0000-0000-0000-000000000021','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-00000000001d',repeat('b',64),'{}');
insert into feast_run_dish (id, household_id, run_id, idx, dish, title, payload) values
 ('aaaaaaaa-0000-0000-0000-000000000022','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000021',0,'bread','Bread A','{}'),
 ('bbbbbbbb-0000-0000-0000-000000000022','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000021',0,'bread','Bread B','{}');
insert into feast_extension (id, household_id, feast_id, task_id, plan_planned_at, minutes, extended_at) values
 ('aaaaaaaa-0000-0000-0000-000000000022','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-00000000001d','peel','2026-01-05T09:00:00Z',1,'2026-01-05T12:00:00Z'),
 ('bbbbbbbb-0000-0000-0000-000000000022','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-00000000001d','peel','2026-01-05T09:00:00Z',1,'2026-01-05T12:00:00Z');
insert into feast_start (id, household_id, feast_id, task_id, plan_planned_at, started_at) values
 ('aaaaaaaa-0000-0000-0000-000000000023','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-00000000001d','peel','2026-01-05T09:00:00Z','2026-01-05T12:00:00Z'),
 ('bbbbbbbb-0000-0000-0000-000000000023','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-00000000001d','peel','2026-01-05T09:00:00Z','2026-01-05T12:00:00Z');
insert into feast_edit (id, household_id, feast_id, plan_planned_at, edited_at) values
 ('aaaaaaaa-0000-0000-0000-000000000024','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-00000000001d','2026-01-05T09:00:00Z','2026-01-05T12:00:00Z'),
 ('bbbbbbbb-0000-0000-0000-000000000024','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-00000000001d','2026-01-05T09:00:00Z','2026-01-05T12:00:00Z');
insert into push_device (id, household_id, member_id, auth_user_id, platform, form, token) values
 ('aaaaaaaa-0000-0000-0000-000000000021','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000016','11111111-1111-1111-1111-111111111111','android','phone','fcm-a'),
 ('bbbbbbbb-0000-0000-0000-000000000021','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000016','22222222-2222-2222-2222-222222222222','android','phone','fcm-b');
insert into shopping_list_entry (id, household_id, ingredient_id) values
 ('aaaaaaaa-0000-0000-0000-000000000009','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000001'),
 ('bbbbbbbb-0000-0000-0000-000000000009','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000001');
insert into shopping_list_contribution (id, household_id, entry_id, quantity, unit) values
 ('aaaaaaaa-0000-0000-0000-000000000010','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000009',1,'g'),
 ('bbbbbbbb-0000-0000-0000-000000000010','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000009',1,'g');
insert into receipt (id, household_id, store, purchased_at, source) values
 ('aaaaaaaa-0000-0000-0000-000000000012','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','TJ''s','2026-01-06T10:00:00Z','manual'),
 ('bbbbbbbb-0000-0000-0000-000000000012','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','Whole Foods','2026-01-06T10:00:00Z','manual');
insert into receipt_line (id, household_id, receipt_id, ingredient_id, cents, kind, pack_basis_amount) values
 ('aaaaaaaa-0000-0000-0000-000000000013','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-0000-0000-0000-000000000012','aaaaaaaa-0000-0000-0000-000000000001',349,'item',454),
 ('bbbbbbbb-0000-0000-0000-000000000013','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000012','bbbbbbbb-0000-0000-0000-000000000001',329,'item',454);
insert into usda_food (fdc_id, description, match_text) values
 (1,'Flour, all purpose','flour all purpose');

-- The cases: every household-scoped table, with the cross-household insert A
-- will attempt (targeting House B, using B's own FK rows so ONLY the household
-- boundary can reject it). household / household_member have no client insert
-- path at all — no grant, no policy — so they fail on the grant, not RLS.
create table iso_case (ord int primary key, tbl text, cross_insert text, errmsg text);
insert into iso_case values
 (1,  'household',
      $$ insert into household (name) values ('Intruder House') $$,
      'permission denied for table household'),
 (2,  'household_member',
      $$ insert into household_member (household_id, display_name, auth_user_id)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','Intruder','11111111-1111-1111-1111-111111111111') $$,
      'permission denied for table household_member'),
 (3,  'ingredient',
      $$ insert into ingredient (household_id, canonical_name, default_unit, match_text)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','Contraband','g','contraband') $$,
      'new row violates row-level security policy for table "ingredient"'),
 (4,  'ingredient_alias',
      $$ insert into ingredient_alias (household_id, ingredient_id, alias_text, match_text, source)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000001','x','x','manual') $$,
      'new row violates row-level security policy for table "ingredient_alias"'),
 (5,  'book',
      $$ insert into book (household_id, name)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','Contraband Book') $$,
      'new row violates row-level security policy for table "book"'),
 (6,  'book_section',
      $$ insert into book_section (household_id, book_id, name)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000002','x') $$,
      'new row violates row-level security policy for table "book_section"'),
 (7,  'recipe',
      $$ insert into recipe (household_id, title)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','Contraband Bread') $$,
      'new row violates row-level security policy for table "recipe"'),
 (8,  'ingredient_group',
      $$ insert into ingredient_group (household_id, recipe_id)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000004') $$,
      'new row violates row-level security policy for table "ingredient_group"'),
 (9,  'recipe_line_item',
      $$ insert into recipe_line_item (household_id, group_id, ingredient_id, unit)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000005','bbbbbbbb-0000-0000-0000-000000000001','g') $$,
      'new row violates row-level security policy for table "recipe_line_item"'),
 (10, 'week_plan',
      $$ insert into week_plan (household_id, week_start_date)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','2026-01-12') $$,
      'new row violates row-level security policy for table "week_plan"'),
 (11, 'plan_entry',
      $$ insert into plan_entry (household_id, week_plan_id, day_of_week, meal_slot, recipe_id)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000007',1,'Lunch','bbbbbbbb-0000-0000-0000-000000000004') $$,
      'new row violates row-level security policy for table "plan_entry"'),
 (12, 'shopping_list_entry',
      $$ insert into shopping_list_entry (household_id, free_text)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','paper towels') $$,
      'new row violates row-level security policy for table "shopping_list_entry"'),
 (13, 'shopping_list_contribution',
      $$ insert into shopping_list_contribution (household_id, entry_id, quantity, unit)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000009',1,'g') $$,
      'new row violates row-level security policy for table "shopping_list_contribution"'),
 (14, 'ingredient_measure',
      $$ insert into ingredient_measure (household_id, ingredient_id, label, basis_amount)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000001','sack',2000) $$,
      'new row violates row-level security policy for table "ingredient_measure"'),
 (15, 'receipt',
      $$ insert into receipt (household_id, store, purchased_at, source)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','Contraband Market','2026-01-07T10:00:00Z','manual') $$,
      'new row violates row-level security policy for table "receipt"'),
 (16, 'receipt_line',
      $$ insert into receipt_line (household_id, receipt_id, ingredient_id, cents, kind)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000012','bbbbbbbb-0000-0000-0000-000000000001',199,'item') $$,
      'new row violates row-level security policy for table "receipt_line"'),
 (17, 'recipe_measure',
      $$ insert into recipe_measure (household_id, recipe_id, label, amount, unit)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000004','contraband',4,'g') $$,
      'new row violates row-level security policy for table "recipe_measure"'),
 -- No client write path at all (0054): a share is minted by share_recipe().
 (18, 'recipe_share',
      $$ insert into recipe_share (household_id, recipe_id, token)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000004','cccccccccccccccccccccc') $$,
      'permission denied for table recipe_share'),
 -- B's own member and meal, so only the household boundary can refuse it.
 (19, 'meal_eaten',
      $$ insert into meal_eaten (household_id, plan_entry_id, member_id, eaten_at)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000008','bbbbbbbb-0000-0000-0000-000000000016','2026-01-05T19:00:00Z') $$,
      'new row violates row-level security policy for table "meal_eaten"'),
 (20, 'batch_leftover',
      $$ insert into batch_leftover (household_id, plan_entry_id, kept)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000008',1) $$,
      'new row violates row-level security policy for table "batch_leftover"'),
 (21, 'leftover',
      $$ insert into leftover (household_id, place, recipe_id, portions, since)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','fridge','bbbbbbbb-0000-0000-0000-000000000004',1,'2026-01-06') $$,
      'new row violates row-level security policy for table "leftover"'),
 (22, 'cooking',
      $$ insert into cooking (household_id, recipe_id)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000004') $$,
      'new row violates row-level security policy for table "cooking"'),
 (23, 'cooking_change',
      $$ insert into cooking_change (household_id, cooking_id, freezer)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-00000000001a',1) $$,
      'new row violates row-level security policy for table "cooking_change"'),
 (24, 'feast_breakdown',
      $$ insert into feast_breakdown (household_id, key, recipe_id, servings, schema_version, model, breakdown)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',repeat('c',64),'bbbbbbbb-0000-0000-0000-000000000004',4,1,'claude-opus-5-5','{"dish":"x","tasks":[]}') $$,
      'new row violates row-level security policy for table "feast_breakdown"'),
 (25, 'feast',
      $$ insert into feast (household_id, week_plan_id, day_of_week, meal_slot, name, eat_at)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000007',1,'Lunch','Not mine','13:00') $$,
      'new row violates row-level security policy for table "feast"'),
 (26, 'feast_plan',
      $$ insert into feast_plan (household_id, feast_id)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-00000000001d') $$,
      'new row violates row-level security policy for table "feast_plan"'),
 (27, 'feast_tick',
      $$ insert into feast_tick (household_id, feast_id, task_id, plan_planned_at, ticked_at)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-00000000001d','peel',now(),now()) $$,
      'new row violates row-level security policy for table "feast_tick"'),
 (28, 'feast_nudge',
      $$ insert into feast_nudge (household_id, feast_id, plan_planned_at, minutes, nudged_at)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-00000000001d',now(),5,now()) $$,
      'new row violates row-level security policy for table "feast_nudge"'),
 -- A run's replies have no SELECT at all (0069), so only these two read;
 -- no device inserts either (0071): feast_plan_start is the door.
 (29, 'feast_run',
      $$ insert into feast_run (household_id, feast_id, fingerprint, inputs)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-00000000001d',repeat('c',64),'{}') $$,
      'permission denied for table feast_run'),
 (30, 'feast_run_dish',
      $$ insert into feast_run_dish (household_id, run_id, idx, dish, title, payload)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000021',1,'x','X','{}') $$,
      'permission denied for table feast_run_dish'),
 -- No client write path at all (0070): a device registers by push_device_register().
 (31, 'push_device',
      $$ insert into push_device (id, household_id, member_id, auth_user_id, platform, form, token)
         values (gen_random_uuid(),'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000016','22222222-2222-2222-2222-222222222222','android','phone','x') $$,
      'permission denied for table push_device'),
 (32, 'feast_extension',
      $$ insert into feast_extension (household_id, feast_id, task_id, plan_planned_at, minutes, extended_at)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-00000000001d','peel',now(),1,now()) $$,
      'new row violates row-level security policy for table "feast_extension"'),
 (33, 'feast_start',
      $$ insert into feast_start (household_id, feast_id, task_id, plan_planned_at, started_at)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-00000000001d','peel',now(),now()) $$,
      'new row violates row-level security policy for table "feast_start"'),
 (34, 'feast_edit',
      $$ insert into feast_edit (household_id, feast_id, plan_planned_at, edited_at)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-00000000001d',now(),now()) $$,
      'new row violates row-level security policy for table "feast_edit"'),
 (35, 'made_batch',
      $$ insert into made_batch (household_id, recipe_id, batches, made_on)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000004',1,'2026-01-06') $$,
      'new row violates row-level security policy for table "made_batch"'),
 (36, 'made_batch_change',
      $$ insert into made_batch_change (household_id, made_batch_id, batches)
         values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-0000-0000-0000-000000000031',1) $$,
      'new row violates row-level security policy for table "made_batch_change"');
grant select on iso_case to authenticated;

-- Row-count helper. Invoker rights, so when called as `authenticated` the
-- count is what RLS lets that role see. Rolled back with everything else.
create function iso_visible_rows(tbl text) returns int
language plpgsql as $fn$
declare n int;
begin
  execute format('select count(*) from %I', tbl) into n;
  return n;
end
$fn$;
grant execute on function iso_visible_rows(text) to authenticated;

-- Act as authenticated user A.
set local role authenticated;
set local request.jwt.claims = '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}';

select is(
  current_household_id(),
  'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid,
  'current_household_id() resolves A from membership'
);

-- Select isolation: exactly one visible row per table — A's own. (Seeded
-- template rows don't count either: the template household has no members.)
select is(
  iso_visible_rows(tbl), 1,
  tbl || ': A sees exactly one row — its own (RLS filters everything else)'
) from iso_case order by ord;

-- Write isolation: A cannot insert into House B (nor create households or
-- memberships at all — those are onboarding-only, SECURITY DEFINER paths).
select throws_ok(cross_insert, '42501', errmsg,
  tbl || ': cross-household insert is rejected'
) from iso_case order by ord;

-- A feast's planning is read, started and answered through functions
-- (0071), each held to the caller's homes.
select is(
  feast_planning('bbbbbbbb-0000-0000-0000-00000000001d') -> 'feast', 'null'::jsonb,
  'feast_planning: A reads nothing of House B''s feast');
select is(
  feast_plan_start('bbbbbbbb-0000-0000-0000-00000000001d', gen_random_uuid(), 'plan',
                   repeat('c', 64), '{"dishes": 1}',
                   '[{"dish":"x","title":"X","payload":{}}]') ->> 'outcome',
  'gone', 'feast_plan_start: A cannot plan House B''s feast');
select is(
  feast_plan_reply('bbbbbbbb-0000-0000-0000-000000000021', gen_random_uuid(), 'stop') ->> 'status',
  'gone', 'feast_plan_reply: A cannot stop House B''s run');

-- recipe.favorite (0011) is client-writable through the existing recipe
-- update policy — the app's Favorites star writes it directly…
select lives_ok(
  $$ update recipe set favorite = true
     where id = 'aaaaaaaa-0000-0000-0000-000000000004' $$,
  'A can favorite their own recipe (0011)'
);
select is(
  (select favorite from recipe
     where id = 'aaaaaaaa-0000-0000-0000-000000000004'),
  true,
  'the favorite flag round-trips'
);
-- …and RLS keeps A's stars off B's recipes: the update runs without error
-- but matches no rows (verified from outside RLS further down).
select lives_ok(
  $$ update recipe set favorite = true
     where id = 'bbbbbbbb-0000-0000-0000-000000000004' $$,
  'favoriting another household''s recipe does not error (RLS filters it)'
);

-- The household column grants (0008). `authenticated` may rename its own
-- household and soft-delete it, and nothing else: a household that could flip
-- its own `is_template` would become the clone source every future onboarder
-- copies from, and one that could rewrite its `id` could walk into another's
-- rows. Both are refused by the column grant, not by RLS, so they raise 42501
-- rather than filtering to zero rows — which is why they need naming here: a
-- single later `grant update on household` reopens both in silence.
select throws_ok(
  $$ update household set is_template = true
     where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  '42501',
  'permission denied for table household',
  'a household cannot mark itself a template (the onboarding clone source)'
);
select throws_ok(
  $$ update household set id = 'cccccccc-cccc-cccc-cccc-cccccccccccc'
     where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  '42501',
  'permission denied for table household',
  'a household cannot rewrite its own id'
);

-- usda_food is server-side only (ADR-0005): denied to clients…
select throws_ok(
  $$ select count(*) from usda_food $$,
  '42501',
  'permission denied for table usda_food',
  'usda_food is denied to the authenticated (client) role'
);

-- …and so is the search index derived from it (0029, RLS added in 0030): same
-- reference set in a different shape, so the same posture — no grant, no
-- policy, reached only through the security-definer probe.
select throws_ok(
  format('select count(*) from %I', tbl),
  '42501',
  'permission denied for table ' || tbl,
  tbl || ' is denied to the authenticated (client) role'
) from (values ('usda_search_doc'), ('usda_search_stats'),
               ('usda_search_term'), ('usda_search_token')) as s(tbl)
  order by tbl;

-- …but reachable server-side.
reset role;
-- Seen from outside RLS: A's cross-household favorite update matched no rows.
select is(
  (select favorite from recipe
     where id = 'bbbbbbbb-0000-0000-0000-000000000004'),
  false,
  'the cross-household favorite never landed (RLS matched no rows)'
);
set local role service_role;
select is(
  (select count(*) from usda_food where fdc_id = 1)::int, 1,
  'service_role can read usda_food'
);

-- ---------------------------------------------------------------------------
-- One household, two homes (0063). A1 adds Annex to House A's household and
-- moves there: their token now names Annex. Their phone still holds writes
-- it queued in House A.
-- ---------------------------------------------------------------------------

reset role;
insert into household (id, name, cookbook_id) values
 ('aaaaaaaa-aaaa-aaaa-aaaa-00000000a2a2','Annex','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
insert into household_member (id, household_id, display_name, auth_user_id) values
 ('aaaaaaaa-0000-0000-0000-0000000a2a16','aaaaaaaa-aaaa-aaaa-aaaa-00000000a2a2','A1','11111111-1111-1111-1111-111111111111');

set local role authenticated;
set local request.jwt.claims = '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated","household_id":"aaaaaaaa-aaaa-aaaa-aaaa-00000000a2a2"}';
select is(current_household_id(), 'aaaaaaaa-aaaa-aaaa-aaaa-00000000a2a2'::uuid,
  'A1''s token names Annex, where they live now');
select lives_ok(
  $$ insert into week_plan (id, household_id, week_start_date)
     values ('aaaaaaaa-0000-0000-0000-0000000a2a07','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','2026-01-12') $$,
  'a week queued in House A before the move lands after it');
select lives_ok(
  $$ update plan_entry set portions = 3
      where id = 'aaaaaaaa-0000-0000-0000-000000000008' $$,
  'and an edit queued to House A''s meal');
select is(
  (select portions from plan_entry where id = 'aaaaaaaa-0000-0000-0000-000000000008'),
  3, 'which lands where it was made');
select lives_ok(
  $$ update meal_eaten set eaten_at = '2026-01-05T20:00:00Z'
      where id = 'aaaaaaaa-0000-0000-0000-000000000017' $$,
  'their own tick in House A, made as their House A row, still moves');
select lives_ok(
  $$ insert into recipe (household_id, title)
     values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','Annex soup') $$,
  'the household''s recipes are Annex''s too');
select throws_ok(
  $$ insert into week_plan (household_id, week_start_date)
     values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','2026-01-12') $$,
  '42501', null, 'House B is still another household');

-- A1 leaves the household altogether: what their phone still queues there is
-- refused, the one way an edit is lost.
reset role;
update household_member set deleted_at = now()
 where auth_user_id = '11111111-1111-1111-1111-111111111111';
set local role authenticated;
select throws_ok(
  $$ insert into week_plan (household_id, week_start_date)
     values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','2026-01-19') $$,
  '42501', null, 'after leaving, a queued write to the household is refused');
select is(iso_visible_rows('recipe'), 0, 'and nothing of it is readable');

select * from finish();
rollback;
