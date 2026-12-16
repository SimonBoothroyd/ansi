// A scripted model for driving `feast-plan` with no key: the local smoke's
// path. It answers each breakdown with the file's breakdown for that dish,
// and each collation turn with the file's next turn, counted by the
// assistant turns the conversation already holds.
//
// Local only, held by the same locks as import's replay switch: off unless
// `FEAST_PLAN_SCRIPT` names a file, which no deploy sets, and it refuses to
// load where either KEK slot is set, so it can never stand in for a
// household's real key.

import { KEK_SLOTS } from "../_shared/claude_key.ts";
import type {
  FeastAdapter,
  FeastBreakdownReply,
  FeastMessage,
  FeastReply,
} from "../_shared/feast_types.ts";

/** The env var that names a script. Unset ⇒ the household's own model. */
export const FEAST_PLAN_SCRIPT_ENV = "FEAST_PLAN_SCRIPT";

/** `{breakdowns: {dish: breakdown}, turns: [assistant content blocks]}`. */
export interface FeastPlanScript {
  breakdowns: Record<string, Record<string, unknown>>;
  turns: unknown[][];
}

const usage = {
  input_tokens: 1000,
  output_tokens: 500,
  cache_read_tokens: null,
  cache_write_tokens: null,
};

export function scriptedFeastAdapter(script: FeastPlanScript): FeastAdapter {
  return {
    model: "scripted",
    effort: "none",
    breakdown(recipe): Promise<FeastBreakdownReply> {
      const dish = String(recipe.dish ?? "");
      const breakdown = script.breakdowns[dish];
      if (!breakdown) {
        return Promise.reject(
          new Error(`the script has no breakdown of ${dish}`),
        );
      }
      return Promise.resolve({
        breakdown,
        stop_reason: "end_turn",
        usage,
      } as unknown as FeastBreakdownReply);
    },
    collate(messages: FeastMessage[]): Promise<FeastReply> {
      const n = messages.filter((m) => m.role === "assistant").length;
      const content = script.turns[n];
      if (!content) {
        return Promise.reject(new Error(`the script has no turn ${n + 1}`));
      }
      return Promise.resolve({
        content,
        stop_reason: "tool_use",
        usage,
      } as unknown as FeastReply);
    },
  };
}

/** The script named by {@link FEAST_PLAN_SCRIPT_ENV}, or null when off. */
export function scriptedFeastAdapterFromEnv(): FeastAdapter | null {
  const path = Deno.env.get(FEAST_PLAN_SCRIPT_ENV);
  if (!path || path.trim() === "") return null;
  const real = KEK_SLOTS.find((name) =>
    (Deno.env.get(name) ?? "").trim() !== ""
  );
  if (real) {
    throw new Error(
      `${FEAST_PLAN_SCRIPT_ENV} is set in an environment that has ${real}: ` +
        `refusing to script the model where a household's key can be opened`,
    );
  }
  return scriptedFeastAdapter(
    JSON.parse(Deno.readTextFileSync(path)) as FeastPlanScript,
  );
}
