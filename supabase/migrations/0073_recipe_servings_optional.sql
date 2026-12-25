-- 0073_recipe_servings_optional.sql — a recipe may say no servings (exec plan
-- 0075): a spice mix or a mincemeat is an ingredient, not a meal.
--
-- Null means the recipe does not say. The default goes with the `not null`:
-- a row that states nothing must read as unstated, not as one serving. The
-- `> 0` check stays, and a null passes it.
--
-- No row is rewritten. A stored 1 may be a true 1, and nothing here can tell.
--
-- Rollout: an app from before this plan throws on a null, so nothing writes
-- one until both phones run a build that reads it (0075, phase 2).
alter table recipe
  alter column servings_base drop not null,
  alter column servings_base drop default;

comment on column recipe.servings_base is
  'How many the written quantities serve. Null: the recipe does not say, and '
  'is counted in batches. Never read as 1.';
