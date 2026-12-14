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

/** What a question to the cook is about. The setup topics' answers carry
 *  that part of the setup, with its ids. */
export const FEAST_TOPICS = [
  "kitchen",
  "cooks",
  "serve_at",
  "oven",
  "timing",
  "hands",
  "other",
] as const;
export type FeastTopic = typeof FEAST_TOPICS[number];

/** The topics whose answer fills a field of the setup. */
export const SETUP_TOPICS = ["kitchen", "cooks", "serve_at"] as const;
export type SetupTopic = typeof SETUP_TOPICS[number];

// --- The setup (the app's and the cook's, never the model's) ----------------

export interface FeastKitchenJson {
  ovens: { id: string; name: string; shelves: number }[];
  hob_rings: number;
}

export interface FeastCookJson {
  id: string;
  name: string;
}

export interface FeastSetupJson {
  /** 24-hour clock text, `"13:30"`. */
  serve_at: string;
  kitchen: FeastKitchenJson;
  cooks: FeastCookJson[];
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
}

/** The part of the setup an answer settles. */
export type FeastSetupPart = Partial<
  Pick<FeastSetupJson, "serve_at" | "kitchen" | "cooks">
>;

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
  cook?: string | null;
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
  question: string;
  /** Two to four. The cook may always answer in their own words instead. */
  options: { label: string; description: string }[];
}

export interface AskCookResult {
  /** The option's label, or the cook's own words. */
  answer: string;
  /** Present when the answer settled part of the setup. */
  setup?: FeastSetupPart;
}

/** One broken rule, as `feast_check --json` prints it. */
export interface FeastViolationJson {
  rule: string;
  message: string;
  tasks?: string[];
}

/** What `check_plan` and `submit_plan` return. */
export type FeastCheckResult =
  | { ok: true; violations: []; saved?: boolean }
  | { ok: false; violations: FeastViolationJson[]; saved?: false }
  | { ok: false; error: string };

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
 *  left out is null. */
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
