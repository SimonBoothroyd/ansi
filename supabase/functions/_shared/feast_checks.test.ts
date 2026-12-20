// The checks of one conversation: a patch applied against an earlier check,
// a submit by id, an option's check and its refusal, code's draft as c1, and
// the checks rebuilt from the conversation itself.

import { assertEquals } from "@std/assert";
import {
  checkInputs,
  cookAnswer,
  FeastChecks,
  unpassedOption,
} from "./feast_checks.ts";

const task = (id: string, start = "12:00") => ({
  id,
  dish: id.split("-")[0],
  label: `Do ${id}`,
  kind: "passive",
  start,
  minutes: 10,
});

const draft = { tasks: [task("a-1"), task("a-2"), task("b-1")] };

const ids = (plan: Record<string, unknown>) =>
  (plan.tasks as { id: string }[]).map((t) => t.id);

Deno.test("the whole plan is the first check, c1", () => {
  const checks = new FeastChecks();
  const read = checks.add({ plan: draft });
  assertEquals(read, { check: "c1", plan: draft });
  assertEquals(checks.ids, ["c1"]);
});

Deno.test("a patch replaces a task where it stands, adds a new one at the end, and takes one out", () => {
  const checks = new FeastChecks();
  checks.add({ plan: draft });
  const read = checks.add({
    base: "c1",
    upsert: [task("a-2", "13:00"), task("c-1")],
    remove: ["b-1"],
  });
  if ("error" in read) throw new Error(read.error);
  assertEquals(read.check, "c2");
  assertEquals(ids(read.plan), ["a-1", "a-2", "c-1"]);
  assertEquals((read.plan.tasks as { start: string }[])[1].start, "13:00");
  // The base is untouched: c1 is still the draft.
  assertEquals(checks.plan("c1"), draft);
});

Deno.test("a patch may build on any earlier check, not only the last", () => {
  const checks = new FeastChecks();
  checks.add({ plan: draft });
  checks.add({ base: "c1", remove: ["a-1"] });
  const read = checks.add({ base: "c1", upsert: [task("b-1", "13:30")] });
  if ("error" in read) throw new Error(read.error);
  assertEquals(read.check, "c3");
  assertEquals(ids(read.plan), ["a-1", "a-2", "b-1"]);
});

Deno.test("an empty patch checks the base again under a new id", () => {
  const checks = new FeastChecks();
  checks.add({ plan: draft });
  assertEquals(checks.add({ base: "c1" }), { check: "c2", plan: draft });
});

Deno.test("a patch that cannot be read is sent back, takes no id, and the run goes on", () => {
  const checks = new FeastChecks();
  assertEquals(checks.add({ base: "c1", remove: ["a-1"] }), {
    error: 'input.base: no check "c1"; there is no check yet: send the ' +
      "whole plan",
  });
  checks.add({ plan: draft });
  const errors = [
    [{ base: "c9" }, 'input.base: no check "c9"; the latest is c1'],
    [{ base: 1 }, "input.base: required, a check's id such as c1"],
    [{ base: "c1", remove: ["z-1"] }, "input.remove[0]: no task z-1 in c1"],
    [
      { base: "c1", remove: "a-1" },
      "input.remove: expected a list of task ids",
    ],
    [{ base: "c1", upsert: [{ label: "x" }] }, "input.upsert[0].id: required"],
    [
      { base: "c1", upsert: [task("a-1"), task("a-1")] },
      "input.upsert[1]: a-1 is given twice",
    ],
    [
      { base: "c1", upsert: [task("a-1")], remove: ["a-1"] },
      "input.remove[0]: a-1 is in upsert too; give it once",
    ],
    [
      { plan: draft, base: "c1" },
      "input: give plan (the whole plan) or a patch (base, upsert, remove), " +
      "not both",
    ],
    [
      {},
      "input: give plan (the whole plan) or a patch: base (a check's id), " +
      "upsert and remove",
    ],
    [{ plan: "tasks" }, "input.plan: expected an object"],
    ["plan", "input: expected an object"],
  ] as const;
  for (const [input, error] of errors) {
    assertEquals(checks.add(input), { error }, JSON.stringify(input));
  }
  // None of them took an id: the next good check is c2.
  assertEquals(checks.ids, ["c1"]);
  const next = checks.add({ base: "c1", remove: ["a-1"] });
  assertEquals("check" in next && next.check, "c2");
});

Deno.test("the checks are rebuilt from the conversation's check_plan inputs, in order", () => {
  const messages = [
    { role: "user", content: "Plan these." },
    {
      role: "assistant",
      content: [
        { type: "thinking", thinking: "…" },
        {
          type: "tool_use",
          id: "t1",
          name: "check_plan",
          input: { plan: draft },
        },
      ],
    },
    { role: "user", content: [{ type: "tool_result", tool_use_id: "t1" }] },
    {
      role: "assistant",
      content: [
        // Unread: no id, then as now.
        {
          type: "tool_use",
          id: "t2",
          name: "check_plan",
          input: { base: "c7" },
        },
        {
          type: "tool_use",
          id: "t3",
          name: "check_plan",
          input: { base: "c1", remove: ["b-1"] },
        },
        {
          type: "tool_use",
          id: "t4",
          name: "submit_plan",
          input: { check: "c2" },
        },
      ],
    },
  ];
  const inputs = checkInputs(messages);
  assertEquals(inputs.length, 3);
  const checks = FeastChecks.replay(inputs);
  assertEquals(checks.ids, ["c1", "c2"]);
  assertEquals(ids(checks.plan("c2")!), ["a-1", "a-2"]);
  // Replayed again, the same ids and plans.
  const again = FeastChecks.replay(checkInputs(messages));
  assertEquals(again.plan("c2"), checks.plan("c2"));
});

Deno.test("a submit names a check by id, or the whole plan", () => {
  const checks = new FeastChecks();
  checks.add({ plan: draft });
  assertEquals(checks.submitted({ check: "c1" }), { check: "c1", plan: draft });
  assertEquals(checks.submitted({ plan: draft }), { plan: draft });
  assertEquals(checks.submitted({ check: "c2" }), {
    error: 'input.check: no check "c2"; the latest is c1',
  });
  assertEquals(checks.submitted({ check: "c1", plan: draft }), {
    error: "input: give check or plan, not both",
  });
  assertEquals(checks.submitted({}), {
    error: "input: give check (the id of a check that passed) or plan",
  });
});

Deno.test("an option's check is read, and one that names no check is sent back", () => {
  const checks = new FeastChecks();
  checks.add({ plan: draft });
  const options = (...c: (string | undefined)[]) => ({
    options: c.map((check, n) => ({ label: `O${n}`, check })),
  });
  assertEquals(checks.optionChecks(options("c1", "", undefined)), {
    checks: ["c1", "", ""],
  });
  assertEquals(checks.optionChecks(options("c1", "c4")), {
    error: 'input.options[1].check: no check "c4"; the latest is c1',
  });
});

Deno.test("the answer carries the picked option's check; the cook's own words carry none", () => {
  const input = {
    options: [
      { label: "All at 200°", check: "c3" },
      { label: "Up to 220°", check: "" },
    ],
  };
  assertEquals(cookAnswer("All at 200°", input), {
    answer: "All at 200°",
    check: "c3",
  });
  assertEquals(cookAnswer("Up to 220°", input), { answer: "Up to 220°" });
  assertEquals(cookAnswer("All at 200°C, checked by eye", input), {
    answer: "All at 200°C, checked by eye",
  });
});

Deno.test("code's draft in the first turn is c1, and the conversation's checks follow it", () => {
  const messages = [
    {
      role: "user",
      content: JSON.stringify({
        title: "Christmas",
        draft: { check: "c1", plan: draft, ok: false },
      }),
    },
    {
      role: "assistant",
      content: [{
        type: "tool_use",
        id: "t1",
        name: "check_plan",
        input: { base: "c1", remove: ["b-1"] },
      }],
    },
  ];
  const checks = FeastChecks.fromConversation(messages);
  assertEquals(checks.ids, ["c1", "c2"]);
  assertEquals(checks.plan("c1"), draft);
  assertEquals(ids(checks.plan("c2")!), ["a-1", "a-2"]);
  // A first turn with no draft (or not JSON) seeds nothing.
  assertEquals(
    FeastChecks.fromConversation([{ role: "user", content: "Plan these." }])
      .ids,
    [],
  );
});

Deno.test("a question is refused while an option's plan has not passed", () => {
  const input = (...o: { lines: string[]; check: string }[]) => ({
    options: o.map((x, n) => ({ label: `O${n}`, ...x })),
  });
  const passed = (c: string) => c === "c2";
  const plan = ["Stuffing · 13:35–14:00 · 200°"];
  assertEquals(
    unpassedOption(
      input({ lines: plan, check: "c2" }, { lines: [], check: "" }),
      ["c2", ""],
      passed,
    ),
    null,
  );
  assertEquals(
    unpassedOption(
      input({ lines: plan, check: "c2" }, { lines: plan, check: "c1" }),
      ["c2", "c1"],
      passed,
    ),
    "input.options[1].check: c1 did not pass; fix the plan, check it " +
      "again, and offer only plans that pass",
  );
  assertEquals(
    unpassedOption(input({ lines: plan, check: "" }), [""], passed),
    "input.options[0].check: this option is a plan; check it, and give " +
      "the id of a check that passed",
  );
  // An option with no lines that names a check is held to it too.
  assertEquals(
    unpassedOption(input({ lines: [], check: "c1" }), ["c1"], passed),
    "input.options[0].check: c1 did not pass; fix the plan, check it " +
      "again, and offer only plans that pass",
  );
});
