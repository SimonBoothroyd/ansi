// The app's own Dart, compiled to JS (`feast_domain.js`, built by
// `scripts/feast_bundle.sh`): the checker, a breakdown's checks, the
// breakdown cache's key, code's first draft, and the setup with the first
// turn (the draft in it). Every answer is the one the phone's Dart gives
// (`testdata/parity.jsonl`), so the server keeps no second copy of a rule.

import "./feast_domain.js";

/** One broken rule, as the checker words it. */
export interface FeastViolation {
  rule: string;
  message: string;
  tasks?: string[];
}

/** The clashes of one stretch of the day: what the cook decides, gathered
 *  so one question settles them all. `violations` index the check's own. */
export interface FeastClash {
  when: string;
  on: string;
  tasks: string[];
  violations: number[];
}

/** What `check_plan` and `submit_plan` answer. */
export type FeastCheck =
  | { ok: boolean; violations: FeastViolation[]; clashes: FeastClash[] }
  | { ok: false; error: string };

/** Code's first draft, check `c1`, with what the checker says of it. */
export type FeastPlanDraft = {
  check: string;
  plan: Record<string, unknown>;
  ok: boolean;
  violations: FeastViolation[];
  clashes: FeastClash[];
};

/** The four answers the step asks for, each from JSON the run carries. */
export interface FeastDomain {
  /** The checker on `plan` against `setup`, as the JSON text the agent is
   *  sent back and its reading. */
  check(setup: unknown, plan: unknown): { text: string; value: FeastCheck };
  /** Why `breakdown` cannot be planned from for the dish of `payload`; none
   *  when it can. */
  problems(breakdown: unknown, payload: unknown): string[];
  /** The breakdown cache's key for a dish's payload. */
  key(payload: unknown): string;
  /** The setup and the collation's first turn, the draft in it. */
  begin(
    inputs: unknown,
    payloads: unknown[],
    breakdowns: unknown[],
  ): { setup: Record<string, unknown>; first_turn: string };
}

/** Something the run carries that the app's Dart could not read. */
export class FeastUnreadable extends Error {
  constructor(what: string) {
    super(what);
    this.name = "FeastUnreadable";
  }
}

type Exported = (input: string) => string;

function exported(name: string): Exported {
  const fn = (globalThis as Record<string, unknown>)[name];
  if (typeof fn !== "function") {
    throw new Error(`feast_domain.js did not export ${name}`);
  }
  return fn as Exported;
}

function call(name: string, input: unknown): Record<string, unknown> {
  const out = JSON.parse(exported(name)(JSON.stringify(input))) as Record<
    string,
    unknown
  >;
  if (typeof out.error === "string" && !("ok" in out)) {
    throw new FeastUnreadable(out.error);
  }
  return out;
}

export const bundledFeastDomain: FeastDomain = {
  check(setup, plan) {
    const text = exported("ansiFeastCheck")(JSON.stringify({ setup, plan }));
    return { text, value: JSON.parse(text) as FeastCheck };
  },
  problems(breakdown, payload) {
    const out = call("ansiFeastBreakdownProblems", { breakdown, payload });
    return (out.problems as string[]) ?? [];
  },
  key(payload) {
    return call("ansiFeastBreakdownKey", payload).key as string;
  },
  begin(inputs, payloads, breakdowns) {
    const out = call("ansiFeastBegin", { inputs, payloads, breakdowns });
    return {
      setup: out.setup as Record<string, unknown>,
      first_turn: out.first_turn as string,
    };
  },
};

/**
 * Code's first draft of the plan from the setup and the breakdowns,
 * checked: `{check: "c1", plan, ok, violations, clashes}`, as the first turn
 * carries it. The step gets it inside `begin`'s first turn; the eval runner
 * builds its own first turn with this.
 */
export function bundledFeastDraft(
  setup: unknown,
  breakdowns: unknown[],
): FeastPlanDraft {
  return call("ansiFeastDraft", {
    setup,
    breakdowns,
  }) as unknown as FeastPlanDraft;
}
