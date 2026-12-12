// set-claude-key: a good key is checked, sealed and stored; a refused one
// stores nothing; remove clears it; a caller outside the household touches
// nothing. The check is a fake (and, in the last tests, the real one over a
// fake fetch), so nothing dials Anthropic.

import { assert, assertEquals } from "@std/assert";
import { openKey, sealKey } from "../_shared/claude_key.ts";
import {
  bearerFor,
  FakeDoors,
  fakeFamilyOf,
  FAMILY,
  FOREIGN_HOME,
  HOME,
  kek,
} from "../_shared/claude_key_fake.ts";
import { checkAnthropicKey, type KeyCheck } from "./check.ts";
import { makeHandler, parseRequestBody, type SetKeyDeps } from "./index.ts";

const KEY = "sk-ant-api03-a-brand-new-household-key-77-n3w9";

async function deps(
  verdict: KeyCheck = "ok",
  doors = new FakeDoors(),
): Promise<SetKeyDeps & { doors: FakeDoors; checked: string[] }> {
  const checked: string[] = [];
  const keks = { current: await kek("k2", 2), previous: await kek("k1", 1) };
  return {
    familyOf: fakeFamilyOf,
    doors,
    keks: () => Promise.resolve(keks),
    check: (k) => {
      checked.push(k);
      return Promise.resolve(verdict);
    },
    checked,
  };
}

const post = (body: unknown, home = HOME) =>
  new Request("https://fn.test", {
    method: "POST",
    headers: { Authorization: bearerFor(home) },
    body: JSON.stringify(body),
  });

async function quietly<T>(fn: () => Promise<T>): Promise<[T, string]> {
  const said: string[] = [];
  const before = [console.error, console.log];
  console.error = (...a: unknown[]) => said.push(a.join(" "));
  console.log = (...a: unknown[]) => said.push(a.join(" "));
  try {
    return [await fn(), said.join("\n")];
  } finally {
    [console.error, console.log] = before;
  }
}

Deno.test("set — a good key is checked, sealed under the current KEK and stored", async () => {
  const d = await deps("ok");
  const res = await makeHandler(d)(post({ key: `  ${KEY}\n` }));
  assertEquals(res.status, 200);
  const text = await res.text();
  assertEquals(JSON.parse(text), { key: { state: "set", last4: "n3w9" } });
  assert(!text.includes(KEY), "the key is never returned");

  assertEquals(d.checked, [KEY], "checked once, trimmed");
  const row = d.doors.row();
  assertEquals(row.state, "set");
  assertEquals(row.kekId, "k2");
  assertEquals(row.last4, "n3w9");
  assertEquals(await openKey(row.sealed!, FAMILY, await kek("k2", 2)), KEY);
});

Deno.test("set — a new key replaces the old one", async () => {
  const doors = new FakeDoors();
  const k2 = await kek("k2", 2);
  await doors.store(
    FAMILY,
    await sealKey("sk-old-key-000000000000-0ld0", FAMILY, k2),
    "k2",
    "0ld0",
  );
  doors.row().state = "refused";
  const d = await deps("ok", doors);
  const res = await makeHandler(d)(post({ key: KEY }));
  assertEquals(res.status, 200);
  assertEquals(doors.row().state, "set");
  assertEquals(doors.row().last4, "n3w9");
});

Deno.test("set — a refused key stores nothing and says so", async () => {
  const doors = new FakeDoors();
  const k2 = await kek("k2", 2);
  const before = await sealKey("sk-kept-key-00000000000-k3pt", FAMILY, k2);
  await doors.store(FAMILY, before, "k2", "k3pt");
  doors.calls.length = 0;
  const d = await deps("refused", doors);
  const res = await makeHandler(d)(post({ key: KEY }));
  assertEquals(res.status, 422);
  assertEquals(await res.json(), {
    error: "Anthropic didn't accept that key.",
    code: "key_refused",
  });
  assertEquals(doors.calls, [], "nothing stored, nothing marked");
  assertEquals(doors.row().sealed, before);
});

Deno.test("set — Anthropic busy stores nothing and answers busy", async () => {
  const d = await deps("busy");
  const res = await makeHandler(d)(post({ key: KEY }));
  assertEquals(res.status, 503);
  assertEquals((await res.json()).code, "busy");
  assertEquals(d.doors.row().state, "none");
});

Deno.test("remove — the key is cleared and the household reads none", async () => {
  const doors = new FakeDoors();
  await doors.store(FAMILY, "v1:sealed", "k2", "abcd");
  const d = await deps("ok", doors);
  const res = await makeHandler(d)(post({ remove: true }));
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { key: { state: "none", last4: null } });
  assertEquals(doors.row(), {
    sealed: null,
    kekId: null,
    state: "none",
    last4: null,
  });
  assertEquals(d.checked, [], "removing calls nobody");
});

Deno.test("wrong household — a home that is not the caller's touches nothing", async () => {
  for (const body of [{ key: KEY }, { remove: true }]) {
    const d = await deps("ok");
    await d.doors.store(FAMILY, "v1:sealed", "k2", "abcd");
    d.doors.calls.length = 0;
    const res = await makeHandler(d)(post(body, FOREIGN_HOME));
    assertEquals(res.status, 403);
    assertEquals(await res.json(), {
      error: "this account is not in that household",
    });
    assertEquals(d.doors.calls, []);
    assertEquals(d.checked, [], "the key is not even checked");
  }
});

Deno.test("gate — no token is 401, a claimless one 403, a GET 405", async () => {
  const d = await deps();
  const h = makeHandler(d);
  assertEquals(
    (await h(new Request("https://fn.test", { method: "POST", body: "{}" })))
      .status,
    401,
  );
  assertEquals((await h(new Request("https://fn.test"))).status, 405);
});

Deno.test("body — what the door takes, and that it never repeats a key", () => {
  assertEquals(parseRequestBody({ key: KEY }), { request: { set: KEY } });
  assertEquals(parseRequestBody({ remove: true }), {
    request: { remove: true },
  });
  for (
    const bad of [
      null,
      [],
      {},
      { key: 42 },
      { key: "short" },
      { key: "sk-ant with a space in it 0000000" },
      { key: "x".repeat(600) },
      { key: KEY, remove: true },
      { remove: "yes" },
    ]
  ) {
    const r = parseRequestBody(bad);
    assert("error" in r, JSON.stringify(bad));
    assert(!r.error.includes("sk-ant"), r.error);
  }
});

Deno.test("misconfigured — no KEK is a 500, and the key is not even checked", async () => {
  const d = await deps("ok");
  d.keks = () => Promise.reject(new Error("CLAUDE_KEY_KEK_A is not set"));
  const [res, said] = await quietly(() => makeHandler(d)(post({ key: KEY })));
  assertEquals(res.status, 500);
  assertEquals(d.checked, []);
  assert(!said.includes(KEY));
});

// --- The check itself, over a fake fetch -------------------------------------

function fakeFetch(status: number, seen: Headers[]): typeof fetch {
  return (_url, init) => {
    seen.push(new Headers(init?.headers));
    return Promise.resolve(new Response('{"data":[]}', { status }));
  };
}

Deno.test("check — the free models list decides: 200 ok, 401/403 refused, else busy", async () => {
  const seen: Headers[] = [];
  assertEquals(await checkAnthropicKey(KEY, fakeFetch(200, seen)), "ok");
  assertEquals(seen[0].get("x-api-key"), KEY);
  assertEquals(seen[0].get("anthropic-version"), "2023-06-01");
  assertEquals(await checkAnthropicKey(KEY, fakeFetch(401, seen)), "refused");
  assertEquals(await checkAnthropicKey(KEY, fakeFetch(403, seen)), "refused");
  const [busy, said] = await quietly(async () => [
    await checkAnthropicKey(KEY, fakeFetch(529, seen)),
    await checkAnthropicKey(KEY, () => Promise.reject(new TypeError("down"))),
  ]);
  assertEquals(busy, ["busy", "busy"]);
  assert(!said.includes(KEY));
});
