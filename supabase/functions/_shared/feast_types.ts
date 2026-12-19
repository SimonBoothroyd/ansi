// The feast door's contract. Zero imports, like the other
// `_types` files, so a scorer or a test pulls in no adapter.
//
// Two passes. The breakdown reads one recipe and returns its tasks; the
// collation places every dish's tasks in one kitchen, on the clock, asking
// the cook (`ask_cook`) and checking itself (`check_plan`) until it can
// `submit_plan`. The plan's JSON is exactly what the app's
// `FeastPlan.fromJson` reads (`app/lib/features/feast/domain/feast_plan.dart`),
// and the setup's is `FeastSetup.fromJson`'s: the model writes the one and
// never the other.

/** What a question to the cook is about: a clash that is theirs to settle.
 *  The setup (the kitchen, the cooks, the time to eat) arrives whole in the
 *  first turn, so it is never a topic. `oven` is temperatures and shelves,
 *  `timing` a wait longer than a dish holds, `hands` more hands-on work at
 *  once than there are cooks. */
export const FEAST_TOPICS = [
  "oven",
  "timing",
  "hands",
  "other",
] as const;
export type FeastTopic = typeof FEAST_TOPICS[number];

// --- The setup (the app's and the cook's, never the model's) ----------------

export interface FeastKitchenJson {
  ovens: { id: string; name: string; shelves: number }[];
  hob_rings: number;
}

export interface FeastSetupJson {
  /** 24-hour clock text, `"13:30"`. */
  serve_at: string;
  kitchen: FeastKitchenJson;
  /** How many are cooking, 1 to 4. Nobody is named: its one use is the cap,
   *  never more hands-on tasks going at once than this. */
  cooks: number;
  dishes: { id: string; title: string }[];
  /** `step:<dish>.<n>`, `timer:<dish>.<n>.<m>`, `line:<uuid>`. */
  required_sources: string[];
  /** Each recipe timer's range, keyed `<dish>.<n>.<m>` as `timer:` names it.
   *  The checker holds the tasks covering one to at least its low end. */
  timers?: Record<string, FeastTimerJson>;
  /** Each breakdown task's hold and prep mark, by the task's id, with the
   *  refs it cites: the setup's, from the breakdowns, never the plan's. A
   *  plan task covers the breakdown task whose id it keeps or, with an id of
   *  its own, every one whose every ref it cites. It holds no longer than the
   *  loosest of them, and is dry prep when all of them are marked so. */
  holds?: Record<string, FeastHoldJson>;
}

export interface FeastTimerJson {
  low_seconds: number;
  high_seconds: number;
}

export interface FeastHoldJson {
  /** null waits as long as it likes. */
  holds_minutes: number | null;
  sources: string[];
  /** The breakdown marked it dry prep. Missing reads as false. */
  prep?: boolean;
  /** The oven figure the recipe gives it, in °C; missing off the oven. A
   *  plan task at another figure is a moved dish, not held to its timer's
   *  low end. */
  temp_c?: number;
}

// --- Pass 1: the breakdown ---------------------------------------------------

export type FeastPlace = "oven" | "hob" | "none";

export interface BreakdownTask {
  /** Unique within the meal: `<dish>-<n>`. */
  id: string;
  /** What the cook reads, amounts already at these servings. */
  label: string;
  kind: "hands" | "passive";
  minutes_low: number;
  minutes_high: number;
  place: FeastPlace;
  /** The oven figure as the recipe gives it; null off the oven. */
  temp_c: number | null;
  after: string[];
  sources: string[];
  /** How long its result can wait; 0 goes straight on, null waits as long
   *  as it likes. */
  holds_minutes: number | null;
  /** Dry prep: it only gets ingredients or equipment ready (measuring,
   *  chopping, peeling, greasing a tin), not making or combining a
   *  component. A breakdown saved before the field lacks it: read as false. */
  prep: boolean;
  /** The recipe's timer behind it, if any. */
  timer: { low_seconds: number; high_seconds: number } | null;
}

export interface Breakdown {
  dish: string;
  tasks: BreakdownTask[];
}

// --- Pass 2: the plan --------------------------------------------------------

export type FeastStationJson =
  | { oven: string; shelf: number; temp_c: number }
  | { hob: number };

export interface FeastTaskJson {
  id: string;
  dish: string;
  label: string;
  kind: "hands" | "passive";
  /** 24-hour clock text on the feast's day. */
  start: string;
  minutes: number;
  station?: FeastStationJson | null;
  after?: string[];
  holds_minutes?: number | null;
  sources?: string[];
  timer?: { low_seconds: number; high_seconds: number } | null;
}

export interface FeastPlanJson {
  tasks: FeastTaskJson[];
}

// --- The tools ---------------------------------------------------------------

export interface AskCookInput {
  topic: FeastTopic;
  /** The stretch of the day it settles, `12:50–14:00`. */
  when: string;
  question: string;
  /** Two or three, each a whole plan for the stretch with a line per dish in
   *  it. The cook may always answer in their own words instead. */
  options: { label: string; description: string; lines: string[] }[];
}

export interface AskCookResult {
  /** The option's label, or the cook's own words. */
  answer: string;
  /** The picked option's check, when it named one. */
  check?: string;
}

/** One broken rule, as `feast_check --json` prints it. */
export interface FeastViolationJson {
  rule: string;
  message: string;
  tasks?: string[];
}

/** The clashes of one stretch of the day, as `feast_check --json` gathers
 *  them: the cook decides them with one question. */
export interface FeastClashJson {
  /** `12:50–14:00`. */
  when: string;
  /** `oven`, `hob`, `hands`, `timing`, or `mixed`. */
  on: string;
  tasks: string[];
  /** Indexes into the violations. */
  violations: number[];
}

/** What `check_plan` and `submit_plan` return, with `check`, the plan's
 *  check id, on every plan `check_plan` read and every submit by id. */
export type FeastCheckResult =
  & { check?: string }
  & (
    | { ok: true; violations: []; clashes?: []; saved?: boolean }
    | {
      ok: false;
      violations: FeastViolationJson[];
      clashes?: FeastClashJson[];
      saved?: false;
    }
    | { ok: false; error: string }
  );

// --- The door's wire ----------------------------------------------------------
//
// The collation's wire IS the Messages API's, as at `ask`: the app keeps the
// conversation and sends it whole each turn, and the door relays it. Blocks
// pass through verbatim, thinking blocks and their signatures included — a
// thinking block is valid only as it was produced, so nothing here may
// rewrite one.

/** One content block, opaque past its `type`. */
export type FeastBlock = Record<string, unknown> & { type: string };

/** One turn of the collation, as the Messages API takes it. */
export interface FeastMessage {
  role: "user" | "assistant";
  content: string | FeastBlock[];
}

/** What one model call was billed, as the API reported it. A count the API
 *  left out is null. `cache_read_tokens` is the API's
 *  `cache_read_input_tokens` and `cache_write_tokens` its
 *  `cache_creation_input_tokens`; `input_tokens` excludes both, so the four
 *  price a call exactly. */
export interface FeastUsage {
  input_tokens: number | null;
  output_tokens: number | null;
  cache_read_tokens: number | null;
  cache_write_tokens: number | null;
}

/** One turn of the collation. */
export interface FeastReply {
  /** The assistant's blocks: `thinking`, `redacted_thinking`, `text`,
   *  `tool_use`. Empty when the model declined (`stop_reason: "refusal"`). */
  content: FeastBlock[];
  /** `end_turn`, `tool_use` or `refusal`. */
  stop_reason: string;
  usage: FeastUsage;
}

/** One recipe's breakdown. */
export interface FeastBreakdownReply {
  /** Null when the model declined (`stop_reason: "refusal"`). */
  breakdown: Breakdown | null;
  stop_reason: string;
  usage: FeastUsage;
}

/** The model seam. The live one is `adapters/claude_feast.ts`. */
export interface FeastAdapter {
  readonly model: string;
  readonly effort: string;
  /** One recipe → its tasks. `recipe` is the recipe as the app sends it;
   *  `requiredSources` the work its tasks must cover. */
  breakdown(
    recipe: Record<string, unknown>,
    requiredSources: string[],
  ): Promise<FeastBreakdownReply>;
  /** One turn of the collation: the conversation so far, ending on the
   *  app's turn. */
  collate(messages: FeastMessage[]): Promise<FeastReply>;
}
