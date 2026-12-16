-- 0066_portion_factor_as_typed.sql — a usual portion keeps the value typed.
--
-- The Account page takes a usual portion as typed (plan 0071): ⅔ is a
-- portion a person eats, and `numeric(4,2)` cut it to 0.67, so the plan's
-- sums drifted from what was said. The column drops its scale; the range
-- check (¼ to 3) stays. Widening only: every stored value reads the same.

alter table household_member
  alter column portion_factor type numeric;

comment on column household_member.portion_factor is
  'The person''s usual portion as a multiple of one recipe serving (plan 0027 '
  'P-D1). Demand for a planned meal = Σ of its eaters'' factors unless the '
  'entry''s whole-number portions override is set. Kept as typed, 0.25–3.';
