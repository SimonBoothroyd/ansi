// What each planning notice says by push, and that a cook's own stop says
// nothing.

import { assertEquals } from "@std/assert";
import {
  FEAST_RUN_PUSH_KIND,
  type FeastRunNoticeRun,
  type FeastRunPush,
  feastRunPush,
  pushFeastRunNotifier,
} from "./feast_run_notify.ts";

const run: FeastRunNoticeRun = {
  runId: "r1",
  homeId: "h1",
  feastId: "f1",
  title: "Christmas dinner",
  day: "2026-12-25",
};

Deno.test("a question goes to the home, opens planning, and a reminder replaces it", () => {
  const q = feastRunPush({
    kind: "question",
    run,
    topic: "oven",
    question: "The oven: the recipes want four temperatures.",
  })!;
  assertEquals(q.householdId, "h1");
  assertEquals(q.kind, FEAST_RUN_PUSH_KIND);
  assertEquals(q.title, "Claude has a question");
  assertEquals(q.body, "The oven: the recipes want four temperatures.");
  assertEquals(q.data?.route, "/feasts/f1/planning");
  assertEquals(q.data?.feast_name, "Christmas dinner");
  const r = feastRunPush({
    kind: "reminder",
    run,
    topic: "oven",
    question: "The oven: the recipes want four temperatures.",
  })!;
  assertEquals(r.title, "Claude is still waiting on your answer");
  assertEquals(r.collapseKey, q.collapseKey);
});

Deno.test("planned says the day, the start and the time to eat, and opens the feast", () => {
  const p = feastRunPush({
    kind: "planned",
    run,
    startAt: "11:20",
    eatAt: "14:00",
  })!;
  assertEquals(p.title, "Planned");
  assertEquals(p.body, "For Friday: start prepping at 11:20, eat at 14:00.");
  assertEquals(p.data?.route, "/feasts/f1");
  assertEquals(
    feastRunPush({ kind: "planned", run, startAt: null, eatAt: "14:00" })!
      .body,
    "For Friday: eat at 14:00.",
  );
});

Deno.test("not quite there says whether the cap stopped it", () => {
  assertEquals(
    feastRunPush({ kind: "not_quite", run, capped: true })!.body,
    "Claude has spent this feast's cap. Open it to choose what's next.",
  );
  assertEquals(
    feastRunPush({ kind: "not_quite", run, capped: false })!.title,
    "Not quite there",
  );
});

Deno.test("a cook's own stop pushes nothing; a stop with a reason does", () => {
  assertEquals(
    feastRunPush({ kind: "stopped", run, message: null }),
    null,
  );
  assertEquals(
    feastRunPush({ kind: "stopped", run, message: "Couldn't reach Claude." })!
      .body,
    "Couldn't reach Claude.",
  );
});

Deno.test("the notifier sends what the notice says, and nothing for none", async () => {
  const sent: FeastRunPush[] = [];
  const notifier = pushFeastRunNotifier((p) => {
    sent.push(p);
    return Promise.resolve();
  });
  await notifier.notify({ kind: "stopped", run, message: null });
  await notifier.notify({ kind: "not_quite", run, capped: false });
  assertEquals(sent.map((p) => p.title), ["Not quite there"]);
});
