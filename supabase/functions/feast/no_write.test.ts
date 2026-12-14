// THE GUARANTEE: this door issues no SQL at all. The household's recipes reach
// the model only as the app sent them, the cook's answers and the checker's
// verdicts only as tool results, and nothing the model says is written
// anywhere by this function: the breakdown cache and the saved plan are the
// app's.
//
// As at `read-label`, there is no database seam to spy on, so the guard is the
// stronger, simpler one: no file the function owns may name a statement, a
// driver or the connection string.

import { assert } from "@std/assert";

/** Every module the feast door owns, listed rather than crawled. */
const OWNED = [
  "feast/index.ts",
  "feast/live.ts",
  "_shared/feast_types.ts",
  "_shared/prompts/feast.ts",
  "_shared/adapters/claude_feast.ts",
];

/** A statement verb, the driver, and the connection string it would need. */
const FORBIDDEN = [
  "insert into",
  "update ",
  "delete from",
  "merge into",
  "select ",
  'from "postgres"',
  "supabase_db_url",
];

Deno.test("no write — nothing this function owns can reach the database", async () => {
  for (const path of OWNED) {
    const src = await Deno.readTextFile(new URL(`../${path}`, import.meta.url));
    const lower = src.toLowerCase();
    for (const needle of FORBIDDEN) {
      assert(
        !lower.includes(needle),
        `${path} contains "${needle}" — this door must issue no SQL`,
      );
    }
  }
});

Deno.test("no write — every module in the folder is covered by the guard", async () => {
  const dir = new URL("./", import.meta.url);
  for await (const entry of Deno.readDir(dir)) {
    if (!entry.isFile || !entry.name.endsWith(".ts")) continue;
    if (entry.name.endsWith(".test.ts")) continue;
    assert(
      OWNED.includes(`feast/${entry.name}`),
      `feast/${entry.name} is not covered by the no-write guard`,
    );
  }
});
