// What Anthropic's answer says about a household's key, and the shape each
// failure goes out in.

import { assert, assertEquals } from "@std/assert";
import { ProviderHttpError } from "./adapters/http.ts";
import {
  claudeKeyFailure,
  failureBody,
  failureFor,
  KEY_FAILURES,
} from "./failures.ts";

const anthropic = (status: number, type: string, message = "x") =>
  new ProviderHttpError(
    "Claude",
    status,
    JSON.stringify({ type: "error", error: { type, message } }),
  );

/** An Anthropic error that carries an `error.details.error_code`. */
const coded = (status: number, type: string, error_code: string) =>
  new ProviderHttpError(
    "Claude",
    status,
    JSON.stringify({
      type: "error",
      error: { type, message: "x", details: { error_code } },
    }),
  );

Deno.test("key failures — each Anthropic answer maps to its code", () => {
  const cases: [ProviderHttpError, string | null][] = [
    [anthropic(401, "authentication_error"), "key_refused"],
    [anthropic(403, "permission_error"), "key_refused"],
    [anthropic(402, "billing_error"), "no_credit"],
    [
      anthropic(
        400,
        "invalid_request_error",
        "Your credit balance is too low to access the Anthropic API.",
      ),
      "no_credit",
    ],
    [anthropic(429, "rate_limit_error"), "busy"],
    // A spend cap answers 429 `rate_limit_error` too, but with a code that
    // says retrying will not help: it is the owner's to fix, like credit.
    [
      coded(429, "rate_limit_error", "enforced_spend_limit_reached"),
      "no_credit",
    ],
    [
      coded(429, "rate_limit_error", "contract_spend_limit_reached"),
      "no_credit",
    ],
    // Inside a stream that had begun, the status is the stream's own.
    [
      coded(503, "rate_limit_error", "enforced_spend_limit_reached"),
      "no_credit",
    ],
    // An unknown code falls back to the type.
    [coded(429, "rate_limit_error", "some_future_code"), "busy"],
    [anthropic(529, "overloaded_error"), "busy"],
    // An overload inside a stream that had begun (`anthropicAssembler`).
    [anthropic(503, "overloaded_error"), "busy"],
    [anthropic(400, "invalid_request_error", "max_tokens: too large"), null],
    [anthropic(500, "api_error"), null],
    [new ProviderHttpError("Claude", 401, "not json"), "key_refused"],
  ];
  for (const [e, code] of cases) {
    assertEquals(claudeKeyFailure(e), code, `${e.status} ${e.body}`);
  }
  assertEquals(claudeKeyFailure(new Error("boom")), null);
  assertEquals(claudeKeyFailure("boom"), null);
});

Deno.test("key failures — the body carries the code; other failures carry none", () => {
  const said: string[] = [];
  const before = console.error;
  console.error = (...a: unknown[]) => said.push(a.join(" "));
  try {
    const refused = failureFor(anthropic(401, "authentication_error"), {
      fn: "t",
      subject: "recipe",
    });
    assertEquals(failureBody(refused), {
      error: KEY_FAILURES.key_refused.error,
      code: "key_refused",
    });
    assertEquals(refused.status, 403);
    const other = failureFor(new Error("boom"), { fn: "t", subject: "recipe" });
    assertEquals(failureBody(other), { error: "import failed" });
  } finally {
    console.error = before;
  }
  // The key's log line is the status and the code, not Anthropic's body.
  assert(said[0].includes("401") && !said[0].includes("authentication_error"));
});

Deno.test("key failures — every code has a status and a sentence", () => {
  for (
    const code of [
      "no_key",
      "key_unreadable",
      "key_refused",
      "no_credit",
      "busy",
    ] as const
  ) {
    assert(KEY_FAILURES[code].status >= 400);
    assert(KEY_FAILURES[code].error.length > 10);
  }
});
