// A made-up two-dish feast case for the feast runner's self-tests: no
// recipe text from any real case.

import {
  type FeastCase,
  type RecipeRows,
  recipesFromRows,
} from "./feast_case.ts";

/** The synthetic meal's kitchen: one fan oven, two shelves, four rings. */
export const KITCHEN = {
  ovens: [{ id: "oven", name: "Fan oven", shelves: 2 }],
  hob_rings: 4,
};

const line = (id: string, group: string, ingredient: string, note: string) => ({
  id,
  group_id: group,
  ingredient,
  quantity: 1,
  unit: "piece",
  note,
  optional: false,
  measure_label: null,
  sub_recipe_id: null,
  sub_title: null,
  recipe_measure_id: null,
});

/** A bake and a soup, each with an onion to chop, and a fact of every kind. */
export function syntheticMeal(): FeastCase {
  const rows: RecipeRows = {
    recipes: [
      {
        id: "r1",
        title: "Bake",
        servings_base: 4,
        steps: [
          { tokens: [{ t: "text", s: "Heat the oven to 180°C." }] },
          {
            tokens: [
              { t: "text", s: "Bake for " },
              { t: "timer", low_seconds: 2400, high_seconds: 2400 },
              { t: "text", s: ", then divide into 8." },
            ],
          },
        ],
      },
      {
        id: "r2",
        title: "Soup",
        servings_base: 4,
        steps: [{
          tokens: [
            { t: "text", s: "Simmer " },
            { t: "timer", low_seconds: 900, high_seconds: 1200 },
          ],
        }],
      },
    ],
    groups: [
      { id: "g1", recipe_id: "r1", name: null, sort_order: 0 },
      { id: "g2", recipe_id: "r2", name: null, sort_order: 0 },
    ],
    lines: [
      line("l1", "g1", "Onion", "finely chopped"),
      line("l2", "g2", "Onion", "chopped"),
      line("l3", "g2", "Carrot", "peeled"),
    ],
    recipe_measures: [],
  };
  const { recipes, required, timers } = recipesFromRows(
    rows,
    ["r1", "r2"],
    4,
  );
  return {
    id: "meal",
    title: "Meal",
    day: "2026-12-20",
    rulings: [],
    servings: { set_by: null, target: 4 },
    recipes,
    setup: {
      serve_at: "13:00",
      kitchen: structuredClone(KITCHEN),
      cooks: [{ id: "me", name: "Me" }],
      dishes: recipes.map((r) => ({ id: r.dish, title: r.title })),
      required_sources: required,
      timers,
    },
    facts: [
      {
        id: "bake-oven",
        dish: "bake",
        sources: ["step:bake.1"],
        says: "180°C.",
        check: { kind: "oven_temp", temp_c: 180 },
      },
      {
        id: "bake-time",
        dish: "bake",
        sources: ["timer:bake.2.1"],
        says: "40 min.",
        check: { kind: "timer" },
      },
      {
        id: "onion-first",
        dish: "bake",
        sources: ["line:l1", "step:bake.2"],
        says: "The onion is chopped before it bakes.",
        check: { kind: "order", first: ["line:l1"], then: ["timer:bake.2.1"] },
      },
      {
        id: "soup-last",
        dish: "soup",
        sources: ["timer:soup.1.1"],
        says: "Soup is hot.",
        check: { kind: "ends_before_serving", within_minutes: 10 },
      },
      {
        id: "bake-early",
        dish: "bake",
        sources: ["step:bake.1"],
        says: "The oven goes on early.",
        check: { kind: "starts_before_serving", min_minutes: 60 },
      },
      {
        id: "bake-count",
        dish: "bake",
        sources: ["step:bake.2"],
        says: "Divide into 8.",
        check: { kind: "label", includes: "into 8" },
      },
      {
        id: "tasty",
        dish: "soup",
        sources: ["step:soup.1"],
        says: "It is tasty.",
      },
    ],
    cook_script: [],
  };
}
