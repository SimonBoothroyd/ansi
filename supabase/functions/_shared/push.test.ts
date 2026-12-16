// The sender (exec plan 0070, slice 8): every device of the home, by its
// platform; a gone device forgotten; a missing platform counted, never thrown;
// and the live wiring reads only what its secrets configure.

import { assert, assertEquals, assertRejects } from "@std/assert";
import {
  pushDepsFrom,
  pushPayload,
  sendToHousehold,
  sqlPushStore,
} from "./push.ts";
import {
  androidDevice,
  fakePushDeps,
  FakePushTransport,
  webDevice,
} from "./push_fake.ts";

const HOME = "home-a";

Deno.test("a push reaches every device of the home, each by its platform", async () => {
  const deps = fakePushDeps({
    [HOME]: [androidDevice("ada"), androidDevice("jun"), webDevice("ipad")],
    "home-b": [androidDevice("bo")],
  });
  const report = await sendToHousehold({
    householdId: HOME,
    kind: "feast_timer",
    title: "Time’s up: Nut roast in the oven",
    body: "Nut roast rests",
    data: { timer_id: "feast:f:t", route: "/feasts/f" },
    collapseKey: "feast:f:t",
  }, deps);
  assertEquals(report, { devices: 3, sent: 3, gone: 0, failed: 0 });
  assertEquals(deps.android.sent.map((s) => s.device.id), ["ada", "jun"]);
  assertEquals(deps.web.sent.map((s) => s.device.id), ["ipad"]);
  const [first] = deps.android.sent;
  assertEquals(first.payload, {
    timer_id: "feast:f:t",
    route: "/feasts/f",
    kind: "feast_timer",
    title: "Time’s up: Nut roast in the oven",
    body: "Nut roast rests",
    tag: "feast:f:t",
  });
  assertEquals(first.collapseKey, "feast:f:t");
  assertEquals(first.ttlSeconds, 300);
});

Deno.test("the payload's own words win over data of the same name", () => {
  assertEquals(
    pushPayload({
      householdId: HOME,
      kind: "feast_question",
      title: "Claude has a question",
      body: "About Christmas dinner",
      data: { title: "not this", kind: "nor this" },
    }),
    {
      kind: "feast_question",
      title: "Claude has a question",
      body: "About Christmas dinner",
      tag: "feast_question",
    },
  );
});

Deno.test("a device the service says is gone is forgotten; a failure is counted", async () => {
  const deps = fakePushDeps({
    [HOME]: [androidDevice("ada"), androidDevice("old"), webDevice("ipad")],
  });
  deps.android = new FakePushTransport((d) => d.id === "old" ? "gone" : "sent");
  deps.web = new FakePushTransport(() => "failed");
  const report = await sendToHousehold(
    { householdId: HOME, kind: "k", title: "t", body: "b", ttlSeconds: 60 },
    deps,
  );
  assertEquals(report, { devices: 3, sent: 1, gone: 1, failed: 1 });
  assertEquals(deps.store.forgotten, ["old"]);
});

Deno.test("a platform not configured, or a send that throws, fails that device only", async () => {
  const deps = fakePushDeps({
    [HOME]: [androidDevice("ada"), webDevice("ipad")],
  });
  const report = await sendToHousehold(
    { householdId: HOME, kind: "k", title: "t", body: "b" },
    {
      store: deps.store,
      android: null,
      web: {
        send: () => Promise.reject(new TypeError("network")),
      },
    },
  );
  assertEquals(report, { devices: 2, sent: 0, gone: 0, failed: 2 });
});

Deno.test("a home with no device sends nothing", async () => {
  const deps = fakePushDeps();
  assertEquals(
    await sendToHousehold(
      { householdId: HOME, kind: "k", title: "t", body: "b" },
      deps,
    ),
    { devices: 0, sent: 0, gone: 0, failed: 0 },
  );
});

Deno.test("a store that cannot be read is the caller's to retry", async () => {
  await assertRejects(() =>
    sendToHousehold(
      { householdId: HOME, kind: "k", title: "t", body: "b" },
      {
        store: {
          devicesOf: () => Promise.reject(new Error("db down")),
          forget: () => Promise.resolve(),
        },
        android: null,
        web: null,
      },
    )
  );
});

Deno.test("the store reads push_devices_of and keeps only whole devices", async () => {
  const queries: [string, unknown[]][] = [];
  const store = sqlPushStore(<T>(text: string, params: unknown[]) => {
    queries.push([text, params]);
    return Promise.resolve([
      { id: "a", platform: "android", token: "fcm-a", keys: null },
      {
        id: "w",
        platform: "web",
        token: "https://push.example/w",
        keys: { p256dh: "BP", auth: "au" },
      },
      { id: "half", platform: "web", token: "https://x", keys: {} },
    ] as T[]);
  });
  const devices = await store.devicesOf(HOME);
  assertEquals(devices.map((d) => d.id), ["a", "w"]);
  assertEquals(queries[0], [
    "select id, platform, token, keys from push_devices_of($1)",
    [HOME],
  ]);
  await store.forget("a");
  assert(queries[1][0].startsWith("update push_device set deleted_at"));
  assertEquals(queries[1][1], ["a"]);
});

Deno.test("the live wiring configures only the platforms its secrets name", async () => {
  const sql = () => Promise.resolve([]);
  const none = await pushDepsFrom(() => undefined, sql);
  assertEquals([none.android, none.web], [null, null]);
  const broken = await pushDepsFrom(
    (name) =>
      ({
        FCM_SERVICE_ACCOUNT: "{not json",
        VAPID_PUBLIC_KEY: "short",
        VAPID_PRIVATE_KEY: "short",
      })[name],
    sql,
  );
  assertEquals([broken.android, broken.web], [null, null]);
});
