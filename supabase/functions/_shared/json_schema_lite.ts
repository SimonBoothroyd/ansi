// A JSON Schema check for the subset the prompt schemas use: `type` (one
// name), `enum`, `properties`, `required`, `additionalProperties: false`,
// `items`, `minItems` and `anyOf`. Nothing else is read, so a schema that leans on any
// other keyword is not checked by it; `prompts/schema_keywords.test.ts`
// keeps the schemas inside what structured outputs accept, which is a
// narrower set still.
//
// For tests, the evals, and any door that must check a tool input itself
// (one streamed with eager input streaming arrives unvalidated).

/** Every way [value] breaks [schema], each as `path: why`; empty passes. */
export function schemaProblems(
  schema: Record<string, unknown>,
  value: unknown,
  path = "$",
): string[] {
  const anyOf = schema.anyOf as Record<string, unknown>[] | undefined;
  if (anyOf) {
    const each = anyOf.map((s) => schemaProblems(s, value, path));
    if (each.some((p) => p.length === 0)) return [];
    // The branch that got furthest says the most.
    return each.reduce((a, b) => (b.length < a.length ? b : a));
  }
  const out: string[] = [];
  const type = schema.type as string | undefined;
  if (type !== undefined && !hasType(value, type)) {
    return [`${path}: expected ${type}`];
  }
  const enumValues = schema.enum as unknown[] | undefined;
  if (enumValues && !enumValues.includes(value)) {
    out.push(`${path}: expected one of ${JSON.stringify(enumValues)}`);
  }
  if (type === "object") {
    const obj = value as Record<string, unknown>;
    const props = (schema.properties ?? {}) as Record<
      string,
      Record<string, unknown>
    >;
    for (const key of (schema.required as string[] | undefined) ?? []) {
      if (!(key in obj)) out.push(`${path}.${key}: required`);
    }
    for (const [key, v] of Object.entries(obj)) {
      const sub = props[key];
      if (sub) out.push(...schemaProblems(sub, v, `${path}.${key}`));
      else if (schema.additionalProperties === false) {
        out.push(`${path}.${key}: not allowed`);
      }
    }
  }
  const minItems = schema.minItems as number | undefined;
  if (
    type === "array" && minItems !== undefined &&
    (value as unknown[]).length < minItems
  ) {
    out.push(`${path}: expected ${minItems} or more items`);
  }
  if (type === "array" && schema.items) {
    (value as unknown[]).forEach((v, i) =>
      out.push(
        ...schemaProblems(
          schema.items as Record<string, unknown>,
          v,
          `${path}[${i}]`,
        ),
      )
    );
  }
  return out;
}

function hasType(value: unknown, type: string): boolean {
  switch (type) {
    case "object":
      return typeof value === "object" && value !== null &&
        !Array.isArray(value);
    case "array":
      return Array.isArray(value);
    case "string":
      return typeof value === "string";
    case "integer":
      return typeof value === "number" && Number.isInteger(value);
    case "number":
      return typeof value === "number" && Number.isFinite(value);
    case "boolean":
      return typeof value === "boolean";
    case "null":
      return value === null;
    default:
      return false;
  }
}
