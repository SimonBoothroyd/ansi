-- 0067_feast_cook_count.sql — a feast's cooks are a number, never names
-- (exec plan 0070).
--
-- Everyone cooks from the one plan, mostly on the shared tablet, and whoever
-- is free takes the next job, so nobody is named and no task carries a cook.
-- The feast says only how many are cooking, 1 to 4, and the plan never has
-- more hands-on jobs at once than that. `feast.cooks` turns from a list of
-- named cooks into that count: each row keeps as many as it named, held to
-- 1..4, so an empty list reads as one.
--
-- 0065 is not on the cloud yet: there the two land together. No build that
-- reads `feast` has shipped, so no release reads the list this replaces.

alter table feast drop constraint feast_cooks_is_array;
alter table feast alter column cooks drop default;
alter table feast
  alter column cooks type smallint
  using least(greatest(jsonb_array_length(cooks), 1), 4)::smallint;
alter table feast alter column cooks set default 1;
alter table feast
  add constraint feast_cooks_range check (cooks between 1 and 4);

comment on column feast.cooks is
  'How many are cooking, 1 to 4; nobody is named. Its one use is the cap: the '
  'plan never has more hands-on jobs going at once than this.';
