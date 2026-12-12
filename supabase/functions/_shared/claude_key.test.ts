// Sealing a household's Claude key: the round trip, the locks that refuse
// (another KEK, another household), the two slots and the re-seal on use, and
// the key no slot opens.

import {
  assert,
  assertEquals,
  assertNotEquals,
  assertRejects,
} from "@std/assert";
import {
  KEK_A_ENV,
  KEK_B_ENV,
  KekConfigError,
  keksFromEnv,
  last4,
  openFamilyKey,
  openKey,
  parseKek,
  sealKey,
} from "./claude_key.ts";
import {
  FakeDoors,
  FAMILY,
  kek,
  kekSecret,
  OTHER_FAMILY,
} from "./claude_key_fake.ts";

const KEY = "sk-ant-api03-test-key-0123456789-abcd";

/** Runs `fn` with console.error silenced, returning what it said. */
async function quietly<T>(fn: () => Promise<T>): Promise<[T, string[]]> {
  const said: string[] = [];
  const before = console.error;
  console.error = (...a: unknown[]) => said.push(a.join(" "));
  try {
    return [await fn(), said];
  } finally {
    console.error = before;
  }
}

Deno.test("seal — a sealed key opens again under the same KEK and household", async () => {
  const k1 = await kek("k1", 7);
  const sealed = await sealKey(KEY, FAMILY, k1);
  assert(sealed.startsWith("v1:"));
  assert(!sealed.includes(KEY), "the ciphertext must not carry the key");
  assertEquals(await openKey(sealed, FAMILY, k1), KEY);
  assertEquals(last4(KEY), "abcd");
});

Deno.test("seal — every seal draws a fresh IV", async () => {
  const k1 = await kek("k1", 7);
  assertNotEquals(
    await sealKey(KEY, FAMILY, k1),
    await sealKey(KEY, FAMILY, k1),
  );
});

Deno.test("seal — the wrong KEK opens nothing", async () => {
  const sealed = await sealKey(KEY, FAMILY, await kek("k1", 7));
  assertEquals(await openKey(sealed, FAMILY, await kek("k1", 8)), null);
});

Deno.test("seal — another household's id is wrong additional data", async () => {
  const k1 = await kek("k1", 7);
  const sealed = await sealKey(KEY, FAMILY, k1);
  assertEquals(await openKey(sealed, OTHER_FAMILY, k1), null);
});

Deno.test("seal — a damaged or foreign value opens nothing and never throws", async () => {
  const k1 = await kek("k1", 7);
  const sealed = await sealKey(KEY, FAMILY, k1);
  const flipped = sealed.slice(0, -4) +
    (sealed.endsWith("AAAA") ? "BBBB" : "AAAA");
  for (const bad of [flipped, "v1:!!!", "v1:", "v2:" + sealed.slice(3), ""]) {
    assertEquals(await openKey(bad, FAMILY, k1), null, bad);
  }
});

Deno.test("KEK — the secret's shape is checked, and the error never repeats it", async () => {
  const good = kekSecret("k1", 9);
  assertEquals((await parseKek(KEK_A_ENV, good)).id, "k1");
  const short = `k1:${btoa("too short")}`;
  for (
    const raw of [
      "",
      "nocolon",
      ":abc",
      "dev:" + good.slice(3),
      "k0" + good.slice(2),
      short,
    ]
  ) {
    const e = await assertRejects(
      () => parseKek(KEK_A_ENV, raw),
      KekConfigError,
    );
    assert(e.message.startsWith(KEK_A_ENV));
    if (raw.length > 4) assert(!e.message.includes(raw.slice(3)));
  }
});

Deno.test("KEK — either slot may hold the current KEK: the higher id seals", async () => {
  const env = (vars: Record<string, string>) => (n: string) => vars[n];
  await assertRejects(() => keksFromEnv(env({})), KekConfigError, "not set");

  const one = await keksFromEnv(env({ [KEK_A_ENV]: kekSecret("k1", 1) }));
  assertEquals(one.current.id, "k1");
  assertEquals(one.previous, null);

  // A rotation writes k2 into the slot that does not seal; nothing is read
  // back or moved.
  const rotating = await keksFromEnv(env({
    [KEK_A_ENV]: kekSecret("k1", 1),
    [KEK_B_ENV]: kekSecret("k2", 2),
  }));
  assertEquals([rotating.current.id, rotating.previous?.id], ["k2", "k1"]);

  // k1 retired, then the next rotation writes k3 into the slot that does not
  // seal: A, which is free.
  const after = await keksFromEnv(
    env({ [KEK_B_ENV]: kekSecret("k2", 2) }),
  );
  assertEquals([after.current.id, after.previous], ["k2", null]);
  const next = await keksFromEnv(env({
    [KEK_A_ENV]: kekSecret("k3", 3),
    [KEK_B_ENV]: kekSecret("k2", 2),
  }));
  assertEquals([next.current.id, next.previous?.id], ["k3", "k2"]);
  // Ordered by number, not by spelling: k10 is newer than k9.
  const tens = await keksFromEnv(env({
    [KEK_A_ENV]: kekSecret("k9", 9),
    [KEK_B_ENV]: kekSecret("k10", 10),
  }));
  assertEquals(tens.current.id, "k10");

  await assertRejects(
    () =>
      keksFromEnv(env({
        [KEK_A_ENV]: kekSecret("k1", 2),
        [KEK_B_ENV]: kekSecret("k1", 1),
      })),
    KekConfigError,
    "same id",
  );
});

Deno.test("open — a key under the current KEK opens, and nothing is written", async () => {
  const k1 = await kek("k1", 1);
  const doors = new FakeDoors();
  await doors.store(FAMILY, await sealKey(KEY, FAMILY, k1), "k1", last4(KEY));
  doors.calls.length = 0;
  const opened = await openFamilyKey(FAMILY, doors, {
    current: k1,
    previous: null,
  }, "test");
  assertEquals(opened, { kind: "key", apiKey: KEY, state: "set" });
  assertEquals(doors.calls, ["sealed"]);
});

Deno.test("rotation — a key under the previous KEK opens and is re-sealed under the current", async () => {
  const k1 = await kek("k1", 1);
  const k2 = await kek("k2", 2);
  const doors = new FakeDoors();
  await doors.store(FAMILY, await sealKey(KEY, FAMILY, k1), "k1", last4(KEY));
  doors.row().state = "no_credit";
  const before = doors.row().sealed;

  const opened = await openFamilyKey(FAMILY, doors, {
    current: k2,
    previous: k1,
  }, "test");
  assertEquals(opened.kind, "key");
  assertEquals(opened.kind === "key" && opened.apiKey, KEY);
  // The state it was opened in travels on, so the call can clear it.
  assertEquals(opened.kind === "key" && opened.state, "no_credit");

  const row = doors.row();
  assertEquals(row.kekId, "k2");
  assertNotEquals(row.sealed, before);
  assertEquals(await openKey(row.sealed!, FAMILY, k2), KEY);
  assertEquals(await openKey(row.sealed!, FAMILY, k1), null);
  assertEquals(row.last4, "abcd");
});

Deno.test("rotation — a re-seal that fails is logged and the call goes on", async () => {
  const k1 = await kek("k1", 1);
  const k2 = await kek("k2", 2);
  const doors = new FakeDoors();
  const sealed = await sealKey(KEY, FAMILY, k1);
  await doors.store(FAMILY, sealed, "k1", last4(KEY));
  doors.failStore = true;
  const [opened, said] = await quietly(() =>
    openFamilyKey(FAMILY, doors, { current: k2, previous: k1 }, "test")
  );
  assertEquals(opened.kind, "key");
  assertEquals(said.length, 1);
  assert(said[0].includes("re-seal"));
  assert(!said[0].includes(KEY) && !said[0].includes(sealed));
});

Deno.test("lost KEK — a key no slot opens is marked unreadable", async () => {
  const retired = await kek("k1", 9);
  const k2 = await kek("k2", 2);
  const doors = new FakeDoors();
  const sealed = await sealKey(KEY, FAMILY, retired);
  await doors.store(FAMILY, sealed, "k1", last4(KEY));
  const [opened, said] = await quietly(() =>
    openFamilyKey(FAMILY, doors, { current: k2, previous: null }, "test")
  );
  assertEquals(opened, { kind: "unreadable" });
  assertEquals(doors.row().state, "unreadable");
  assert(!said.join("\n").includes(sealed));

  // Asked again, it stays unreadable without a second write.
  doors.calls.length = 0;
  await quietly(() =>
    openFamilyKey(FAMILY, doors, { current: k2, previous: null }, "test")
  );
  assertEquals(doors.calls, ["sealed"]);
});

Deno.test("lost KEK — a KEK id that names the slot but the wrong bytes is unreadable too", async () => {
  const doors = new FakeDoors();
  await doors.store(
    FAMILY,
    await sealKey(KEY, FAMILY, await kek("k1", 1)),
    "k1",
    "abcd",
  );
  // Same id, other bytes: the secret was replaced rather than rotated.
  const replaced = { current: await kek("k1", 5), previous: null };
  const [opened] = await quietly(() =>
    openFamilyKey(FAMILY, doors, replaced, "test")
  );
  assertEquals(opened, { kind: "unreadable" });
});

Deno.test("open — no key, an unknown household, and an unreadable one with no ciphertext", async () => {
  const keks = { current: await kek("k1", 1), previous: null };
  const doors = new FakeDoors();
  assertEquals(await openFamilyKey(FAMILY, doors, keks, "t"), { kind: "none" });
  assertEquals(await openFamilyKey(OTHER_FAMILY, doors, keks, "t"), {
    kind: "none",
  });
  doors.row().state = "unreadable";
  assertEquals(await openFamilyKey(FAMILY, doors, keks, "t"), {
    kind: "unreadable",
  });
});
