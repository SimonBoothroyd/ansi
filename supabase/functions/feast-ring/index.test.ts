// `feast-ring` over fakes (exec plan 0070, slice 8): only its caller gets in,
// each ring claimed goes to its feast's home in plain words and is marked
// sent, and a ring no device took is left to be taken again.

import { assertEquals } from "@std/assert";
import {
  doneTitle,
  makeHandler,
  type Ring,
  ringMessage,
  sameSecret,
} from "./index.ts";
import { RecordingSender } from "../_shared/push_fake.ts";
import type { PushReport } from "../_shared/push.ts";

const ROAST: Ring = {
  household_id: "home-a",
  feast_id: "f1",
  task_id: "roast-in",
  plan_planned_at: new Date("2026-12-24T20:00:00Z"),
  ends_at: new Date("2026-12-25T13:47:00Z"),
  label: "Nut roast in the oven",
  dish_title: "Nut Roast",
  next_label: "Nut roast rests",
  feast_name: "Christmas dinner",
  kind: "timer",
  does: "It’s out",
};

function call(secret: string | null, method = "POST") {
  return new Request("http://x/feast-ring", {
    method,
    headers: secret ? { "x-ring-secret": secret } : {},
    body: method === "POST" ? "{}" : undefined,
  });
}

function setUp(rings: Ring[], report?: PushReport) {
  const sender = new RecordingSender(report);
  const marked: Ring[] = [];
  let claims = 0;
  const handler = makeHandler({
    secret: "s3cret",
    claim: () => {
      claims++;
      return Promise.resolve(rings);
    },
    sent: (ring) => {
      marked.push(ring);
      return Promise.resolve();
    },
    send: sender.send,
  });
  return { handler, sender, marked, claims: () => claims };
}

Deno.test("a timer done says so in plain words, and what to do now", () => {
  assertEquals(ringMessage(ROAST), {
    householdId: "home-a",
    kind: "feast_timer",
    title: "Nut roast is done",
    body: "Nut roast rests",
    data: {
      timer_id: "feast:f1:roast-in",
      feast_id: "f1",
      task_id: "roast-in",
      ends_at: "2026-12-25T13:47:00.000Z",
      route: "/feasts/f1",
      feast_name: "Christmas dinner",
      does: "It’s out",
    },
    collapseKey: "feast:f1:roast-in",
    ttlSeconds: 300,
  });
  assertEquals(ringMessage({ ...ROAST, next_label: null }).body, "Nut Roast");
});

Deno.test("something due to go in asks for the tap that says it is", () => {
  assertEquals(
    ringMessage({
      ...ROAST,
      kind: "start",
      label: "Put the nut roast in, covered with foil",
      next_label: null,
      does: "It’s in",
    }),
    {
      householdId: "home-a",
      kind: "feast_start",
      title: "Put the nut roast in, covered with foil",
      body: "Nut Roast · tap “It’s in” once it is",
      data: {
        feast_id: "f1",
        task_id: "roast-in",
        route: "/feasts/f1",
        feast_name: "Christmas dinner",
        does: "It’s in",
      },
      collapseKey: "feast:f1:roast-in:start",
      ttlSeconds: 300,
    },
  );
});

Deno.test("only the ring's caller gets in, and nothing is claimed for anyone else", async () => {
  const t = setUp([ROAST]);
  assertEquals((await t.handler(call(null))).status, 401);
  assertEquals((await t.handler(call("guess"))).status, 401);
  assertEquals((await t.handler(call("s3cret", "GET"))).status, 405);
  assertEquals(t.claims(), 0);
  const unset = makeHandler({
    secret: null,
    claim: () => Promise.resolve([]),
    sent: () => Promise.resolve(),
    send: () => Promise.reject(new Error("never")),
  });
  assertEquals((await unset(call("anything"))).status, 401);
});

Deno.test("each ring claimed goes to its home and is marked sent", async () => {
  const york = { ...ROAST, task_id: "tins", label: "Tins heating" };
  const t = setUp([ROAST, york]);
  const res = await t.handler(call("s3cret"));
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { rings: 2, sent: 2, gone: 0, failed: 0 });
  assertEquals(t.sender.messages.map((m) => m.collapseKey), [
    "feast:f1:roast-in",
    "feast:f1:tins",
  ]);
  assertEquals(t.marked.map((r) => r.task_id), ["roast-in", "tins"]);
});

Deno.test("a ring no device took is left to be taken again", async () => {
  const t = setUp([ROAST], { devices: 2, sent: 0, gone: 0, failed: 2 });
  const res = await t.handler(call("s3cret"));
  assertEquals(await res.json(), { rings: 1, sent: 0, gone: 0, failed: 2 });
  assertEquals(t.marked, []);
});

Deno.test("a home with no device that rings is done with", async () => {
  const t = setUp([ROAST], { devices: 0, sent: 0, gone: 0, failed: 0 });
  await t.handler(call("s3cret"));
  assertEquals(t.marked.length, 1);
});

Deno.test("rings that cannot be read are a 503, for the next look to retry", async () => {
  const handler = makeHandler({
    secret: "s3cret",
    claim: () => Promise.reject(new Error("db down")),
    sent: () => Promise.resolve(),
    send: () => Promise.reject(new Error("never")),
  });
  assertEquals((await handler(call("s3cret"))).status, 503);
});

Deno.test("the secret compares whole", () => {
  assertEquals(sameSecret("abc", "abc"), true);
  assertEquals(sameSecret("abc", "abd"), false);
  assertEquals(sameSecret("abc", "abcd"), false);
  assertEquals(sameSecret("", "a"), false);
});

Deno.test("the title names the dish a job is named for, else the job", () => {
  assertEquals(
    doneTitle("Nut roast in the oven", "Nut Roast"),
    "Nut roast is done",
  );
  assertEquals(doneTitle("Roasties in", "Roasties"), "Roasties are done");
  assertEquals(
    doneTitle("Yorkshire puddings rise", "Yorkshire Puddings"),
    "Yorkshire puddings are done",
  );
  assertEquals(
    doneTitle("Tins heating", "Yorkshire Puddings"),
    "Tins heating is done",
  );
  assertEquals(doneTitle("Nutmeg grated", "Nut"), "Nutmeg grated is done");
});
