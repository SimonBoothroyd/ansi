// The door: only the database's secret gets a step, and the answer goes
// back before the step runs.

import { assertEquals } from "@std/assert";
import { makeHandler, sameSecret, SECRET_HEADER } from "./index.ts";
import type { FeastPlanDeps } from "./step.ts";

const RUN = "6f0b7c1e-2f4a-4d8e-9b1a-0c2d3e4f5a6b";

function door(secret: string | null = "s3cret") {
  const started: Promise<unknown>[] = [];
  let claimed: string[] = [];
  const deps = {
    store: {
      claim: (id: string) => {
        claimed = [...claimed, id];
        return Promise.resolve(null);
      },
    },
    newId: () => "lease",
  } as unknown as FeastPlanDeps;
  const handle = makeHandler({
    secret,
    deps: () => deps,
    waitUntil: (p) => started.push(p),
  });
  return { handle, started, claimed: () => claimed };
}

const post = (body: unknown, secret?: string) =>
  new Request("http://x/feast-plan", {
    method: "POST",
    headers: secret ? { [SECRET_HEADER]: secret } : {},
    body: JSON.stringify(body),
  });

Deno.test("no secret, or the wrong one, is turned away untouched", async () => {
  const d = door();
  assertEquals((await d.handle(post({ run_id: RUN }))).status, 401);
  assertEquals((await d.handle(post({ run_id: RUN }, "nope"))).status, 401);
  assertEquals(d.started.length, 0);
  // A server with no secret set opens to nobody.
  const open = door(null);
  assertEquals((await open.handle(post({ run_id: RUN }, ""))).status, 401);
});

Deno.test("the database's kick is answered at once, and the step runs after", async () => {
  const d = door();
  const res = await d.handle(post({ run_id: RUN }, "s3cret"));
  assertEquals(res.status, 202);
  assertEquals(await res.json(), { run_id: RUN });
  assertEquals(d.started.length, 1);
  await Promise.all(d.started);
  assertEquals(d.claimed(), [RUN]);
});

Deno.test("a body that names no run is refused", async () => {
  const d = door();
  assertEquals((await d.handle(post({ run_id: "x" }, "s3cret"))).status, 400);
  assertEquals((await d.handle(post([], "s3cret"))).status, 400);
  const get = await d.handle(new Request("http://x", { method: "GET" }));
  assertEquals(get.status, 405);
});

Deno.test("secrets compare whole", () => {
  assertEquals(sameSecret("abc", "abc"), true);
  assertEquals(sameSecret("abc", "abd"), false);
  assertEquals(sameSecret("abc", "abcd"), false);
});

Deno.test("no door awaits its live.ts at the top level, which never boots", async () => {
  // live.ts imports back from index.ts, so a top-level `await import` of it
  // deadlocks module evaluation: the worker fails every request.
  const root = new URL("../", import.meta.url);
  const stuck: string[] = [];
  for await (const dir of Deno.readDir(root)) {
    if (!dir.isDirectory) continue;
    let text: string;
    try {
      text = await Deno.readTextFile(new URL(`${dir.name}/index.ts`, root));
    } catch {
      continue;
    }
    if (/await\s+import\(\s*["']\.\/live\.ts["']\s*\)/.test(text)) {
      stuck.push(dir.name);
    }
  }
  assertEquals(stuck, []);
});
