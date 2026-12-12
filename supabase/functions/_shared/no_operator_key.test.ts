// THE RULE (plan 0068): a Claude door calls Claude with the household's own
// key and nothing else. There is no server key to fall back on and no
// allowlist that gates a door, so no function names either variable.
//
// The one exception is the eval runners' factory, `adapters/mod.ts`, which
// reads the runner's own key; no function imports it, and the second test
// holds that.

import { assert } from "@std/assert";

const ROOT = new URL("../", import.meta.url);

/** The variables of the retired server key and its allowlist. */
const RETIRED = ["ANTHROPIC_API_KEY", "IMPORT_ALLOWED_HOUSEHOLDS"];

/** The eval runners' factory: imported by `evals/`, never by a function. */
const EVAL_FACTORY = "_shared/adapters/mod.ts";

async function* sources(dir: URL, prefix = ""): AsyncGenerator<string> {
  for await (const entry of Deno.readDir(dir)) {
    const path = `${prefix}${entry.name}`;
    if (entry.isDirectory) {
      yield* sources(new URL(`${entry.name}/`, dir), `${path}/`);
    } else if (
      entry.isFile && /\.(ts|js)$/.test(entry.name) &&
      !entry.name.endsWith(".test.ts")
    ) {
      yield path;
    }
  }
}

Deno.test("no operator key — no function reads the server's key or the allowlist", async () => {
  const found: string[] = [];
  let read = 0;
  for await (const path of sources(ROOT)) {
    if (path === EVAL_FACTORY) continue;
    read++;
    const src = await Deno.readTextFile(new URL(path, ROOT));
    for (const name of RETIRED) {
      if (src.includes(name)) found.push(`${path} names ${name}`);
    }
  }
  assert(read > 50, `the scan read only ${read} files — is it reading?`);
  assert(found.length === 0, found.join("\n"));
});

Deno.test("no operator key — no function imports the eval runners' factory", async () => {
  const found: string[] = [];
  for await (const path of sources(ROOT)) {
    const src = await Deno.readTextFile(new URL(path, ROOT));
    if (/from\s+"[^"]*adapters\/mod\.ts"/.test(src)) found.push(path);
    if (
      path.startsWith("_shared/adapters/") && /from\s+"\.\/mod\.ts"/.test(src)
    ) {
      found.push(path);
    }
  }
  assert(found.length === 0, `imports ${EVAL_FACTORY}:\n${found.join("\n")}`);
});
