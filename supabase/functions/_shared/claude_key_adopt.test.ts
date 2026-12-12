// ONE RELEASE ONLY: deleted with `claude_key_adopt.ts` by the writer release.
//
// The server's key moves into an allowlisted household that has no key of its
// own, sealed exactly as `set-claude-key` seals, at its first Claude call; and
// into no other household.

import { assert, assertEquals } from "@std/assert";
import { isClosed, openClaudeDoor } from "./claude_door.ts";
import { last4, openKey, sealKey } from "./claude_key.ts";
import {
  allowedHouseholds,
  ALLOWLIST_ENV,
  OPERATOR_KEY_ENV,
} from "./claude_key_adopt.ts";
import {
  bearerFor,
  FakeDoors,
  fakeWiring,
  FAMILY,
  HOME,
  kek,
} from "./claude_key_fake.ts";
import { readCaller } from "./auth.ts";

const SERVER_KEY = "sk-ant-api03-the-operators-key-000000-s3rv";
const OWN_KEY = "sk-ant-api03-the-households-own-key-000-0wn1";

async function knock(doors: FakeDoors, env: Record<string, string>) {
  const keks = { current: await kek("k1", 1), previous: null };
  const r = new Request("https://fn.test", {
    method: "POST",
    headers: { Authorization: bearerFor(HOME) },
  });
  const caller = readCaller(r);
  assert(!("error" in caller));
  const said: string[] = [];
  const before = console.log;
  console.log = (...a: unknown[]) => said.push(a.join(" "));
  try {
    const door = await openClaudeDoor(
      r,
      caller,
      fakeWiring(doors, keks, env),
      "t",
    );
    return { door, keks, said };
  } finally {
    console.log = before;
  }
}

Deno.test("adoption — an allowlisted household with no key adopts the server's key", async () => {
  const doors = new FakeDoors();
  const { door, keks, said } = await knock(doors, {
    [OPERATOR_KEY_ENV]: SERVER_KEY,
    [ALLOWLIST_ENV]:
      `00000000-0000-4000-8000-000000000000, ${HOME.toUpperCase()}`,
  });
  assert(!isClosed(door));
  assertEquals(door.apiKey, SERVER_KEY);

  // Stored as set-claude-key stores: sealed under the current KEK, with the
  // household as additional data, and its last four.
  const row = doors.row();
  assertEquals(row.state, "set");
  assertEquals(row.kekId, "k1");
  assertEquals(row.last4, last4(SERVER_KEY));
  assertEquals(await openKey(row.sealed!, FAMILY, keks.current), SERVER_KEY);
  assertEquals(said.length, 1);
  assert(said[0].includes("adopted") && !said[0].includes(SERVER_KEY));

  // The next call finds it as the household's own: no second store.
  doors.calls.length = 0;
  await knock(doors, { [OPERATOR_KEY_ENV]: SERVER_KEY, [ALLOWLIST_ENV]: HOME });
  assertEquals(doors.calls, ["sealed"]);
});

Deno.test("adoption — the household's id on the allowlist counts as well as its home's", async () => {
  const doors = new FakeDoors();
  const { door } = await knock(doors, {
    [OPERATOR_KEY_ENV]: SERVER_KEY,
    [ALLOWLIST_ENV]: FAMILY,
  });
  assert(!isClosed(door));
});

Deno.test("adoption — an allowlisted household with its own key keeps it", async () => {
  const k1 = await kek("k1", 1);
  const doors = new FakeDoors();
  await doors.store(FAMILY, await sealKey(OWN_KEY, FAMILY, k1), "k1", "0wn1");
  doors.calls.length = 0;
  const { door } = await knock(doors, {
    [OPERATOR_KEY_ENV]: SERVER_KEY,
    [ALLOWLIST_ENV]: HOME,
  });
  assert(!isClosed(door));
  assertEquals(door.apiKey, OWN_KEY);
  assertEquals(doors.calls, ["sealed"]);
});

Deno.test("adoption — an allowlisted household whose key is refused does not adopt", async () => {
  const k1 = await kek("k1", 1);
  const doors = new FakeDoors();
  await doors.store(FAMILY, await sealKey(OWN_KEY, FAMILY, k1), "k1", "0wn1");
  doors.row().state = "refused";
  const { door } = await knock(doors, {
    [OPERATOR_KEY_ENV]: SERVER_KEY,
    [ALLOWLIST_ENV]: HOME,
  });
  assert(!isClosed(door));
  assertEquals(door.apiKey, OWN_KEY);
});

Deno.test("adoption — a household not on the allowlist gets no_key", async () => {
  const envs: Record<string, string>[] = [
    {
      [OPERATOR_KEY_ENV]: SERVER_KEY,
      [ALLOWLIST_ENV]: "00000000-0000-4000-8000-000000000000",
    },
    // Unset no longer means "everyone": adoption names a household.
    { [OPERATOR_KEY_ENV]: SERVER_KEY },
    { [OPERATOR_KEY_ENV]: SERVER_KEY, [ALLOWLIST_ENV]: "  " },
    // The server's key is gone: step 2 is over.
    { [ALLOWLIST_ENV]: HOME },
  ];
  for (const env of envs) {
    const doors = new FakeDoors();
    const { door } = await knock(doors, env);
    assert(isClosed(door), JSON.stringify(Object.keys(env)));
    assertEquals(door.body.code, "no_key");
    assertEquals(doors.row().state, "none");
    assertEquals(doors.calls.filter((c) => c.startsWith("store")), []);
  }
});

Deno.test("adoption — the allowlist parses case- and space-blind", () => {
  const set = allowedHouseholds((n) =>
    n === ALLOWLIST_ENV ? ` ${HOME.toUpperCase()} ,, x ` : undefined
  );
  assertEquals([...set], [HOME, "x"]);
  assertEquals(allowedHouseholds(() => undefined).size, 0);
});
