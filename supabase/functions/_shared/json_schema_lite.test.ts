// The schema check the feast tests and the eval lean on: each keyword it
// reads, passing and failing.

import { assertEquals } from "@std/assert";
import { schemaProblems } from "./json_schema_lite.ts";

const SCHEMA = {
  type: "object",
  properties: {
    name: { type: "string" },
    kind: { type: "string", enum: ["a", "b"] },
    n: { type: "integer" },
    tags: { type: "array", items: { type: "string" } },
    refs: { type: "array", items: { type: "string" }, minItems: 1 },
    maybe: { anyOf: [{ type: "boolean" }, { type: "null" }] },
  },
  required: ["name", "kind"],
  additionalProperties: false,
};

Deno.test("a value that keeps the schema has no problems", () => {
  assertEquals(
    schemaProblems(SCHEMA, {
      name: "x",
      kind: "a",
      n: 3,
      tags: ["t"],
      refs: ["r"],
      maybe: null,
    }),
    [],
  );
  assertEquals(
    schemaProblems(SCHEMA, { name: "x", kind: "b", maybe: true }),
    [],
  );
});

Deno.test("each keyword names the path it fails at", () => {
  assertEquals(schemaProblems(SCHEMA, []), ["$: expected object"]);
  assertEquals(schemaProblems(SCHEMA, { kind: "a" }), ["$.name: required"]);
  assertEquals(schemaProblems(SCHEMA, { name: "x", kind: "c" }), [
    '$.kind: expected one of ["a","b"]',
  ]);
  assertEquals(schemaProblems(SCHEMA, { name: "x", kind: "a", n: 1.5 }), [
    "$.n: expected integer",
  ]);
  assertEquals(schemaProblems(SCHEMA, { name: "x", kind: "a", tags: [1] }), [
    "$.tags[0]: expected string",
  ]);
  assertEquals(schemaProblems(SCHEMA, { name: "x", kind: "a", maybe: 0 }), [
    "$.maybe: expected boolean",
  ]);
  assertEquals(schemaProblems(SCHEMA, { name: "x", kind: "a", refs: [] }), [
    "$.refs: expected 1 or more items",
  ]);
  assertEquals(schemaProblems(SCHEMA, { name: "x", kind: "a", extra: 1 }), [
    "$.extra: not allowed",
  ]);
});
