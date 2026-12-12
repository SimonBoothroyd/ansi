// The caller gate every Claude door and `set-claude-key` share: who the
// verified token names. Who pays is the household's key (`claude_door.ts`).

import { assert, assertEquals } from "@std/assert";
import { type Caller, readCaller } from "./auth.ts";

// A token in the shape the gateway hands us: three base64url segments. Only the
// payload is read here (the gateway has already verified the signature), so the
// header/signature are filler.
function bearer(claims: Record<string, unknown>): string {
  const seg = (o: unknown) =>
    btoa(JSON.stringify(o)).replace(/\+/g, "-").replace(/\//g, "_").replace(
      /=+$/,
      "",
    );
  return `${seg({ alg: "ES256", typ: "JWT" })}.${seg(claims)}.sig`;
}

const request = (auth?: string) =>
  new Request("https://fn.test", {
    method: "POST",
    headers: auth ? { Authorization: auth } : {},
  });

const HH = "11111111-2222-3333-4444-555555555555";

Deno.test("readCaller — an onboarded caller passes with their home and id", () => {
  const r = readCaller(
    request(`Bearer ${bearer({ sub: "u-1", household_id: HH })}`),
  );
  assert(!("error" in r));
  assertEquals(r as Caller, { userId: "u-1", householdId: HH });
});

Deno.test("readCaller — a token with no household claim is 403 (not onboarded)", () => {
  for (const claims of [{ sub: "u" }, { household_id: 42 }, {}]) {
    const r = readCaller(request(`Bearer ${bearer(claims)}`));
    assert("error" in r, `expected a failure for ${JSON.stringify(claims)}`);
    assertEquals(r.status, 403);
    assert(r.error.includes("onboarding"));
  }
});

Deno.test("readCaller — a missing or malformed token is 401", () => {
  const cases: [string, string | undefined][] = [
    ["no header", undefined],
    ["empty bearer", "Bearer "],
    ["wrong scheme", `Basic ${bearer({ household_id: HH })}`],
    ["not three segments", "Bearer aaa.bbb"],
    ["undecodable payload", "Bearer aaa.!!!!.ccc"],
    ["payload is not an object", `Bearer aaa.${btoa('"nope"')}.ccc`],
  ];
  for (const [label, header] of cases) {
    const r = readCaller(request(header));
    assert("error" in r, `expected a failure: ${label}`);
    assertEquals(r.status, 401, label);
  }
});
