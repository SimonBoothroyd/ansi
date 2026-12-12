// The REST binding of migration 0063's key doors, over a fake fetch: which
// door each call reaches, as whom, with which arguments; and that a door's
// failure names the door and the status, never an argument.

import { assert, assertEquals, assertRejects } from "@std/assert";
import { KeyDoorError, restFamilyOf, restKeyDoors } from "./claude_key_rest.ts";
import { bearerFor, FAMILY, HOME } from "./claude_key_fake.ts";

interface Seen {
  url: string;
  method: string;
  headers: Headers;
  body: unknown;
}

function fakeFetch(
  answer: (url: string) => Response,
  seen: Seen[],
): typeof fetch {
  return (input, init) => {
    const url = String(input);
    seen.push({
      url,
      method: init?.method ?? "GET",
      headers: new Headers(init?.headers),
      body: init?.body ? JSON.parse(String(init.body)) : null,
    });
    return Promise.resolve(answer(url));
  };
}

const OPTS = {
  url: "https://project.supabase.test/",
  serviceKey: "service-role-key",
  anonKey: "anon-key",
};

Deno.test("rest doors — each door is an RPC as the service role", async () => {
  const seen: Seen[] = [];
  const doors = restKeyDoors({
    ...OPTS,
    fetchImpl: fakeFetch(
      (url) =>
        url.endsWith("claude_key_sealed")
          ? Response.json([{
            sealed: "v1:abc",
            kek_id: "k1",
            state: "no_credit",
            last4: "wxyz",
          }])
          : new Response(null, { status: 204 }),
      seen,
    ),
  });

  assertEquals(await doors.sealed(FAMILY), {
    sealed: "v1:abc",
    kekId: "k1",
    state: "no_credit",
    last4: "wxyz",
  });
  await doors.store(FAMILY, "v1:def", "k2", "wxyz");
  await doors.mark(FAMILY, "refused");
  await doors.clear(FAMILY);

  assertEquals(seen.map((s) => s.url.split("/rest/v1/")[1]), [
    "rpc/claude_key_sealed",
    "rpc/claude_key_store",
    "rpc/claude_key_mark",
    "rpc/claude_key_clear",
  ]);
  assert(seen.every((s) => s.method === "POST"));
  assert(
    seen.every((s) => s.url.startsWith("https://project.supabase.test/rest")),
  );
  assert(seen.every((s) => s.headers.get("apikey") === "service-role-key"));
  assertEquals(seen[1].body, {
    p_family: FAMILY,
    p_sealed: "v1:def",
    p_kek_id: "k2",
    p_last4: "wxyz",
  });
  assertEquals(seen[2].body, { p_family: FAMILY, p_state: "refused" });
});

Deno.test("rest doors — an unknown household reads as no row", async () => {
  const doors = restKeyDoors({
    ...OPTS,
    fetchImpl: fakeFetch(() => Response.json([]), []),
  });
  assertEquals(await doors.sealed(FAMILY), null);
});

Deno.test("rest doors — a failing door names itself and its status, never an argument", async () => {
  const doors = restKeyDoors({
    ...OPTS,
    fetchImpl: fakeFetch(
      () => new Response('{"message":"v1:secret-ciphertext"}', { status: 400 }),
      [],
    ),
  });
  const e = await assertRejects(
    () => doors.store(FAMILY, "v1:secret-ciphertext", "k1", "wxyz"),
    KeyDoorError,
  );
  assertEquals(e.message, "key door claude_key_store answered HTTP 400");
});

Deno.test("family — read as the caller, through RLS", async () => {
  const seen: Seen[] = [];
  const familyOf = restFamilyOf({
    ...OPTS,
    fetchImpl: fakeFetch(() => Response.json([{ cookbook_id: FAMILY }]), seen),
  });
  const req = new Request("https://fn.test", {
    headers: { Authorization: bearerFor(HOME) },
  });
  assertEquals(await familyOf(req, HOME), FAMILY);
  assertEquals(
    seen[0].url,
    `https://project.supabase.test/rest/v1/household?select=cookbook_id&id=eq.${HOME}`,
  );
  // The caller's own token, not the service role.
  assertEquals(seen[0].headers.get("Authorization"), bearerFor(HOME));
  assertEquals(seen[0].headers.get("apikey"), "anon-key");
});

Deno.test("family — a home RLS hides, a bad token or a non-uuid claim is nobody's", async () => {
  const empty = restFamilyOf({
    ...OPTS,
    fetchImpl: fakeFetch(() => Response.json([]), []),
  });
  const req = new Request("https://fn.test", {
    headers: { Authorization: bearerFor(HOME) },
  });
  assertEquals(await empty(req, HOME), null);

  const refused = restFamilyOf({
    ...OPTS,
    fetchImpl: fakeFetch(() => new Response("{}", { status: 401 }), []),
  });
  assertEquals(await refused(req, HOME), null);

  const seen: Seen[] = [];
  const never = restFamilyOf({
    ...OPTS,
    fetchImpl: fakeFetch(() => Response.json([{ cookbook_id: FAMILY }]), seen),
  });
  assertEquals(await never(req, "x&id=not.null"), null);
  assertEquals(await never(new Request("https://fn.test"), HOME), null);
  assertEquals(seen, [], "neither reaches the database");
});
