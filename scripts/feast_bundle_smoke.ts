// Runs the compiled feast bundle the way `feast-plan` does — a classic
// script evaluated into a Deno isolate — over the parity corpus, and fails
// on any answer that differs from the Dart VM's.
//
//   deno run --allow-read scripts/feast_bundle_smoke.ts <bundle.js> <corpus.jsonl>

const [bundlePath, corpusPath] = Deno.args;
if (!bundlePath || !corpusPath) {
  throw new Error("usage: feast_bundle_smoke.ts <bundle.js> <corpus.jsonl>");
}

const source = await Deno.readTextFile(bundlePath);
// Indirect eval: the bundle is a classic script and sets globals.
(0, eval)(source);
const g = globalThis as Record<string, unknown>;
const fns: Record<string, string> = {
  check: "ansiFeastCheck",
  problems: "ansiFeastBreakdownProblems",
  key: "ansiFeastBreakdownKey",
  draft: "ansiFeastDraft",
  begin: "ansiFeastBegin",
};
for (const name of Object.values(fns)) {
  if (typeof g[name] !== "function") {
    throw new Error(`the bundle did not export ${name}`);
  }
}

const lines = (await Deno.readTextFile(corpusPath)).trim().split("\n");
const tally: Record<string, number> = {};
const diffs: string[] = [];
for (const line of lines) {
  const c = JSON.parse(line) as { fn: string; input: string; expected: string };
  const run = g[fns[c.fn]] as (input: string) => string;
  let got: string;
  try {
    got = run(c.input);
  } catch (e) {
    got = `threw ${(e as Error).name}`;
  }
  tally[c.fn] = (tally[c.fn] ?? 0) + 1;
  if (got !== c.expected) {
    diffs.push(`${c.fn}(${c.input.slice(0, 120)})\n  vm: ${c.expected}\n  js: ${got}`);
  }
}
if (diffs.length > 0) {
  throw new Error(
    `the bundle answered ${diffs.length} of ${lines.length} differently:\n` +
      diffs.slice(0, 5).join("\n"),
  );
}
console.log(
  `  ✓ feast bundle answers as the VM on ${lines.length} inputs ` +
    `(${JSON.stringify(tally)}; ${Math.round(source.length / 1024)} KB)`,
);
