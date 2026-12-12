// THE GUARANTEE (plan 0068): no Anthropic key, no `x-api-key` or caller's
// `Authorization` header, no sealed value and no KEK reaches a log line or an
// error body, in any function.
//
// Two halves. This file is the source half: every log call, every error body
// and every error message in every function is read, and none may name a
// value that holds a secret. `claude_doors.test.ts` is the runtime half: each
// Claude door runs every failure with sentinel secrets and the console
// captured, and none may appear. A new log line that prints `apiKey`, or a
// response that echoes a header, fails here before it ships.

import { assert } from "@std/assert";

const ROOT = new URL("../", import.meta.url);

/** Generated bundles, not ours to read (deno.json excludes them too). */
const SKIP = new Set([
  "share-recipe/share_page.js",
  "share-recipe/share_page_source.ts",
]);

/**
 * What a log line, an error body or an error message may not name: the
 * variables and fields that hold a key, a header, a ciphertext or a KEK.
 */
const SECRET_NAMES: [RegExp, string][] = [
  [/apiKey|api_key/i, "an API key"],
  [/x-api-key/i, "the Anthropic auth header"],
  [/authorization/i, "the caller's auth header"],
  [/\bheaders\b/, "a request's headers"],
  [/\bsealed\b|\bresealed\b/, "a sealed key"],
  [/\bplain\b|decrypted/i, "a decrypted key"],
  [/operatorKey/, "the server's key"],
  [/\bkeks?\b(?!_)|kekSecret|\.key\b/, "a KEK"],
  [/serviceKey|anonKey|SERVICE_ROLE_KEY|ANON_KEY/, "a project key"],
  [/\btoken\b/, "the caller's token"],
];

/**
 * The two ways a sink may touch a key, removed before the check: its last
 * four (what the app shows), and `blank(…, apiKey)` (what strips it out).
 */
const SAFE_USES: RegExp[] = [/last4\([A-Za-z.]+\)/g, /blank\([^()]*\)/g];

/** The calls whose arguments reach a log, an error body or an error. */
const SINKS: [RegExp, string][] = [
  [/console\.(?:log|error|warn|info|debug)\(/g, "log line"],
  [/jsonResponse\(/g, "response body"],
  [/send\("error",/g, "error frame"],
  [/new [A-Za-z]*Error\(/g, "error message"],
];

async function* sources(dir: URL, prefix = ""): AsyncGenerator<string> {
  for await (const entry of Deno.readDir(dir)) {
    const path = `${prefix}${entry.name}`;
    if (entry.isDirectory) {
      yield* sources(new URL(`${entry.name}/`, dir), `${path}/`);
    } else if (
      entry.isFile && /\.(ts|js)$/.test(entry.name) &&
      !entry.name.endsWith(".test.ts") && !SKIP.has(path)
    ) {
      yield path;
    }
  }
}

/** The text between a call's opening paren and its matching close. */
function argsAt(src: string, open: number): string {
  let depth = 0;
  for (let i = open; i < src.length; i++) {
    const c = src[i];
    if (c === "(") depth++;
    else if (c === ")" && --depth === 0) return src.slice(open + 1, i);
  }
  return src.slice(open + 1);
}

/**
 * The parts of an argument list that are code, not wording: template
 * interpolations and everything outside string literals. A sentence may say
 * "the key"; an expression may not read one.
 */
function codeOf(args: string): string {
  const out: string[] = [];
  let i = 0;
  while (i < args.length) {
    const c = args[i];
    if (c === '"' || c === "'") {
      const end = args.indexOf(c, i + 1);
      i = end === -1 ? args.length : end + 1;
    } else if (c === "`") {
      i++;
      while (i < args.length && args[i] !== "`") {
        if (args[i] === "$" && args[i + 1] === "{") {
          let depth = 1;
          const start = i + 2;
          i = start;
          while (i < args.length && depth > 0) {
            if (args[i] === "{") depth++;
            else if (args[i] === "}") depth--;
            i++;
          }
          out.push(args.slice(start, i - 1));
        } else {
          i++;
        }
      }
      i++;
    } else {
      out.push(c);
      i++;
    }
  }
  return out.join("");
}

Deno.test("no secret — no log line, error body or error message reads a secret", async () => {
  const found: string[] = [];
  let sinks = 0;
  for await (const path of sources(ROOT)) {
    const src = await Deno.readTextFile(new URL(path, ROOT));
    for (const [sink, what] of SINKS) {
      for (const m of src.matchAll(sink)) {
        sinks++;
        let code = codeOf(argsAt(src, m.index! + m[0].length - 1));
        for (const safe of SAFE_USES) code = code.replace(safe, "");
        for (const [name, secret] of SECRET_NAMES) {
          if (name.test(code)) {
            const line = src.slice(0, m.index).split("\n").length;
            found.push(`${path}:${line}: a ${what} reads ${secret}`);
          }
        }
      }
    }
  }
  assert(sinks > 50, `the scan found only ${sinks} sinks — is it reading?`);
  assert(found.length === 0, found.join("\n"));
});

Deno.test("no secret — the scanner sees a secret when one is there", () => {
  const leaks = [
    "console.error(`bad: ${apiKey}`)",
    'console.log("headers", req.headers)',
    "jsonResponse(500, { error: e.message, sealed })",
    "new Error(`could not open ${row.sealed}`)",
    'console.error("caller", token)',
  ];
  for (const leak of leaks) {
    const open = leak.indexOf("(");
    const code = codeOf(argsAt(leak, open));
    assert(
      SECRET_NAMES.some(([name]) => name.test(code)),
      `the scanner missed: ${leak}`,
    );
  }
  // And wording is not code: a sentence may name the thing it never prints.
  const fine = "console.error(`${fn}: no KEK opens its Claude key (sealed)`)";
  const code = codeOf(argsAt(fine, fine.indexOf("(")));
  assert(!SECRET_NAMES.some(([name]) => name.test(code)), code);
});

Deno.test("no secret — the Anthropic key is only ever a header's value", async () => {
  // Every adapter and the key check put the key in `x-api-key` and nowhere
  // else: never in a URL, never in a body.
  for await (const path of sources(ROOT)) {
    const src = await Deno.readTextFile(new URL(path, ROOT));
    for (const m of src.matchAll(/apiKey\b/g)) {
      const lineStart = src.lastIndexOf("\n", m.index!) + 1;
      const line = src.slice(lineStart, src.indexOf("\n", m.index!));
      assert(
        !/url|body:|JSON\.stringify|searchParams|\?key=/.test(line),
        `${path}: ${line.trim()}`,
      );
    }
  }
});
