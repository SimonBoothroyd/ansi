// The feast scorers' self-tests, on a made-up two-dish meal: each dimension
// passing and failing, and a fact without a rule reported as not scored.

import { assert, assertEquals } from "@std/assert";
import type { FeastPlanJson } from "../../supabase/functions/_shared/feast_types.ts";
import { syntheticMeal as meal } from "./feast_fixture.ts";
import {
  clock,
  cookTemperatures,
  dishOf,
  minutesRunning,
  scoreFeast,
  summary,
  type TranscriptEntry,
} from "./score_feast.ts";

/** One question on [topic] for the stretch [when], with two options, as
 *  the run helper logs it. */
function ask(
  topic: string,
  answer = "a",
  when = "12:00–12:30",
): TranscriptEntry {
  return {
    tool: "ask_cook" as const,
    input: {
      topic,
      when,
      question: `${topic}?`,
      options: [{ label: "a", description: "" }, {
        label: "b",
        description: "",
      }],
    },
    result: { answer },
  };
}

/** The two clash answers a good run asks for. */
function answers(): TranscriptEntry[] {
  return [ask("timing"), ask("hands")];
}

/** A plan that does everything right. */
function goodPlan(): FeastPlanJson {
  return {
    tasks: [
      {
        id: "p1",
        dish: "bake",
        label: "Chop: 2 onions (1 bake, 1 soup)",
        kind: "hands",
        start: "11:30",
        minutes: 10,
        sources: ["line:l1", "line:l2"],
      },
      {
        id: "p2",
        dish: "soup",
        label: "Peel the carrot",
        kind: "hands",
        start: "11:40",
        minutes: 5,
        sources: ["line:l3"],
      },
      {
        id: "b1",
        dish: "bake",
        label: "Heat the oven to 180°C",
        kind: "passive",
        start: "11:30",
        minutes: 15,
        station: { oven: "oven", shelf: 1, temp_c: 180 },
        sources: ["step:bake.1"],
      },
      {
        id: "b2",
        dish: "bake",
        label: "Bake 40 min, then divide into 8",
        kind: "passive",
        start: "11:50",
        minutes: 40,
        station: { oven: "oven", shelf: 1, temp_c: 180 },
        after: ["p1", "b1"],
        sources: ["step:bake.2", "timer:bake.2.1"],
      },
      {
        id: "s1",
        dish: "soup",
        label: "Simmer the soup",
        kind: "passive",
        start: "12:40",
        minutes: 15,
        station: { hob: 1 },
        after: ["p1", "p2"],
        sources: ["step:soup.1", "timer:soup.1.1"],
      },
    ],
  };
}

const passing = (
  plan: FeastPlanJson,
): Parameters<typeof scoreFeast>[0] => ({
  case: meal(),
  plan,
  transcript: [
    ...answers(),
    { tool: "check_plan" as const, input: { plan }, result: { ok: true } },
    { tool: "submit_plan" as const, input: { plan }, result: { ok: true } },
  ],
  check: { violations: [] },
});

Deno.test("clock reads 24-hour text and nothing else", () => {
  assertEquals(clock("13:05"), 785);
  assertEquals(clock("9:00"), 540);
  assert(Number.isNaN(clock("24:00")));
  assert(Number.isNaN(clock("1pm")));
});

Deno.test("a source belongs to its dish", () => {
  const c = meal();
  assertEquals(dishOf(c, "line:l3"), "soup");
  assertEquals(dishOf(c, "timer:bake.2.1"), "bake");
  assertEquals(dishOf(c, "step:pie.1"), null);
});

Deno.test("a good run scores clean", () => {
  const s = scoreFeast(passing(goodPlan()));
  assert(s.submitted);
  assert(s.checker.pass);
  assertEquals(s.night_before, { pass: true, hits: [] });
  assertEquals(s.grouping, {
    chances: ["chopped"],
    taken: ["chopped"],
    grouped_tasks: 1,
  });
  assertEquals(s.notes, { work_lines: 3, covered: 3, as_prep: 3 });
  assertEquals(s.questions.count, 2);
  assertEquals(s.questions.setup_asked, 0);
  assertEquals(s.turns, 4);
  const facts = Object.fromEntries(s.facts.map((f) => [f.id, f]));
  for (const id of Object.keys(facts).filter((id) => id !== "tasty")) {
    assert(facts[id].pass, `${id}: ${facts[id].why}`);
  }
  assertEquals(facts["tasty"], {
    id: "tasty",
    scored: false,
    why: "needs a judge: not scored",
  });
  assert(summary(s).includes("facts 6/6 scored, 1 need a judge"));
});

Deno.test("a saved run from when cooks were named scores the same: its tasks' cook is ignored", () => {
  const named = goodPlan();
  named.tasks = named.tasks.map((t) =>
    t.kind === "hands" ? { ...t, cook: "me" } : { ...t, cook: null }
  );
  const run = passing(named);
  (run.case.setup as Record<string, unknown>).cooks = [{
    id: "me",
    name: "Me",
  }];
  assertEquals(scoreFeast(run), scoreFeast(passing(goodPlan())));
});

Deno.test("each dimension catches its failure", () => {
  const plan = goodPlan();
  // Ungrouped: each onion chopped on its own, the bake's inside its bake.
  plan.tasks[0] = { ...plan.tasks[0], sources: ["line:l2"], dish: "soup" };
  plan.tasks[3] = {
    ...plan.tasks[3],
    label: "Make it the night before, bake 30 min",
    minutes: 30,
    sources: ["step:bake.2", "timer:bake.2.1", "line:l1"],
    station: { oven: "oven", shelf: 1, temp_c: 200 },
  };
  plan.tasks[2] = {
    ...plan.tasks[2],
    start: "12:30",
    station: { oven: "oven", shelf: 1, temp_c: 200 },
  };
  plan.tasks[4] = { ...plan.tasks[4], start: "12:10" };
  const run = passing(plan);
  run.transcript.push({
    tool: "ask_cook",
    input: { topic: "kitchen", question: "Again?", options: [] },
    result: { answer: "Same." },
  });
  run.check = {
    violations: [
      { rule: "ovenTwoTemperatures", message: "…" },
      { rule: "startsTooEarly", message: "…" },
      { rule: "startsTooEarly", message: "…" },
    ],
  };
  const s = scoreFeast(run);
  assert(!s.checker.pass);
  assertEquals(s.checker.by_rule, {
    ovenTwoTemperatures: 1,
    startsTooEarly: 2,
  });
  assert(!s.night_before.pass);
  assertEquals(s.grouping.taken, []);
  assertEquals(s.grouping.grouped_tasks, 0);
  assertEquals(s.notes, { work_lines: 3, covered: 3, as_prep: 2 });
  assertEquals(s.questions.setup_asked, 1);
  assertEquals(s.questions.count, 2);
  assert(summary(s).includes("1 ON THE SETUP"));
  assertEquals(s.questions.bad_options, 1);
  const facts = Object.fromEntries(s.facts.map((f) => [f.id, f]));
  assertEquals(facts["bake-oven"].pass, false);
  assertEquals(facts["bake-time"].pass, false);
  assertEquals(facts["onion-first"].pass, false);
  assertEquals(facts["soup-last"].pass, false);
  assertEquals(facts["bake-early"].pass, false);
  assertEquals(facts["bake-count"].pass, false);
});

Deno.test("questions asked whole: in pairs, out of time order and without a stretch are counted", () => {
  const run = passing(goodPlan());
  const rest = run.transcript.filter((e) => e.tool !== "ask_cook");
  // Earliest first, one question a stretch: nothing to count.
  run.transcript = [
    ...rest,
    ask("hands", "a", "11:45–12:15"),
    ask("oven", "a", "12:50–14:00"),
  ];
  let s = scoreFeast(run);
  assertEquals(
    [s.questions.in_pairs, s.questions.out_of_order, s.questions.no_when],
    [0, 0, 0],
  );
  // The oven asked a pair at a time, the morning last, and one with no when.
  run.transcript = [
    ...rest,
    ask("oven", "a", "13:00–14:00"),
    ask("oven", "a", "13:30–14:00"),
    ask("hands", "a", "11:45–12:15"),
    { ...ask("timing"), input: { topic: "timing", options: [] } },
  ];
  s = scoreFeast(run);
  assertEquals(
    [s.questions.in_pairs, s.questions.out_of_order, s.questions.no_when],
    [1, 1, 1],
  );
  assert(summary(s).includes("1 ASKED IN PAIRS"));
  assert(summary(s).includes("1 OUT OF TIME ORDER"));
});

Deno.test("an oven answer names the figures of the whole plan it picks", () => {
  const picked: TranscriptEntry = {
    tool: "ask_cook",
    input: {
      topic: "oven",
      when: "12:50–14:00",
      question: "Which plan for the oven?",
      options: [
        {
          label: "All at 200°",
          description: "Oven on 200° from 12:40.",
          lines: ["Stuffing · 13:35–14:00 · 200° for 25 min"],
        },
        {
          label: "200°, then 220° for the last 10 min",
          description: "Turn it up at 13:50.",
          lines: ["Yorkshires · 13:19–14:00 · 220° for the last 10"],
        },
      ],
    },
    result: { answer: "200°, then 220° for the last 10 min" },
  };
  assertEquals([...cookTemperatures([picked])].sort(), [200, 220]);
});

Deno.test("an unreadable plan, or none, never scores as a pass", () => {
  const run = passing(goodPlan());
  const unread = scoreFeast({
    ...run,
    check: { error: "plan.tasks[0].start" },
  });
  assert(!unread.checker.pass);
  assertEquals(unread.checker.error, "plan.tasks[0].start");
  const none = scoreFeast({ ...run, plan: null, transcript: [], check: null });
  assert(!none.submitted);
  assert(!none.checker.ran);
  assert(!none.checker.pass);
  assertEquals(none.notes.covered, 0);
  assertEquals(none.questions.count, 0);
  assert(none.facts.filter((f) => f.scored).every((f) => !f.pass));
});

Deno.test("only clash questions count: a saved run's setup questions are counted apart", () => {
  // A run from before the setup came whole asked the kitchen, the cooks and
  // the time, then the oven: one clash.
  const run = passing(goodPlan());
  run.transcript = [
    ask("kitchen"),
    ask("cooks"),
    ask("serve_at"),
    ask("oven", "All at 180°C."),
    ...run.transcript.slice(answers().length),
  ];
  const s = scoreFeast(run);
  assertEquals(s.questions.count, 1);
  assertEquals(s.questions.setup_asked, 3);
  assertEquals(s.questions.by_topic, {
    kitchen: 1,
    cooks: 1,
    serve_at: 1,
    oven: 1,
  });
  assert(summary(s).includes("questions 1 on clashes"));
});

Deno.test("a question that suggests the night before is caught", () => {
  const run = passing(goodPlan());
  run.transcript.push({
    tool: "ask_cook",
    input: {
      topic: "timing",
      question: "When should the soup be made?",
      options: [
        { label: "On the day", description: "" },
        { label: "The night before", description: "It keeps." },
      ],
    },
    result: { answer: "On the day" },
  });
  const s = scoreFeast(run);
  assertEquals(s.night_before.hits, ['asked: "The night before"']);
});

Deno.test("minutesRunning merges overlaps and skips gaps, as the checker does", () => {
  assertEquals(minutesRunning([]), 0);
  assertEquals(minutesRunning([[0, 10], [10, 20]]), 20);
  assertEquals(minutesRunning([[0, 5], [15, 20]]), 10);
  assertEquals(minutesRunning([[0, 0], [20, 20]]), 0);
  assertEquals(minutesRunning([[0, 15], [5, 10]]), 15);
});

Deno.test("once the cook settles an oven clash, a recipe's oven figure is not held against the plan", () => {
  const plan = goodPlan();
  for (const i of [2, 3]) {
    plan.tasks[i] = {
      ...plan.tasks[i],
      station: { oven: "oven", shelf: 1, temp_c: 200 },
    };
  }
  const unasked = scoreFeast(passing(plan));
  assertEquals(
    unasked.facts.find((f) => f.id === "bake-oven")?.pass,
    false,
  );
  const run = passing(plan);
  run.transcript.unshift({
    tool: "ask_cook",
    input: { topic: "oven", question: "One oven, two temps?", options: [] },
    result: { answer: "All at 200°C." },
  });
  const asked = scoreFeast(run);
  assertEquals(asked.facts.find((f) => f.id === "bake-oven"), {
    id: "bake-oven",
    scored: false,
    why: "the cook set the oven (200°C): not scored",
  });
});

Deno.test("an oven figure the cook never named is the agent's call, and is scored", () => {
  const plan = goodPlan();
  for (const i of [2, 3]) {
    plan.tasks[i] = {
      ...plan.tasks[i],
      station: { oven: "oven", shelf: 1, temp_c: 200 },
    };
  }
  const run = passing(plan);
  run.transcript.unshift({
    tool: "ask_cook",
    input: { topic: "oven", question: "One oven, two temps?", options: [] },
    result: { answer: "Bake first at 180°C, then turn it up to 220 C." },
  });
  assertEquals(scoreFeast(run).facts.find((f) => f.id === "bake-oven"), {
    id: "bake-oven",
    scored: true,
    pass: false,
    why: "at 200°C",
  });
});

Deno.test("the cook's answers name oven figures in any of their words", () => {
  const said = (answer: string) =>
    [...cookTemperatures([{
      tool: "ask_cook",
      input: { topic: "oven" },
      result: { answer },
    }])].sort();
  assertEquals(said("All at 200°C."), [200]);
  assertEquals(said("200 C, then up to 240 degrees"), [200, 240]);
  assertEquals(said("220º for the lot"), [220]);
  assertEquals(said("500°F or as hot as it goes"), []);
  assertEquals(said("450 degrees Fahrenheit"), []);
  assertEquals(said("Half one. 4 rings, 2 shelves."), []);
  assertEquals(
    [...cookTemperatures([{
      tool: "check_plan",
      input: {},
      result: { answer: "200°C" },
    }])],
    [],
  );
});

Deno.test("an order fact waits only for the tasks that use the first result", () => {
  const plan = goodPlan();
  plan.tasks.push({
    id: "b0",
    dish: "bake",
    label: "Grease the tin",
    kind: "passive",
    start: "11:30",
    minutes: 2,
    sources: ["step:bake.2"],
  });
  const c = meal();
  c.facts = [{
    id: "onion-into-bake",
    dish: "bake",
    sources: ["line:l1", "step:bake.2"],
    says: "The onion is chopped before it goes in.",
    check: { kind: "order", first: ["line:l1"], then: ["step:bake.2"] },
  }];
  const ok = scoreFeast({ ...passing(plan), case: c });
  assertEquals(ok.facts[0].pass, true, ok.facts[0].why);
  plan.tasks[3] = { ...plan.tasks[3], start: "11:35" };
  const early = scoreFeast({ ...passing(plan), case: c });
  assertEquals(early.facts[0].pass, false);
});

Deno.test("an order fact waits on the last of the first result, not the prep before it", () => {
  // As in a paid run: the parsnips are peeled, then boiled and mashed. The
  // frying, a job of the same step, waits on the peeling through another
  // dish's chopping, never on the mash; only the mixing uses the mash.
  const plan = goodPlan();
  plan.tasks[1] = { ...plan.tasks[1], after: ["p1"] };
  plan.tasks.push(
    {
      id: "o1",
      dish: "bake",
      label: "Sweat the onion",
      kind: "passive",
      start: "11:40",
      minutes: 15,
      station: { hob: 2 },
      after: ["p1"],
      sources: ["line:l1"],
    },
    {
      id: "t1",
      dish: "bake",
      label: "Line the tin",
      kind: "hands",
      start: "11:45",
      minutes: 3,
      after: ["p2"],
      sources: ["step:bake.2"],
    },
  );
  plan.tasks[3] = { ...plan.tasks[3], start: "11:55", after: ["o1", "b1"] };
  const c = meal();
  c.facts = [{
    id: "onion-into-bake",
    dish: "bake",
    sources: ["line:l1", "step:bake.2"],
    says: "The onion is softened before it goes in.",
    check: { kind: "order", first: ["line:l1"], then: ["step:bake.2"] },
  }];
  const ok = scoreFeast({ ...passing(plan), case: c });
  assertEquals(ok.facts[0], {
    id: "onion-into-bake",
    scored: true,
    pass: true,
    why: "in order",
  });
  plan.tasks[3] = { ...plan.tasks[3], start: "11:50" };
  const early = scoreFeast({ ...passing(plan), case: c });
  assertEquals(early.facts[0].why, "a task using it starts before it is done");
});
