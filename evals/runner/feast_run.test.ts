// The feast run helper's pure parts: what the agent is shown, and how a
// reported token count is priced. Its commands shell out to `dart` and
// write run directories, so they are exercised by a run, not here.

import { assert, assertEquals } from "@std/assert";
import {
  breakdownUserTurn,
  collateUserTurn,
  FEAST_BREAKDOWN_PROMPT,
  FEAST_COLLATE_PROMPT,
} from "../../supabase/functions/_shared/prompts/feast.ts";
import type { BreakdownTask } from "../../supabase/functions/_shared/feast_types.ts";
import { type RecipeRows, recipesFromRows } from "./feast_case.ts";
import { syntheticMeal } from "./feast_fixture.ts";
import {
  brief,
  collateSetup,
  holdsFromBreakdowns,
  priceReported,
  promptText,
  recipeTurns,
} from "./feast_run.ts";

Deno.test("the agent sees the setup whole, in the app's first turn", async () => {
  const c = syntheticMeal();
  const s = collateSetup(c);
  assertEquals(s.serve_at, "13:00");
  assertEquals(s.kitchen, c.setup.kitchen);
  assertEquals(s.cooks, [{ id: "me", name: "Me" }]);
  assertEquals(s.dishes, c.setup.dishes);
  // The checker's own extras stay with the checker.
  assert(!("timers" in s) && !("holds" in s));
  // The first turn the eval sends has the app's shape, key for key: the
  // example the app's own builder is held to.
  const example = JSON.parse(
    await Deno.readTextFile(
      new URL(
        "../../supabase/functions/_shared/prompts/__fixtures__/feast_example.json",
        import.meta.url,
      ),
    ),
  );
  const turn = JSON.parse(collateUserTurn({
    title: c.title,
    day: c.day,
    servings: c.servings.target,
    setup: s,
    breakdowns: [],
  }));
  assertEquals(Object.keys(turn), Object.keys(example.collate_turn));
  assertEquals(
    Object.keys(turn.setup),
    Object.keys(example.collate_turn.setup),
  );
});

Deno.test("each recipe's turn carries its own work and no recipe id", () => {
  const turns = recipeTurns(syntheticMeal());
  assertEquals(turns.map((t) => t.dish), ["bake", "soup"]);
  const soup = JSON.parse(turns[1].turn);
  assertEquals(soup.required_sources, [
    "line:l2",
    "line:l3",
    "step:soup.1",
    "timer:soup.1.1",
  ]);
  assert(!("recipe_id" in soup));
});

Deno.test("the paid check hands the adapter what the subagents were shown", () => {
  // The adapter builds its user turn from `recipe` and `owed`; it must be the
  // very turn the subscription brief printed.
  for (const t of recipeTurns(syntheticMeal())) {
    assertEquals(breakdownUserTurn(t.recipe, t.owed), t.turn);
    assertEquals(t.recipe.dish, t.dish);
    assert(!("required_sources" in t.recipe));
  }
});

Deno.test("the app sends the turn the eval builds: the shared recipe fixture", async () => {
  // The app builds this payload in Dart from its own rows
  // (`features/feast/domain/feast_recipe_payload.dart`), and its test holds
  // that to `turn` byte for byte. This holds `turn` to the eval's builder, so
  // the two builders cannot drift apart.
  const f = JSON.parse(
    await Deno.readTextFile(
      new URL("./__fixtures__/feast_recipe_turn.json", import.meta.url),
    ),
  ) as { servings: number; rows: RecipeRows; turn: unknown };
  const id = f.rows.recipes[0].id;
  const { recipes, required } = recipesFromRows(f.rows, [id], f.servings);
  const { recipe_id: _, ...recipe } = recipes[0];
  assertEquals(breakdownUserTurn(recipe, required), JSON.stringify(f.turn));
});

Deno.test("the brief holds the real prompts, every tool and every recipe", () => {
  const b = brief(syntheticMeal(), "/runs/x/", "/evals/");
  assert(b.includes(FEAST_BREAKDOWN_PROMPT));
  assert(b.includes(FEAST_COLLATE_PROMPT));
  for (const name of ["ask_cook", "check_plan", "submit_plan"]) {
    assert(b.includes(`### ${name}`), name);
  }
  assert(b.includes("### bake") && b.includes("### soup"));
  assert(b.includes("ASK_COOK"));
  assertEquals(JSON.parse(promptText())[2], FEAST_COLLATE_PROMPT);
});

Deno.test("a reported total is priced as a range; a split exactly", () => {
  const range = priceReported("claude-opus-5-5", { total: 1_000_000 });
  assertEquals([range.usd_low, range.usd_high], [4, 20]);
  assert(String(range.caveat).includes("overstates input"));
  const split = priceReported("claude-sonnet-5-5", {
    input: 1_000_000,
    output: 100_000,
  });
  assertEquals(split.usd_total, 3);
  assertEquals(priceReported("no-such-model", { total: 1 }).usd, null);
});

Deno.test("each breakdown task's hold is kept by its id, with its refs", () => {
  const task = (
    id: string,
    holds: number | null,
    sources: string[],
    prep = false,
  ) => ({
    id,
    label: id,
    kind: "hands" as const,
    minutes_low: 5,
    minutes_high: 5,
    place: "none" as const,
    temp_c: null,
    after: [],
    sources,
    holds_minutes: holds,
    prep,
    timer: null,
  });
  // One step split into two jobs whose holds differ: each keeps its own.
  const holds = holdsFromBreakdowns([
    {
      dish: "soup",
      tasks: [
        task("soup-1", 10, ["step:soup.1"]),
        task("soup-2", 0, ["step:soup.1"]),
      ],
    },
    { dish: "bake", tasks: [task("bake-1", null, ["line:l1"], true)] },
  ]);
  assertEquals(holds, {
    "soup-1": { holds_minutes: 10, sources: ["step:soup.1"], prep: false },
    "soup-2": { holds_minutes: 0, sources: ["step:soup.1"], prep: false },
    "bake-1": { holds_minutes: null, sources: ["line:l1"], prep: true },
  });
  // A breakdown saved before the prep mark reads as not prep.
  const { prep: _, ...old } = task("old-1", 5, ["step:old.1"]);
  assertEquals(
    holdsFromBreakdowns([
      { dish: "old", tasks: [old as unknown as BreakdownTask] },
    ]),
    { "old-1": { holds_minutes: 5, sources: ["step:old.1"], prep: false } },
  );
});
