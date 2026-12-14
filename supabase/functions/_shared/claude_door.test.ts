// Opening a household's key at a Claude door, and writing back what Anthropic
// said of it. The five doors' own runs are in `claude_doors.test.ts`.

import { assert, assertEquals, assertRejects } from "@std/assert";
import { ProviderHttpError } from "./adapters/http.ts";
import {
  type ClosedDoor,
  isClosed,
  openClaudeDoor,
  type OpenDoor,
} from "./claude_door.ts";
import { KekConfigError, last4, sealKey } from "./claude_key.ts";
import {
  bearerFor,
  FakeDoors,
  fakeWiring,
  FAMILY,
  FOREIGN_HOME,
  HOME,
  kek,
} from "./claude_key_fake.ts";
import { KEY_FAILURES } from "./failures.ts";
import { readCaller } from "./auth.ts";

const KEY = "sk-ant-api03-household-key-0123456789-wxyz";

const req = (home = HOME) =>
  new Request("https://fn.test", {
    method: "POST",
    headers: { Authorization: bearerFor(home) },
  });

function callerOf(r: Request) {
  const c = readCaller(r);
  assert(!("error" in c));
  return c;
}

async function quietly<T>(fn: () => Promise<T>): Promise<[T, string[]]> {
  const said: string[] = [];
  const before = [console.error, console.log];
  console.error = (...a: unknown[]) => said.push(a.join(" "));
  console.log = (...a: unknown[]) => said.push(a.join(" "));
  try {
    return [await fn(), said];
  } finally {
    [console.error, console.log] = before;
  }
}

async function withKey(state: "set" | "refused" | "no_credit" = "set") {
  const k1 = await kek("k1", 1);
  const doors = new FakeDoors();
  await doors.store(FAMILY, await sealKey(KEY, FAMILY, k1), "k1", last4(KEY));
  doors.row().state = state;
  doors.calls.length = 0;
  return { doors, keks: { current: k1, previous: null } };
}

async function open(
  doors: FakeDoors,
  keks: Parameters<typeof fakeWiring>[1],
  home = HOME,
) {
  const r = req(home);
  return await openClaudeDoor(r, callerOf(r), fakeWiring(doors, keks), "t");
}

function asOpen(d: OpenDoor | ClosedDoor): OpenDoor {
  assert(!isClosed(d), `expected an open door, got ${JSON.stringify(d)}`);
  return d;
}

Deno.test("door — the household's own key opens the door", async () => {
  const { doors, keks } = await withKey();
  const door = asOpen(await open(doors, keks));
  assertEquals(door.apiKey, KEY);
  assertEquals(door.familyId, FAMILY);
});

Deno.test("door — no key is `no_key`, before any model call", async () => {
  const doors = new FakeDoors();
  const keks = { current: await kek("k1", 1), previous: null };
  const door = await open(doors, keks);
  assert(isClosed(door));
  assertEquals(door.status, KEY_FAILURES.no_key.status);
  assertEquals(door.body, { error: KEY_FAILURES.no_key.error, code: "no_key" });
});

Deno.test("door — a key no KEK opens is `key_unreadable`", async () => {
  const { doors } = await withKey();
  // The slot that sealed it (k1) is gone: the server now holds only k9.
  const keks = { current: await kek("k9", 9), previous: null };
  const [door] = await quietly(() => open(doors, keks));
  assert(isClosed(door));
  assertEquals(door.body.code, "key_unreadable");
  assertEquals(doors.row().state, "unreadable");
});

Deno.test("door — a home that is not the caller's household is 403 with no code", async () => {
  const { doors, keks } = await withKey();
  const door = await open(doors, keks, FOREIGN_HOME);
  assert(isClosed(door));
  assertEquals(door.status, 403);
  assertEquals(door.body.code, undefined);
  assertEquals(doors.calls, [], "nothing of the key is read");
});

Deno.test("door — a server with no KEK is a 500 that names nothing", async () => {
  const { doors } = await withKey();
  const wiring = {
    ...fakeWiring(doors, { current: await kek("k1", 1), previous: null }),
    keks: () =>
      Promise.reject(new KekConfigError("CLAUDE_KEY_KEK_A", "is not set")),
  };
  const r = req();
  const [door, said] = await quietly(() =>
    openClaudeDoor(r, callerOf(r), wiring, "read-label")
  );
  assert(isClosed(door));
  assertEquals(door.status, 500);
  assertEquals(door.body, { error: "read-label is not configured" });
  assert(said[0].includes("CLAUDE_KEY_KEK_A is not set"));
  assertEquals(
    doors.row().state,
    "set",
    "a misconfigured server marks nothing",
  );
});

// --- What a call says of the key ---------------------------------------------

function adapterThat(outcome: () => Promise<string>) {
  return {
    name: "fake",
    seen: [] as string[],
    call(this: { seen: string[] }, x: string) {
      this.seen.push(x);
      return outcome();
    },
  };
}

const anthropic = (status: number, type: string, message = "x") =>
  new ProviderHttpError(
    "Claude",
    status,
    JSON.stringify({ type: "error", error: { type, message } }),
  );

Deno.test("watch — a 401 marks the key refused and still throws", async () => {
  const { doors, keks } = await withKey();
  const door = asOpen(await open(doors, keks));
  const adapter = door.watch(
    adapterThat(() => Promise.reject(anthropic(401, "authentication_error"))),
  );
  await assertRejects(() => adapter.call("a"), ProviderHttpError);
  assertEquals(doors.row().state, "refused");
});

Deno.test("watch — credit too low marks no_credit, and a later good call clears it", async () => {
  const { doors, keks } = await withKey();
  const first = asOpen(await open(doors, keks)).watch(
    adapterThat(() =>
      Promise.reject(
        anthropic(
          400,
          "invalid_request_error",
          "Your credit balance is too low",
        ),
      )
    ),
  );
  await assertRejects(() => first.call("a"));
  assertEquals(doors.row().state, "no_credit");

  const later = asOpen(await open(doors, keks)).watch(
    adapterThat(() => Promise.resolve("ok")),
  );
  assertEquals(await later.call("b"), "ok");
  assertEquals(doors.row().state, "set");
});

Deno.test("watch — busy leaves the state as it was", async () => {
  for (
    const e of [
      anthropic(429, "rate_limit_error"),
      anthropic(529, "overloaded_error"),
    ]
  ) {
    const { doors, keks } = await withKey("no_credit");
    const adapter = asOpen(await open(doors, keks)).watch(
      adapterThat(() => Promise.reject(e)),
    );
    await assertRejects(() => adapter.call("a"));
    assertEquals(doors.row().state, "no_credit");
    assertEquals(doors.calls.filter((c) => c.startsWith("mark")), []);
  }
});

Deno.test("watch — a good call on a set key writes nothing", async () => {
  const { doors, keks } = await withKey();
  const adapter = asOpen(await open(doors, keks)).watch(
    adapterThat(() => Promise.resolve("ok")),
  );
  await adapter.call("a");
  await adapter.call("b");
  assertEquals(doors.calls, ["sealed"]);
  // The method ran on the real object: `this` is the adapter, not the proxy.
  assertEquals(adapter.seen, ["a", "b"]);
});

Deno.test("watch — the key is blanked out of whatever is thrown", async () => {
  const { doors, keks } = await withKey();
  const adapter = asOpen(await open(doors, keks)).watch(
    adapterThat(() =>
      Promise.reject(new Error(`transport echoed x-api-key: ${KEY}`))
    ),
  );
  const e = await assertRejects(() => adapter.call("a"), Error);
  assert(!e.message.includes(KEY) && !(e.stack ?? "").includes(KEY));
  assert(e.message.includes("[redacted]"));

  const http = asOpen(await open(doors, keks)).watch(
    adapterThat(() =>
      Promise.reject(new ProviderHttpError("Claude", 400, `bad key ${KEY}`))
    ),
  );
  const he = await assertRejects(() => http.call("a"), ProviderHttpError);
  assert(!he.message.includes(KEY) && !he.body.includes(KEY));
  assertEquals(he.status, 400);
});

Deno.test("watch — observers set on the wrapper reach the adapter", async () => {
  const { doors, keks } = await withKey();
  const inner: { name: string; onProgress?: () => void } = { name: "fake" };
  const outer = asOpen(await open(doors, keks)).watch(inner);
  const sink = () => {};
  outer.onProgress = sink;
  assertEquals(inner.onProgress, sink);
  assertEquals(outer.name, "fake");
});
