// The bundle as `feast-plan` loads it (an import, not an eval) answers as
// the Dart VM did over the committed corpus: the wrapper reads each answer
// the way the step relies on.

import { assert, assertEquals, assertThrows } from "@std/assert";
import {
  bundledFeastDomain,
  bundledFeastDraft,
  FeastUnreadable,
} from "./domain.ts";

const lines = Deno.readTextFileSync(
  new URL("./testdata/parity.jsonl", import.meta.url),
).trim().split("\n").map((l) =>
  JSON.parse(l) as { fn: string; input: string; expected: string }
);

Deno.test("the checker's answers are the VM's", () => {
  const checks = lines.filter((l) => l.fn === "check");
  assert(checks.length > 20);
  for (const c of checks) {
    const input = JSON.parse(c.input);
    if (!input || typeof input !== "object" || Array.isArray(input)) continue;
    const got = bundledFeastDomain.check(input.setup, input.plan);
    assertEquals(got.text, c.expected);
  }
});

Deno.test("a breakdown's problems, its key, the draft and the setup are the VM's", () => {
  for (const c of lines) {
    const input = JSON.parse(c.input);
    const expected = JSON.parse(c.expected);
    const read = () => {
      switch (c.fn) {
        case "problems":
          return {
            problems: bundledFeastDomain.problems(
              input.breakdown,
              input.payload,
            ),
          };
        case "key":
          return { key: bundledFeastDomain.key(input) };
        case "draft":
          return bundledFeastDraft(input.setup, input.breakdowns);
        case "begin":
          return bundledFeastDomain.begin(
            input.inputs,
            input.payloads,
            input.breakdowns,
          );
        default:
          return null;
      }
    };
    if (c.fn === "check") continue;
    if ("error" in expected) {
      assertThrows(read, FeastUnreadable, expected.error);
    } else {
      assertEquals(read(), expected);
    }
  }
});
