// Feast cases (exec plan 0070): the contract, how one is built from a
// recipe's own rows, and the checks a case must pass before any run is scored
// against it. The contract in prose is `datasets/feast/_SCHEMA.md`.
//
// A case is a meal as the app would send it: each recipe's lines (scaled to
// the servings it is cooked at, with their notes and groups) and its method
// tokens, plus the setup `app/tool/feast_check.dart` checks a plan against.
// The setup is whole, as the app sends it: the kitchen from the home, the
// cooks and the time to eat from the feast. The agent asks the cook only
// about clashes. Keyless and pure: the fetching lives in
// `build_feast_case.ts`.

import { FEAST_TOPICS } from "../../supabase/functions/_shared/feast_types.ts";

/** The units a scale leaves alone, as `core/units/units.dart` marks them. */
export const IMPRECISE_UNITS = new Set([
  "pinch",
  "dash",
  "handful",
  "to_taste",
]);

/**
 * The words that make a line's note work: something done to the ingredient
 * before it goes in, which a plan must schedule. Matched as whole words.
 * Anything else is a descriptor (`fresh`, `large`), an amount (`3 ml per
 * muffin tin`), a purpose (`for greasing tin`) or a swap (`or use tamari`).
 */
export const WORK_WORDS = [
  "beaten",
  "blanched",
  "boiled",
  "chopped",
  "cooked",
  "cored",
  "crushed",
  "cubed",
  "cut",
  "deseeded",
  "diced",
  "drained",
  "fried",
  "grated",
  "ground",
  "halved",
  "julienned",
  "mashed",
  "melted",
  "minced",
  "peeled",
  "pitted",
  "quartered",
  "rinsed",
  "roasted",
  "sautéed",
  "shredded",
  "sifted",
  "sliced",
  "soaked",
  "softened",
  "steamed",
  "toasted",
  "torn",
  "trimmed",
  "whisked",
  "zested",
] as const;

const WORK_RE = new RegExp(
  `(?<![\\p{L}])(${WORK_WORDS.join("|")})(?![\\p{L}])`,
  "iu",
);

/**
 * Why a line's note does or does not name work, or null when it has no note.
 *
 * - A note that starts `or …` offers a swap, never work.
 * - A `to taste` line is seasoning, done in the step that seasons, so its
 *   note (`freshly ground`) is not a task of its own.
 * - Otherwise the note is work when it holds a [WORK_WORDS] word.
 */
export function noteWork(
  note: string | null,
  unit: string | null,
): { work: boolean; why: string } | null {
  const text = note?.trim() ?? "";
  if (text === "") return null;
  if (/^or\b/i.test(text)) return { work: false, why: "a swap" };
  if (unit === "to_taste") {
    return { work: false, why: "seasoning to taste" };
  }
  const m = WORK_RE.exec(text);
  if (m) return { work: true, why: `names "${m[1].toLowerCase()}"` };
  return { work: false, why: "no work word" };
}

// --- The rows the exporter reads (the share page's shape, trimmed) ---------

export type TokenRow =
  | { t: "text"; s: string }
  | {
    t: "ref";
    refs: string[];
    label: string;
    mention?: string;
    portion?: unknown;
  }
  | { t: "timer"; low_seconds: number; high_seconds: number }
  | {
    t: "amount";
    text: string;
    qty: number;
    qty_high?: number | null;
    unit?: string | null;
  }
  | { t: string; [k: string]: unknown };

export type RecipeRows = {
  recipes: {
    id: string;
    title: string;
    servings_base: number;
    steps: { tokens: TokenRow[] }[] | null;
  }[];
  groups: {
    id: string;
    recipe_id: string;
    name: string | null;
    sort_order: number;
  }[] | null;
  lines: {
    id: string;
    group_id: string;
    ingredient: string | null;
    quantity: number | null;
    unit: string | null;
    note: string | null;
    optional: boolean | null;
    measure_label: string | null;
    sub_recipe_id: string | null;
    sub_title: string | null;
    recipe_measure_id: string | null;
  }[] | null;
  recipe_measures: {
    id: string;
    recipe_id: string;
    label: string;
    amount: number | null;
    unit: string | null;
  }[] | null;
};

// --- The case ---------------------------------------------------------------

export type CaseToken =
  | { t: "text"; s: string }
  | { t: "ref"; refs: string[]; label: string; mention?: string }
  | { t: "timer"; key: string; low_seconds: number; high_seconds: number }
  | {
    t: "amount";
    text: string;
    qty: number;
    qty_high?: number | null;
    unit?: string | null;
    qty_scaled: number;
    qty_high_scaled?: number | null;
  }
  | { t: string; [k: string]: unknown };

export type CaseStep = {
  key: string;
  text: string;
  tokens: CaseToken[];
};

export type CaseLine = {
  id: string;
  ingredient: string;
  quantity_base: number | null;
  quantity: number | null;
  unit: string | null;
  measure: string | null;
  note: string | null;
  optional: boolean;
  note_is_work: boolean;
};

export type CaseRecipe = {
  dish: string;
  recipe_id: string;
  title: string;
  servings_base: number;
  servings: number;
  scale: number;
  groups: { name: string | null; lines: CaseLine[] }[];
  steps: CaseStep[];
};

/**
 * How a scorer checks a fact against a plan, where a rule can; a fact with
 * none needs a judge and is reported as not scored. "The tasks covering"
 * means the plan's tasks whose sources name one of the fact's sources.
 */
export type FactCheck =
  /** Every oven task covering it is at this temperature, or in this range. */
  | { kind: "oven_temp"; temp_c?: number; min_c?: number; max_c?: number }
  /** The tasks covering `first` (and not `then`) end before the tasks
   *  covering `then` (and not `first`) start. */
  | { kind: "order"; first: string[]; then: string[] }
  /** Each timer the fact cites is covered by a task at least as long as the
   *  timer's low end. */
  | { kind: "timer" }
  /** The first task covering it starts at least this long before serving. */
  | { kind: "starts_before_serving"; min_minutes: number }
  /** The last task covering it ends no more than this long before serving. */
  | { kind: "ends_before_serving"; within_minutes: number }
  /** Some task covering it says these words (a scaled count, say). */
  | { kind: "label"; includes: string };

export const FACT_CHECK_KINDS = [
  "oven_temp",
  "order",
  "timer",
  "starts_before_serving",
  "ends_before_serving",
  "label",
] as const;

export type CaseFact = {
  id: string;
  dish: string;
  sources: string[];
  says: string;
  check?: FactCheck;
};

/**
 * One scripted answer to the agent's `ask_cook`, matched by topic (see
 * [scriptAnswer]): a clash, since the setup arrives whole. `stand_in` marks an
 * answer an agent wrote in the owner's absence, for him to keep or veto. An
 * answer is the cook's own choice: it never hands the decision back to the
 * agent ([HANDS_IT_BACK]).
 */
export type ScriptAnswer = {
  topic: string;
  answer: string;
  stand_in?: boolean;
};

/**
 * Words that hand a decision back to the agent ("go with the option you
 * would recommend"). The cook decides every clash, so a scripted answer
 * never says them: an agent told to choose settles the clash itself.
 */
export const HANDS_IT_BACK =
  /\b(recommend\w*|your (call|choice|pick)|up to you|you (choose|decide|pick)|(whatever|whichever) you (think|like|prefer|want)|you think best)\b/i;

/**
 * The scripted answer to the [asked]-th question (from 0) on [topic]: the
 * topic's own entries in order, the last repeating, else the `any` entries
 * the same way, else null, which a run treats as a question for a person.
 */
export function scriptAnswer(
  c: FeastCase,
  topic: string,
  asked: number,
): ScriptAnswer | null {
  for (const t of [topic, "any"]) {
    const entries = c.cook_script.filter((a) => a.topic === t);
    if (entries.length > 0) {
      return entries[Math.min(asked, entries.length - 1)];
    }
  }
  return null;
}

export type FeastSetupJson = {
  serve_at: string;
  kitchen: {
    ovens: { id: string; name: string; shelves: number }[];
    hob_rings: number;
  };
  cooks: { id: string; name: string }[];
  dishes: { id: string; title: string }[];
  required_sources: string[];
  /** Every timer token's range, by its key: the checker's timer lengths. */
  timers?: Record<string, { low_seconds: number; high_seconds: number }>;
};

export type FeastCase = {
  id: string;
  title: string;
  day: string;
  rulings: string[];
  servings: { set_by: string | null; target: number };
  recipes: CaseRecipe[];
  /** Whole: the kitchen, the cooks and the time to eat are known. */
  setup: FeastSetupJson;
  facts: CaseFact[];
  cook_script: ScriptAnswer[];
};

/** `"13:05"`: a 24-hour clock time. */
export const CLOCK = /^([01]?\d|2[0-3]):[0-5]\d$/;

/**
 * Why the setup's own part (the time to eat, the kitchen, the cooks) is not
 * whole, one sentence each: what the app sends in the collation's first turn.
 */
export function setupProblems(setup: FeastSetupJson): string[] {
  const out: string[] = [];
  if (typeof setup.serve_at !== "string" || !CLOCK.test(setup.serve_at)) {
    out.push(`setup.serve_at is not a clock time: ${setup.serve_at}.`);
  }
  const whole = (n: unknown, from: number) =>
    typeof n === "number" && Number.isInteger(n) && n >= from;
  const ovens = setup.kitchen?.ovens ?? [];
  if (ovens.length === 0) out.push("setup.kitchen has no oven.");
  const ovenIds = new Set<string>();
  for (const o of ovens) {
    if (!o.id || ovenIds.has(o.id)) {
      out.push(`setup.kitchen has an oven without an id of its own.`);
    }
    ovenIds.add(o.id);
    if (!whole(o.shelves, 1)) {
      out.push(`setup.kitchen's ${o.id} has ${o.shelves} shelves.`);
    }
  }
  if (!whole(setup.kitchen?.hob_rings, 0)) {
    out.push(`setup.kitchen has ${setup.kitchen?.hob_rings} hob rings.`);
  }
  const cooks = setup.cooks ?? [];
  if (cooks.length === 0) out.push("setup.cooks names no cook.");
  const cookIds = new Set<string>();
  for (const k of cooks) {
    if (!k.id || cookIds.has(k.id)) {
      out.push("setup.cooks has a cook without an id of their own.");
    }
    cookIds.add(k.id);
    if (typeof k.name !== "string" || k.name.trim() === "") {
      out.push(`setup.cooks' ${k.id} has no name: every cook is named.`);
    }
  }
  return out;
}

/** `Sage & Onion Stuffing` → `sage-onion-stuffing`. */
export function slug(title: string): string {
  return title
    .toLowerCase()
    .normalize("NFKD")
    .replace(/[̀-ͯ]/g, "")
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "");
}

const round4 = (n: number) => Math.round(n * 10000) / 10000;

/** A line's amount at [scale], as the app scales it: imprecise stays put. */
export function scaledQuantity(
  quantity: number | null,
  unit: string | null,
  scale: number,
): number | null {
  if (quantity === null) return null;
  if (unit !== null && IMPRECISE_UNITS.has(unit)) return quantity;
  return round4(quantity * scale);
}

function minutesText(seconds: number): string {
  if (seconds < 60 || seconds % 60 !== 0) return `${seconds} s`;
  const m = seconds / 60;
  if (m < 60) return `${m} min`;
  const h = Math.floor(m / 60);
  return m % 60 === 0 ? `${h} h` : `${h} h ${m % 60} min`;
}

/** A timer the way the recipe page prints it: `60 min`, `15–30 min`. */
export function timerText(low: number, high: number): string {
  if (low === high) return minutesText(low);
  return `${minutesText(low)}–${minutesText(high)}`;
}

/**
 * The case's recipes and the work they ask for, from the rows the exporter
 * read. [servings] is what every dish is cooked at; [setBy] names the recipe
 * made whole, whose own servings set it.
 */
export function recipesFromRows(
  rows: RecipeRows,
  order: string[],
  servings: number,
): {
  recipes: CaseRecipe[];
  required: string[];
  timers: NonNullable<FeastSetupJson["timers"]>;
} {
  const groups = rows.groups ?? [];
  const lines = rows.lines ?? [];
  const recipes: CaseRecipe[] = [];
  const required: string[] = [];
  const timers: NonNullable<FeastSetupJson["timers"]> = {};
  const dishes = new Set<string>();

  for (const id of order) {
    const r = rows.recipes.find((x) => x.id === id);
    if (!r) throw new Error(`recipe ${id} was not found in the household`);
    const dish = slug(r.title);
    if (dishes.has(dish)) throw new Error(`two dishes slug to "${dish}"`);
    dishes.add(dish);
    const base = Number(r.servings_base);
    const scale = round4(servings / base);

    const caseGroups = groups
      .filter((g) => g.recipe_id === r.id)
      .map((g) => ({
        name: g.name,
        lines: lines
          .filter((l) => l.group_id === g.id)
          .map((l): CaseLine => {
            const work = noteWork(l.note, l.unit)?.work ?? false;
            if (work) required.push(`line:${l.id}`);
            const quantity = l.quantity === null ? null : Number(l.quantity);
            return {
              id: l.id,
              ingredient: l.ingredient ?? l.sub_title ?? "(unnamed)",
              quantity_base: quantity,
              quantity: scaledQuantity(quantity, l.unit, scale),
              unit: l.unit,
              measure: l.measure_label ??
                rows.recipe_measures?.find((m) => m.id === l.recipe_measure_id)
                  ?.label ??
                null,
              note: l.note,
              optional: l.optional ?? false,
              note_is_work: work,
            };
          }),
      }));

    const steps: CaseStep[] = (r.steps ?? []).map((step, i) => {
      const key = `${dish}.${i + 1}`;
      required.push(`step:${key}`);
      let timerN = 0;
      let text = "";
      const tokens: CaseToken[] = step.tokens.map((tok): CaseToken => {
        switch (tok.t) {
          case "text": {
            const s = (tok as { s: string }).s;
            text += s;
            return { t: "text", s };
          }
          case "ref": {
            const ref = tok as {
              refs: string[];
              label: string;
              mention?: string;
            };
            text += ref.label;
            return {
              t: "ref",
              refs: ref.refs,
              label: ref.label,
              mention: ref.mention,
            };
          }
          case "timer": {
            const tm = tok as { low_seconds: number; high_seconds: number };
            const tkey = `${key}.${++timerN}`;
            required.push(`timer:${tkey}`);
            timers[tkey] = {
              low_seconds: tm.low_seconds,
              high_seconds: tm.high_seconds,
            };
            text += timerText(tm.low_seconds, tm.high_seconds);
            return {
              t: "timer",
              key: tkey,
              low_seconds: tm.low_seconds,
              high_seconds: tm.high_seconds,
            };
          }
          case "amount": {
            const a = tok as {
              text: string;
              qty: number;
              qty_high?: number | null;
              unit?: string | null;
            };
            text += a.text;
            return {
              t: "amount",
              text: a.text,
              qty: a.qty,
              qty_high: a.qty_high ?? null,
              unit: a.unit ?? null,
              qty_scaled: round4(a.qty * scale),
              qty_high_scaled: a.qty_high == null
                ? null
                : round4(a.qty_high * scale),
            };
          }
          default:
            return tok as CaseToken;
        }
      });
      return { key, text, tokens };
    });

    recipes.push({
      dish,
      recipe_id: r.id,
      title: r.title,
      servings_base: base,
      servings,
      scale,
      groups: caseGroups,
      steps,
    });
  }
  return { recipes, required, timers };
}

// --- Validity ---------------------------------------------------------------

/** Every way [c] breaks the contract, one sentence each; empty is valid. */
export function caseProblems(c: FeastCase): string[] {
  const out: string[] = [];
  const steps = new Set<string>();
  const timers = new Set<string>();
  const ranges = new Map<string, string>();
  const lines = new Map<string, CaseLine>();
  for (const r of c.recipes) {
    if (Math.abs(r.scale - r.servings / r.servings_base) > 1e-3) {
      out.push(`${r.dish}: scale ${r.scale} is not servings / servings_base.`);
    }
    if (r.servings !== c.servings.target) {
      out.push(`${r.dish}: cooked at ${r.servings}, not ${c.servings.target}.`);
    }
    for (const g of r.groups) {
      for (const l of g.lines) {
        lines.set(l.id, l);
        const want = scaledQuantity(l.quantity_base, l.unit, r.scale);
        if (want !== l.quantity) {
          out.push(
            `${r.dish}: line ${l.id} holds ${l.quantity}, not ${want} (${l.quantity_base} × ${r.scale}).`,
          );
        }
        const work = noteWork(l.note, l.unit)?.work ?? false;
        if (work !== l.note_is_work) {
          out.push(
            `${r.dish}: line ${l.id}'s note_is_work disagrees with the rule.`,
          );
        }
      }
    }
    for (const s of r.steps) {
      steps.add(s.key);
      for (const t of s.tokens) {
        if (t.t === "timer") {
          const tm = t as {
            key: string;
            low_seconds: number;
            high_seconds: number;
          };
          timers.add(tm.key);
          ranges.set(tm.key, `${tm.low_seconds}–${tm.high_seconds}`);
        }
        if (t.t === "ref") {
          for (const ref of (t as { refs: string[] }).refs) {
            if (!r.groups.some((g) => g.lines.some((l) => l.id === ref))) {
              out.push(
                `${r.dish}: step ${s.key} names line ${ref}, not one of its own.`,
              );
            }
          }
        }
      }
    }
  }
  if (c.servings.set_by !== null) {
    const setter = c.recipes.find((r) => r.dish === c.servings.set_by);
    if (!setter) {
      out.push(`servings.set_by names no dish: ${c.servings.set_by}.`);
    } else if (setter.scale !== 1) {
      out.push(
        `${setter.dish} sets the servings, so it is made whole (scale 1).`,
      );
    }
  }

  const dishIds = c.recipes.map((r) => r.dish).sort();
  const setupIds = c.setup.dishes.map((d) => d.id).sort();
  if (JSON.stringify(dishIds) !== JSON.stringify(setupIds)) {
    out.push(
      `setup.dishes ${setupIds} are not the recipes' dishes ${dishIds}.`,
    );
  }

  const want = new Set<string>([
    ...[...steps].map((k) => `step:${k}`),
    ...[...timers].map((k) => `timer:${k}`),
    ...[...lines.values()].filter((l) => l.note_is_work).map((l) =>
      `line:${l.id}`
    ),
  ]);
  const got = new Set(c.setup.required_sources);
  for (const ref of got) {
    const [kind, key] = [
      ref.slice(0, ref.indexOf(":")),
      ref.slice(ref.indexOf(":") + 1),
    ];
    const real = kind === "step"
      ? steps.has(key)
      : kind === "timer"
      ? timers.has(key)
      : kind === "line"
      ? lines.has(key)
      : false;
    if (!real) {
      out.push(`required source ${ref} is no step, timer or line in the case.`);
    }
  }
  for (const ref of want) {
    if (!got.has(ref)) out.push(`required_sources is missing ${ref}.`);
  }
  const setupTimers = c.setup.timers ?? {};
  for (const [key, range] of ranges) {
    const t = setupTimers[key];
    if (!t) out.push(`setup.timers is missing ${key}.`);
    else if (`${t.low_seconds}–${t.high_seconds}` !== range) {
      out.push(`setup.timers.${key} is not its token's ${range} s.`);
    }
  }
  for (const key of Object.keys(setupTimers)) {
    if (!ranges.has(key)) out.push(`setup.timers names ${key}, no timer.`);
  }

  for (const f of c.facts) {
    if (!c.recipes.some((r) => r.dish === f.dish)) {
      out.push(`fact ${f.id} names no dish: ${f.dish}.`);
    }
    for (const s of f.sources) {
      const key = s.slice(s.indexOf(":") + 1);
      const ok = s.startsWith("step:")
        ? steps.has(key)
        : s.startsWith("timer:")
        ? timers.has(key)
        : s.startsWith("line:")
        ? lines.has(key)
        : false;
      if (!ok) out.push(`fact ${f.id} cites ${s}, which is not in the case.`);
    }
    if (f.sources.length === 0) out.push(`fact ${f.id} cites nothing.`);
  }

  const known = (ref: string) => {
    const key = ref.slice(ref.indexOf(":") + 1);
    return ref.startsWith("step:")
      ? steps.has(key)
      : ref.startsWith("timer:")
      ? timers.has(key)
      : ref.startsWith("line:")
      ? lines.has(key)
      : false;
  };
  for (const f of c.facts) {
    const check = f.check;
    if (!check) continue;
    if (!(FACT_CHECK_KINDS as readonly string[]).includes(check.kind)) {
      out.push(`fact ${f.id} has a check of no known kind: ${check.kind}.`);
    } else if (check.kind === "order") {
      for (const ref of [...check.first, ...check.then]) {
        if (!known(ref)) out.push(`fact ${f.id}'s order names ${ref}.`);
      }
      if (check.first.length === 0 || check.then.length === 0) {
        out.push(`fact ${f.id}'s order needs a first and a then.`);
      }
    } else if (
      check.kind === "timer" && !f.sources.some((s) => s.startsWith("timer:"))
    ) {
      out.push(`fact ${f.id} is checked as a timer but cites none.`);
    }
  }

  out.push(...setupProblems(c.setup));
  if ("setup_unknowns" in c) {
    out.push(
      "setup_unknowns is gone: the setup arrives whole, so fill in the " +
        "kitchen, the cooks and serve_at.",
    );
  }

  // The script answers clashes only: the tool's topics, or any.
  const topics = [...FEAST_TOPICS, "any"] as string[];
  for (const [i, a] of c.cook_script.entries()) {
    if (!topics.includes(a.topic)) {
      out.push(`cook_script[${i}] has no clash topic: ${a.topic}.`);
    }
    if (HANDS_IT_BACK.test(a.answer)) {
      out.push(
        `cook_script[${i}] hands the choice back to the agent: "${a.answer}".`,
      );
    }
    if ("setup" in a) {
      out.push(
        `cook_script[${i}] carries setup: the setup arrives whole in the case.`,
      );
    }
  }
  return out;
}
