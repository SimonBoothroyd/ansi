// The feast prompts and tools: the rules the prompts name, the tools the app
// executes, and the schemas held to the example the app's own Dart reads
// (`__fixtures__/feast_example.json`, parsed by
// `app/test/features/feast/feast_schema_example_test.dart`).

import { assert, assertEquals } from "@std/assert";
import { schemaProblems } from "../json_schema_lite.ts";
import {
  ASK_COOK_SCHEMA,
  breakdownUserTurn,
  collateUserTurn,
  FEAST_BREAKDOWN_PROMPT,
  FEAST_BREAKDOWN_SCHEMA,
  FEAST_BREAKDOWN_SCHEMA_VERSION,
  FEAST_COLLATE_PROMPT,
  FEAST_PLAN_SCHEMA,
  FEAST_TOOLS,
} from "./feast.ts";

const example = JSON.parse(
  await Deno.readTextFile(
    new URL("./__fixtures__/feast_example.json", import.meta.url),
  ),
);

Deno.test("the prompts name the rulings", () => {
  for (const prompt of [FEAST_BREAKDOWN_PROMPT, FEAST_COLLATE_PROMPT]) {
    assert(prompt.includes("Never suggest"), "nothing the night before");
    assert(prompt.includes("night before"));
  }
  // The breakdown splits steps, turns working notes into tasks, scales the
  // prose's own numbers and marks the dry prep.
  assert(FEAST_BREAKDOWN_PROMPT.includes("split them"));
  assert(FEAST_BREAKDOWN_PROMPT.includes("- prep: true"));
  assert(FEAST_BREAKDOWN_PROMPT.includes('into a batter" is not'));
  assert(FEAST_BREAKDOWN_PROMPT.includes("note names work"));
  assert(FEAST_BREAKDOWN_PROMPT.includes("scale them yourself"));
  assert(FEAST_BREAKDOWN_PROMPT.includes("required_sources"));
  assert(FEAST_BREAKDOWN_PROMPT.includes("Every task cites the step"));
  assert(FEAST_BREAKDOWN_PROMPT.includes("lining a sheet, cites that step"));
  // The collation does the dry prep first and groups it, makes components
  // when their dishes want them, takes the setup as settled, asks one
  // question a stretch with whole plans, and checks before it submits.
  assert(FEAST_COLLATE_PROMPT.includes("Group like prep across dishes"));
  assert(FEAST_COLLATE_PROMPT.includes("cut and peeled before any heat"));
  assert(FEAST_COLLATE_PROMPT.includes("is not dry prep"));
  assert(FEAST_COLLATE_PROMPT.includes("Ask one question per stretch"));
  assert(FEAST_COLLATE_PROMPT.includes("whole and settled"));
  assert(FEAST_COLLATE_PROMPT.includes("already fixed"));
  assert(FEAST_COLLATE_PROMPT.includes("check_plan"));
  assert(FEAST_COLLATE_PROMPT.includes("submit_plan only a plan that passes"));
  assert(FEAST_COLLATE_PROMPT.includes("fan"));
  assert(FEAST_COLLATE_PROMPT.includes("every task cites the recipe work"));
});

Deno.test("the collation asks only about clashes: the setup arrives whole", () => {
  const asking = FEAST_COLLATE_PROMPT.slice(
    FEAST_COLLATE_PROMPT.indexOf("<asking>"),
    FEAST_COLLATE_PROMPT.indexOf("</asking>"),
  );
  assert(asking.includes("only about a real clash"));
  for (
    const clash of ["two temperatures", "longer than it holds", "hands-on"]
  ) {
    assert(asking.includes(clash), clash);
  }
  assert(FEAST_COLLATE_PROMPT.includes("Never ask about it."));
  // Nothing invites a question about the kitchen, the cooks or the time.
  assert(!/null means|not known yet|ask once/i.test(FEAST_COLLATE_PROMPT));
  assertEquals(
    (ASK_COOK_SCHEMA.properties.topic as { enum: string[] }).enum,
    ["oven", "timing", "hands", "other"],
  );
  const ask = FEAST_TOOLS.find((t) => t.name === "ask_cook")!;
  assert(!/setup|kitchen|serve_at/.test(ask.description), ask.description);
  const check = FEAST_TOOLS.find((t) => t.name === "check_plan")!;
  assert(!/unknown/.test(check.description), check.description);
});

Deno.test("cooks are a number, never names: the plan keeps to the count", () => {
  const planning = FEAST_COLLATE_PROMPT.slice(
    FEAST_COLLATE_PROMPT.indexOf("<planning>"),
    FEAST_COLLATE_PROMPT.indexOf("</planning>"),
  );
  assert(planning.includes("Nobody is named"));
  assert(planning.includes("no task is given to a cook"));
  assert(
    planning.includes(
      "At no minute do more hands-on tasks run at once than there are cooks",
    ),
  );
  assert(FEAST_COLLATE_PROMPT.includes("a number from 1 to 4"));
  assert(!/by name|names its cook|lane/i.test(FEAST_COLLATE_PROMPT));
  // The model is never asked for a cook on a task.
  const task = (FEAST_PLAN_SCHEMA.properties.tasks as {
    items: { properties: Record<string, unknown> };
  }).items;
  assert(!("cook" in task.properties));
  assert(
    !example.plan.tasks.some((t: Record<string, unknown>) => "cook" in t),
  );
});

Deno.test("the wording rule: a friend's plain kitchen words, short options", () => {
  const asking = FEAST_COLLATE_PROMPT.slice(
    FEAST_COLLATE_PROMPT.indexOf("<asking>"),
    FEAST_COLLATE_PROMPT.indexOf("</asking>"),
  );
  assert(asking.includes("the way a friend helping in the kitchen"));
  assert(asking.includes("plain, everyday kitchen words"));
  assert(asking.includes("never about your model of it"));
  for (const word of ["capacity", "slot", "station", "constraint", "turn"]) {
    assert(asking.includes(`"${word}"`), word);
  }
  assert(asking.includes("An option's label is a few words"));
  assert(asking.includes("one short sentence"));
  assert(asking.includes("Its lines are one for each dish"));
  assert(asking.includes("times like 13:25"));
});

Deno.test("clashes are asked whole: a question a stretch, earliest first, earlier answers kept", () => {
  const asking = FEAST_COLLATE_PROMPT.slice(
    FEAST_COLLATE_PROMPT.indexOf("<asking>"),
    FEAST_COLLATE_PROMPT.indexOf("</asking>"),
  );
  assert(asking.includes("Ask one question per stretch, never one per pair"));
  assert(asking.includes("offer whole plans for it"));
  assert(asking.includes("one answer settles them all"));
  assert(asking.includes("in the order check_plan lists them, earliest first"));
  assert(asking.includes("begin with the first stretch the draft's check"));
  assert(asking.includes("An answer holds for the rest of the planning"));
  assert(asking.includes("keep every earlier answer as the cook gave it"));
  assert(asking.includes("never offer an option that would undo one"));
  assert(asking.includes("Give 2 or 3 options"));
  // Time and temperature are the cook's call: Claude says what it would
  // give a moved dish, and no rule of thumb is written in.
  assert(asking.includes("say in its line how long you would give it"));
  assert(asking.includes("shorter or longer"));
  // A moved dish's time is the cook's; at the recipe's figure its timers hold.
  assert(
    FEAST_COLLATE_PROMPT.includes(
      "its timers' lengths at the recipe's own oven figure",
    ),
  );
  assert(asking.includes("the cook decides"));
  assert(!/per degree|rule of thumb|%/.test(FEAST_COLLATE_PROMPT));
  // Same time, always: nothing cooked early to wait.
  assert(asking.includes("comes off the heat at the serving time"));
  assert(asking.includes("Never offer to cook a dish early"));
  // ask_cook carries the stretch and a line per dish.
  assertEquals(ASK_COOK_SCHEMA.required, [
    "topic",
    "when",
    "question",
    "options",
  ]);
  const option = (ASK_COOK_SCHEMA.properties.options as {
    items: { required: string[] };
  }).items;
  assertEquals(option.required, ["label", "description", "lines", "check"]);
  assertEquals(typeof example.ask_cook.when, "string");
  assert(
    example.ask_cook.options.every((o: { lines: unknown }) =>
      Array.isArray(o.lines)
    ),
  );
  const check = FEAST_TOOLS.find((t) => t.name === "check_plan")!;
  assert(check.description.includes("clashes"), check.description);
});

Deno.test("check by patch: code's draft is c1, then patches, options and the submit by check id", () => {
  const meal = FEAST_COLLATE_PROMPT.slice(
    FEAST_COLLATE_PROMPT.indexOf("<meal>"),
    FEAST_COLLATE_PROMPT.indexOf("</meal>"),
  );
  assert(meal.includes("the plan already written for you and checked, as c1"));
  assert(meal.includes("settles none of the cook's clashes"));
  const checking = FEAST_COLLATE_PROMPT.slice(
    FEAST_COLLATE_PROMPT.indexOf("<checking>"),
    FEAST_COLLATE_PROMPT.indexOf("</checking>"),
  );
  assert(checking.includes("Never write a whole plan: the draft is c1"));
  assert(checking.includes("as a patch against the check it changes"));
  assert(checking.includes("by its check's id"));
  const asking = FEAST_COLLATE_PROMPT.slice(
    FEAST_COLLATE_PROMPT.indexOf("<asking>"),
    FEAST_COLLATE_PROMPT.indexOf("</asking>"),
  );
  assert(asking.includes("give each option the id of its check"));
  assert(asking.includes("patch from it or submit it"));

  const tool = (name: string) => FEAST_TOOLS.find((t) => t.name === name)!;
  const check = tool("check_plan");
  assertEquals(
    Object.keys(check.input_schema.properties as object),
    ["plan", "base", "upsert", "remove"],
  );
  assertEquals(check.input_schema.required, undefined);
  assert(check.description.includes("{check, ok, violations, clashes}"));
  assertEquals(
    schemaProblems(check.input_schema, {
      base: "c1",
      upsert: [example.plan.tasks[0]],
      remove: ["g-1"],
    }),
    [],
  );
  const submit = tool("submit_plan");
  assertEquals(schemaProblems(submit.input_schema, { check: "c4" }), []);
  assertEquals(
    schemaProblems(submit.input_schema, { plan: example.plan }),
    [],
  );
  assert(tool("ask_cook").description.includes("the id of the check"));
  assert(
    tool("ask_cook").description.includes(
      "refused while an option's check has not passed",
    ),
  );
});

Deno.test("the prompts are plain text: no line-continuation slash left in", () => {
  for (const prompt of [FEAST_BREAKDOWN_PROMPT, FEAST_COLLATE_PROMPT]) {
    assert(!prompt.includes("\\"), "a stray backslash");
    assert(!/ {2}/.test(prompt), "a double space from a broken continuation");
  }
});

Deno.test("the tools — the names the app executes; ask_cook strict, the plan tools not", () => {
  assertEquals(FEAST_TOOLS.map((t) => t.name), [
    "ask_cook",
    "check_plan",
    "submit_plan",
  ]);
  assertEquals(
    FEAST_TOOLS.filter((t) => t.strict).map((t) => t.name),
    ["ask_cook"],
  );
  for (const tool of FEAST_TOOLS) {
    assertEquals(tool.input_schema.additionalProperties, false, tool.name);
  }
});

Deno.test("the strict tool sends every field: no optional ones", () => {
  const walk = (s: Record<string, unknown>) => {
    if (s.type === "object") {
      const props = Object.keys(s.properties as object);
      assertEquals([...(s.required as string[])].sort(), props.sort());
      assertEquals(s.additionalProperties, false);
      for (const p of Object.values(s.properties as object)) walk(p);
    }
    if (s.items) walk(s.items as Record<string, unknown>);
  };
  walk(ASK_COOK_SCHEMA);
  walk(FEAST_BREAKDOWN_SCHEMA);
});

Deno.test("the example keeps every schema", () => {
  assertEquals(schemaProblems(FEAST_PLAN_SCHEMA, example.plan), []);
  assertEquals(schemaProblems(FEAST_BREAKDOWN_SCHEMA, example.breakdown), []);
  assertEquals(schemaProblems(ASK_COOK_SCHEMA, example.ask_cook), []);
  const check = FEAST_TOOLS.find((t) => t.name === "check_plan")!;
  assertEquals(schemaProblems(check.input_schema, { plan: example.plan }), []);
});

Deno.test("a breakdown task cites at least one source", () => {
  const task = example.breakdown.tasks[0];
  assertEquals(
    schemaProblems(FEAST_BREAKDOWN_SCHEMA, {
      ...example.breakdown,
      tasks: [{ ...task, sources: [] }],
    }),
    ["$.tasks[0].sources: expected 1 or more items"],
  );
});

Deno.test("the plan schema refuses what the app's reader refuses", () => {
  const task = example.plan.tasks[0];
  const broken = (edit: Record<string, unknown>) =>
    schemaProblems(FEAST_PLAN_SCHEMA, { tasks: [{ ...task, ...edit }] });
  assert(broken({ kind: "busy" }).length > 0);
  assert(broken({ minutes: 1.5 }).length > 0);
  assert(broken({ station: { oven: "oven", shelf: 1 } }).length > 0);
  assert(broken({ station: { hob: "1" } }).length > 0);
  assert(broken({ colour: "red" }).length > 0);
  const { start: _, ...noStart } = task;
  assert(schemaProblems(FEAST_PLAN_SCHEMA, { tasks: [noStart] }).length > 0);
});

Deno.test("the user turns carry the meal as JSON", () => {
  const recipe = { dish: "gravy", title: "Gravy", steps: [] };
  assertEquals(JSON.parse(breakdownUserTurn(recipe, ["step:gravy.1"])), {
    ...recipe,
    required_sources: ["step:gravy.1"],
  });
});

Deno.test("the collation's first turn carries the setup whole: the example's", () => {
  const turn = example.collate_turn;
  assertEquals(Object.keys(turn), [
    "title",
    "day",
    "servings",
    "setup",
    "breakdowns",
    "draft",
  ]);
  // Code's draft, check c1, with what the checker says of it.
  assertEquals(Object.keys(turn.draft), [
    "check",
    "plan",
    "ok",
    "violations",
    "clashes",
  ]);
  assertEquals(turn.draft.check, "c1");
  assertEquals(schemaProblems(FEAST_PLAN_SCHEMA, turn.draft.plan), []);
  // The setup the app checks with, less the checker's own extras: every
  // field known, the cooks a count, the kitchen given.
  const { timers: _, ...setup } = example.setup;
  assertEquals(turn.setup, setup);
  assertEquals(Object.keys(turn.setup), [
    "serve_at",
    "kitchen",
    "cooks",
    "dishes",
    "required_sources",
  ]);
  assert(Number.isInteger(turn.setup.cooks));
  assert(turn.setup.cooks >= 1 && turn.setup.cooks <= 4);
  assertEquals(turn.breakdowns, [example.breakdown]);
  for (const b of turn.breakdowns) {
    assertEquals(schemaProblems(FEAST_BREAKDOWN_SCHEMA, b), []);
  }
  // `collateUserTurn` sends exactly this, key for key and in order.
  assertEquals(collateUserTurn(turn), JSON.stringify(turn));
});

/**
 * The breakdown prompt and schema each version was written under, as the
 * sha-256 of the prompt, a newline and the schema's JSON. A change to either
 * changes what a breakdown says, and the app would read a cached one written
 * under the old words: so the version moves with them.
 */
const BREAKDOWN_FINGERPRINTS: Record<number, string> = {
  1: "6dac0047c5d3f127bdfe131ce384175399dab724e961ebef54217db0555200ee",
};

Deno.test("the breakdown's version moves with its prompt and schema", async () => {
  const bytes = new TextEncoder().encode(
    `${FEAST_BREAKDOWN_PROMPT}\n${JSON.stringify(FEAST_BREAKDOWN_SCHEMA)}`,
  );
  const hex = [
    ...new Uint8Array(await crypto.subtle.digest("SHA-256", bytes)),
  ].map((b) => b.toString(16).padStart(2, "0")).join("");
  assertEquals(
    hex,
    BREAKDOWN_FINGERPRINTS[FEAST_BREAKDOWN_SCHEMA_VERSION],
    "the breakdown prompt or schema changed: bump " +
      "FEAST_BREAKDOWN_SCHEMA_VERSION and the app's feastBreakdownSchemaVersion, " +
      `and record ${hex} under the new version`,
  );
});
