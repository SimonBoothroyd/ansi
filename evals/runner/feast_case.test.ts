// The feast cases' contract (`datasets/feast/_SCHEMA.md`): the work-note
// rule, the scaling, and every local case's validity. The cases are local
// only (they copy the owner's recipes), so on a fresh clone or CI the case
// checks skip and say so; the rule's own tests always run.

import { assert, assertEquals } from "@std/assert";
import {
  caseProblems,
  type FeastCase,
  noteWork,
  type RecipeRows,
  recipesFromRows,
  scaledQuantity,
  scriptAnswer,
  slug,
} from "./feast_case.ts";

Deno.test("a note is work when it names something done to the food", () => {
  for (
    const note of [
      "finely chopped",
      "crushed",
      "ground",
      "beaten",
      "lightly beaten",
      "peeled",
      "cooked and mashed with a little butter",
      "boiled and mashed",
    ]
  ) {
    assert(noteWork(note, "piece")?.work, note);
  }
});

Deno.test("a descriptor, an amount, a purpose or a swap is not work", () => {
  for (
    const note of [
      "fresh",
      "large",
      "with 150 ml of water",
      "3 ml per muffin tin",
      "for greasing tin",
      "or ½ teaspoon dried thyme",
      "or use tamari for gluten free",
      "groundnut", // a word that only starts like one
    ]
  ) {
    assertEquals(noteWork(note, "g")?.work, false, note);
  }
  // Seasoning to taste is done in the step that seasons.
  assertEquals(noteWork("freshly ground", "to_taste")?.work, false);
  assertEquals(noteWork(null, "g"), null);
  assertEquals(noteWork("  ", "g"), null);
});

Deno.test("scaling leaves an imprecise unit and a bare line alone", () => {
  assertEquals(scaledQuantity(4, "oz", 1.5), 6);
  assertEquals(scaledQuantity(0.75, "tsp", 0.75), 0.5625);
  assertEquals(scaledQuantity(1, "dash", 1.5), 1);
  assertEquals(scaledQuantity(null, "to_taste", 1.5), null);
});

Deno.test("a dish's id is its title, slugged", () => {
  assertEquals(slug("Sage & Onion Stuffing"), "sage-onion-stuffing");
  assertEquals(slug("Crème Brûlée"), "creme-brulee");
});

/** A two-dish meal, built the way the exporter builds one. */
function tiny(): FeastCase {
  const rows: RecipeRows = {
    recipes: [
      {
        id: "r1",
        title: "Roast",
        servings_base: 6,
        steps: [
          { tokens: [{ t: "text", s: "Heat the oven." }] },
          {
            tokens: [
              { t: "text", s: "Roast the " },
              { t: "ref", refs: ["l1"], label: "onion" },
              { t: "text", s: " for " },
              { t: "timer", low_seconds: 3600, high_seconds: 3600 },
            ],
          },
        ],
      },
      {
        id: "r2",
        title: "Gravy",
        servings_base: 4,
        steps: [{ tokens: [{ t: "text", s: "Whisk." }] }],
      },
    ],
    groups: [
      { id: "g1", recipe_id: "r1", name: null, sort_order: 0 },
      { id: "g2", recipe_id: "r2", name: null, sort_order: 0 },
    ],
    lines: [
      {
        id: "l1",
        group_id: "g1",
        ingredient: "Onion",
        quantity: 2,
        unit: "piece",
        note: "chopped",
        optional: false,
        measure_label: null,
        sub_recipe_id: null,
        sub_title: null,
        recipe_measure_id: null,
      },
      {
        id: "l2",
        group_id: "g2",
        ingredient: "Flour",
        quantity: 20,
        unit: "g",
        note: "plain",
        optional: false,
        measure_label: null,
        sub_recipe_id: null,
        sub_title: null,
        recipe_measure_id: null,
      },
    ],
    recipe_measures: [],
  };
  const { recipes, required, timers } = recipesFromRows(
    rows,
    ["r1", "r2"],
    6,
  );
  return {
    id: "tiny",
    title: "Tiny",
    day: "2026-12-25",
    rulings: [],
    servings: { set_by: "roast", target: 6 },
    recipes,
    setup: {
      serve_at: "14:00",
      kitchen: {
        ovens: [{ id: "oven", name: "the oven", shelves: 2 }],
        hob_rings: 4,
      },
      cooks: 2,
      dishes: recipes.map((r) => ({ id: r.dish, title: r.title })),
      required_sources: required,
      timers,
    },
    facts: [{
      id: "rests",
      dish: "roast",
      sources: ["timer:roast.2.1"],
      says: "It roasts an hour.",
    }],
    cook_script: [],
  };
}

Deno.test("a case built from rows is valid, and scaled", () => {
  const c = tiny();
  assertEquals(caseProblems(c), []);
  assertEquals(c.setup.required_sources, [
    "line:l1",
    "step:roast.1",
    "step:roast.2",
    "timer:roast.2.1",
    "step:gravy.1",
  ]);
  assertEquals(c.setup.timers, {
    "roast.2.1": { low_seconds: 3600, high_seconds: 3600 },
  });
  const gravy = c.recipes[1];
  assertEquals(gravy.scale, 1.5);
  assertEquals(gravy.groups[0].lines[0].quantity, 30);
  assertEquals(c.recipes[0].steps[1].text, "Roast the onion for 1 h");
});

Deno.test("each way a case can be wrong is caught", () => {
  const broken = (edit: (c: FeastCase) => void) => {
    const c = tiny();
    edit(c);
    return caseProblems(c);
  };
  assert(broken((c) => c.setup.required_sources.push("step:roast.9")).length);
  assert(broken((c) => c.setup.required_sources.pop()).length);
  assert(broken((c) => c.setup.dishes.pop()).length);
  assert(broken((c) => (c.recipes[1].scale = 1)).length);
  assert(broken((c) => (c.recipes[1].groups[0].lines[0].quantity = 20)).length);
  assert(broken((c) => (c.facts[0].sources = ["step:gravy.7"])).length);
  assert(broken((c) => (c.servings.set_by = "gravy")).length);
  assert(broken((c) => delete c.setup.timers).length);
  assert(
    broken((c) => (c.setup.timers!["roast.2.1"].low_seconds = 60)).length,
  );
  assert(
    broken((c) =>
      c.setup.timers!["gravy.1.1"] = { low_seconds: 60, high_seconds: 60 }
    ).length,
  );
});

Deno.test("a fact's check and the cook script are held to the case", () => {
  const broken = (edit: (c: FeastCase) => void) => {
    const c = tiny();
    edit(c);
    return caseProblems(c);
  };
  assertEquals(
    broken((c) => (c.facts[0].check = { kind: "timer" })),
    [],
  );
  assert(
    broken((c) =>
      c.facts[0].check = {
        kind: "order",
        first: ["step:roast.1"],
        then: ["step:roast.7"],
      }
    ).length,
  );
  assert(
    broken((c) => {
      c.facts[0].sources = ["step:roast.1"];
      c.facts[0].check = { kind: "timer" };
    }).length,
  );
  // A script answers clashes, on a topic the tool knows.
  const scripted = (c: FeastCase) => {
    c.cook_script = [
      { topic: "oven", answer: "All at 200°C." },
      { topic: "timing", answer: "Keep the roast warm under foil." },
      { topic: "hands", answer: "Mum does the gravy." },
      { topic: "any", answer: "The first option." },
    ];
  };
  assertEquals(broken(scripted), []);
  // The cook decides: an answer never hands the choice back.
  for (
    const words of [
      "Go with the option you would recommend.",
      "Your call.",
      "Whatever you think best.",
      "Up to you.",
    ]
  ) {
    assert(
      broken((c) => {
        scripted(c);
        c.cook_script[3].answer = words;
      }).some((p) => p.includes("hands the choice back")),
      words,
    );
  }
  assert(
    broken((c) => {
      scripted(c);
      c.cook_script[3].topic = "weather";
    }).length,
  );
  // The setup arrives whole: the script asks none of it.
  for (const topic of ["kitchen", "cooks", "serve_at"]) {
    assert(
      broken((c) => {
        scripted(c);
        c.cook_script[0].topic = topic;
      }).some((p) => p.includes("no clash topic")),
      topic,
    );
  }
  assert(
    broken((c) => {
      scripted(c);
      (c.cook_script[0] as Record<string, unknown>).setup = {
        serve_at: "13:00",
      };
    }).some((p) => p.includes("carries setup")),
  );
});

Deno.test("the setup is whole: a clock time, a kitchen, a count of cooks", () => {
  const broken = (edit: (c: FeastCase) => void) => {
    const c = tiny();
    edit(c);
    return caseProblems(c);
  };
  for (const serve of ["00:60", "1pm", ""]) {
    assert(broken((c) => (c.setup.serve_at = serve)).length, serve);
  }
  assert(broken((c) => (c.setup.kitchen.ovens = [])).length);
  assert(broken((c) => (c.setup.kitchen.ovens[0].shelves = 0)).length);
  assert(broken((c) => (c.setup.kitchen.hob_rings = -1)).length);
  assert(
    broken((c) => c.setup.kitchen.ovens.push({ ...c.setup.kitchen.ovens[0] }))
      .length,
  );
  // Cooks are a count from 1 to 4, never names.
  for (const cooks of [0, 5, 1.5, -1]) {
    assert(broken((c) => (c.setup.cooks = cooks)).length, `${cooks}`);
  }
  assert(
    broken((c) =>
      (c.setup as Record<string, unknown>).cooks = [{ id: "simon", name: "S" }]
    ).some((p) => p.includes("a count from 1 to 4")),
  );
  for (const cooks of [1, 4]) {
    assertEquals(broken((c) => (c.setup.cooks = cooks)), []);
  }
  // A case written before the setup came whole is named for what it lacks.
  assert(
    broken((c) => (c as Record<string, unknown>).setup_unknowns = ["kitchen"])
      .some((p) => p.includes("setup_unknowns is gone")),
  );
});

Deno.test("a scripted answer is found by topic, then by any, in order", () => {
  const c = tiny();
  c.cook_script = [
    { topic: "oven", answer: "first" },
    { topic: "oven", answer: "second" },
    { topic: "any", answer: "fallback" },
  ];
  assertEquals(scriptAnswer(c, "oven", 0)?.answer, "first");
  assertEquals(scriptAnswer(c, "oven", 1)?.answer, "second");
  assertEquals(scriptAnswer(c, "oven", 5)?.answer, "second");
  assertEquals(scriptAnswer(c, "hands", 0)?.answer, "fallback");
  c.cook_script = [];
  assertEquals(scriptAnswer(c, "oven", 0), null);
});

// --- The local cases --------------------------------------------------------

const dir = new URL("../datasets/feast/", import.meta.url);
const local: string[] = [];
try {
  for (const e of Deno.readDirSync(dir)) {
    if (e.isFile && e.name.endsWith(".json")) local.push(e.name);
  }
} catch (e) {
  if (!(e instanceof Deno.errors.NotFound)) throw e;
}

if (local.length === 0) {
  Deno.test({
    name: "feast cases: none here (they are local only), skipped",
    ignore: true,
    fn: () => {},
  });
}

for (const name of local.sort()) {
  Deno.test(`feast case ${name} keeps the contract`, async () => {
    const c = JSON.parse(
      await Deno.readTextFile(new URL(name, dir)),
    ) as FeastCase;
    assertEquals(`${c.id}.json`, name, "the file is named for its id");
    assertEquals(caseProblems(c), []);
  });
}
