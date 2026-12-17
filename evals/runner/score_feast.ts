// Feast scorers: one run of the feast agent against one
// case, graded keyless. A run is the case, the plan the agent submitted, the
// transcript of its tool calls and what `app/tool/feast_check.dart --json`
// said of that plan. The checker is the app's own Dart, so this file never
// keeps a second copy of its rules: it takes the checker's output as input.
//
// Graded:
//   - the checker passing (and which rules broke);
//   - nothing the night before, in a task's words or a question's;
//   - prep grouped across dishes, where the work notes offer a chance to;
//   - every line note that names work turned into a task;
//   - the questions asked: how many clashes, on what, and none about the
//     setup, which arrives whole;
//   - the case's facts, where a fact carries a rule (`check`). A fact without
//     one needs a judge and is reported as not scored, never as a pass.

import {
  FEAST_TOPICS,
  type FeastClashJson,
  type FeastPlanJson,
  type FeastSetupJson,
  type FeastTaskJson,
  type FeastViolationJson,
} from "../../supabase/functions/_shared/feast_types.ts";
import { type CaseFact, type FeastCase, WORK_WORDS } from "./feast_case.ts";

/** One tool call of a run, in order, as the run helper logged it. */
export interface TranscriptEntry {
  tool: "breakdown" | "ask_cook" | "check_plan" | "submit_plan";
  input: unknown;
  /** Null while a live question waits for its answer. */
  result: unknown;
}

/** What the checker said: its violations, or why it could not read. */
export type CheckOutput =
  | { violations: FeastViolationJson[]; clashes?: FeastClashJson[] }
  | { error: string };

export interface FactScore {
  id: string;
  scored: boolean;
  pass?: boolean;
  why: string;
}

export interface FeastScores {
  submitted: boolean;
  checker: {
    ran: boolean;
    pass: boolean;
    violations: number;
    by_rule: Record<string, number>;
    error?: string;
  };
  night_before: { pass: boolean; hits: string[] };
  grouping: {
    /** Work words found in the notes of two or more dishes. */
    chances: string[];
    /** Those a single task covers across two or more dishes. */
    taken: string[];
    /** Tasks whose line sources span two or more dishes. */
    grouped_tasks: number;
  };
  notes: { work_lines: number; covered: number; as_prep: number };
  questions: {
    /** The clash questions: those on one of `ask_cook`'s topics. */
    count: number;
    /** Every question, by topic. */
    by_topic: Record<string, number>;
    /** Questions on no clash topic: the kitchen, the cooks and the time to
     *  eat, which an earlier prompt asked and the first turn now carries. A
     *  saved run from before has them; a run now should have none. */
    setup_asked: number;
    /** Questions without 2 or 3 options. */
    bad_options: number;
    /** Pairs of questions on one topic whose stretches (`when`) overlap:
     *  clashes asked apart that were one stretch. */
    in_pairs: number;
    /** Questions whose stretch starts before the one asked before it: the
     *  stretches go earliest first. */
    out_of_order: number;
    /** Questions with no `when`. */
    no_when: number;
  };
  facts: FactScore[];
  turns: number;
  breakdowns: number;
}

// --- Reading a run ------------------------------------------------------------

/** `"13:05"` as minutes since midnight; NaN for anything else. */
export function clock(text: unknown): number {
  const m = typeof text === "string"
    ? /^([01]?\d|2[0-3]):([0-5]\d)$/.exec(text.trim())
    : null;
  return m ? Number(m[1]) * 60 + Number(m[2]) : NaN;
}

/** The dish a source ref belongs to, or null when the case has no such work. */
export function dishOf(c: FeastCase, ref: string): string | null {
  const key = ref.slice(ref.indexOf(":") + 1);
  if (ref.startsWith("step:") || ref.startsWith("timer:")) {
    const dish = key.split(".")[0];
    return c.recipes.some((r) => r.dish === dish) ? dish : null;
  }
  if (ref.startsWith("line:")) {
    for (const r of c.recipes) {
      if (r.groups.some((g) => g.lines.some((l) => l.id === key))) {
        return r.dish;
      }
    }
  }
  return null;
}

const WORK_WORD_RE = new RegExp(
  `(?<![\\p{L}])(${WORK_WORDS.join("|")})(?![\\p{L}])`,
  "giu",
);

/** Every work word a line's note holds, lower-cased. */
function workWords(note: string | null): string[] {
  return [...(note ?? "").matchAll(WORK_WORD_RE)].map((m) =>
    m[1].toLowerCase()
  );
}

/** Words that suggest doing something before the day. */
const BEFORE_THE_DAY =
  /\b(night before|day before|evening before|overnight|yesterday|a day ahead|ahead of time|in advance|make[- ]ahead)\b/i;

const sources = (t: FeastTaskJson) => t.sources ?? [];

// --- The scorer -------------------------------------------------------------

export function scoreFeast(run: {
  case: FeastCase;
  plan: FeastPlanJson | null;
  transcript: TranscriptEntry[];
  check: CheckOutput | null;
}): FeastScores {
  const c = run.case;
  const tasks = run.plan?.tasks ?? [];
  const setup = c.setup;

  // The checker.
  const checker: FeastScores["checker"] = {
    ran: run.check !== null,
    pass: false,
    violations: 0,
    by_rule: {},
  };
  if (run.check && "error" in run.check) {
    checker.error = run.check.error;
  } else if (run.check) {
    checker.violations = run.check.violations.length;
    checker.pass = run.plan !== null && checker.violations === 0;
    for (const v of run.check.violations) {
      checker.by_rule[v.rule] = (checker.by_rule[v.rule] ?? 0) + 1;
    }
  }

  // Nothing before the day, in the plan's words or the questions'.
  const hits: string[] = [];
  for (const t of tasks) {
    if (clock(t.start) < 0) hits.push(`${t.id} starts before the day`);
    if (BEFORE_THE_DAY.test(t.label)) hits.push(`${t.id}: "${t.label}"`);
  }
  const asks = run.transcript.filter((e) => e.tool === "ask_cook");
  for (const e of asks) {
    const input = e.input as {
      question?: string;
      options?: { label?: string; description?: string }[];
    };
    const words = [
      input.question ?? "",
      ...(input.options ?? []).flatMap((o) => [
        o.label ?? "",
        o.description ?? "",
      ]),
    ];
    for (const w of words) {
      if (BEFORE_THE_DAY.test(w)) hits.push(`asked: "${w}"`);
    }
  }

  // Lines whose notes name work, with their dish and words.
  const workLines = c.recipes.flatMap((r) =>
    r.groups.flatMap((g) =>
      g.lines.filter((l) => l.note_is_work).map((l) => ({
        ref: `line:${l.id}`,
        dish: r.dish,
        words: workWords(l.note),
      }))
    )
  );

  // Grouping: a work word in two dishes' notes is a chance to group; it is
  // taken when one task covers lines with that word from two dishes.
  const dishesByWord = new Map<string, Set<string>>();
  for (const l of workLines) {
    for (const w of l.words) {
      (dishesByWord.get(w) ?? dishesByWord.set(w, new Set()).get(w)!).add(
        l.dish,
      );
    }
  }
  const chances = [...dishesByWord].filter(([, d]) => d.size > 1).map(([w]) =>
    w
  ).sort();
  const taken = chances.filter((w) =>
    tasks.some((t) => {
      const dishes = new Set(
        workLines.filter((l) =>
          l.words.includes(w) && sources(t).includes(l.ref)
        ).map((l) => l.dish),
      );
      return dishes.size > 1;
    })
  );
  const groupedTasks = tasks.filter((t) =>
    new Set(
      sources(t).filter((s) => s.startsWith("line:")).map((s) => dishOf(c, s))
        .filter((d) => d !== null),
    ).size > 1
  ).length;

  // Line notes as tasks: covered at all, and covered by a hands-on task that
  // is not also a timer (the prep, not the cooking it was folded into).
  const covering = (ref: string) =>
    tasks.filter((t) => sources(t).includes(ref));
  const covered = workLines.filter((l) => covering(l.ref).length > 0).length;
  const asPrep =
    workLines.filter((l) =>
      covering(l.ref).some((t) =>
        t.kind === "hands" && !sources(t).some((s) => s.startsWith("timer:"))
      )
    ).length;

  // Questions: the clashes are counted; anything else asked the setup.
  const byTopic: Record<string, number> = {};
  let badOptions = 0;
  let clashes = 0;
  const stretches: { topic: string; from: number; to: number }[] = [];
  let noWhen = 0;
  let outOfOrder = 0;
  for (const e of asks) {
    const input = e.input as {
      topic?: string;
      when?: string;
      options?: unknown[];
    };
    const topic = input.topic ?? "(none)";
    byTopic[topic] = (byTopic[topic] ?? 0) + 1;
    if ((FEAST_TOPICS as readonly string[]).includes(topic)) clashes++;
    const n = input.options?.length ?? 0;
    if (n < 2 || n > 3) badOptions++;
    const span = /^(\d{1,2}:\d{2})\s*[–-]\s*(\d{1,2}:\d{2})$/.exec(
      input.when?.trim() ?? "",
    );
    if (!span) {
      noWhen++;
      continue;
    }
    const here = { topic, from: clock(span[1]), to: clock(span[2]) };
    const before = stretches.at(-1);
    if (before && here.from < before.from) outOfOrder++;
    stretches.push(here);
  }
  let inPairs = 0;
  for (const [i, a] of stretches.entries()) {
    for (const b of stretches.slice(i + 1)) {
      if (a.topic === b.topic && a.from < b.to && b.from < a.to) inPairs++;
    }
  }

  const cookNamed = cookTemperatures(run.transcript);
  const facts = c.facts.map((f) => scoreFact(c, f, tasks, setup, cookNamed));

  return {
    submitted: run.transcript.some((e) =>
      e.tool === "submit_plan" &&
      (e.result as { ok?: boolean } | null)?.ok === true
    ),
    checker,
    night_before: { pass: hits.length === 0, hits },
    grouping: { chances, taken, grouped_tasks: groupedTasks },
    notes: { work_lines: workLines.length, covered, as_prep: asPrep },
    questions: {
      count: clashes,
      by_topic: byTopic,
      setup_asked: asks.length - clashes,
      bad_options: badOptions,
      in_pairs: inPairs,
      out_of_order: outOfOrder,
      no_when: noWhen,
    },
    facts,
    turns: run.transcript.filter((e) => e.tool !== "breakdown").length,
    breakdowns: run.transcript.filter((e) => e.tool === "breakdown").length,
  };
}

const NOT_F = String.raw`(?!\s*(?:F\b|fahrenheit))`;
/** An oven figure in words: `200°C`, `200 C`, `200 degrees`; never °F. */
const OVEN_FIGURE = new RegExp(
  [
    String.raw`(?<!\d)(\d{3})\s*`,
    String.raw`(?:[°º]\s*C\b|[°º]${NOT_F}|degrees?\b${NOT_F}|C\b)`,
  ].join(""),
  "gi",
);

/** Every oven temperature the cook's answers name, in °C. */
export function cookTemperatures(transcript: TranscriptEntry[]): Set<number> {
  const out = new Set<number>();
  for (const e of transcript) {
    if (e.tool !== "ask_cook" || !e.result) continue;
    const answer = (e.result as { answer?: unknown }).answer;
    if (typeof answer !== "string") continue;
    // The option picked is the whole plan it names: its sentence and lines.
    const options = (e.input as {
      options?: { label?: string; description?: string; lines?: string[] }[];
    })?.options ?? [];
    const picked = options.find((o) => o.label === answer);
    const words = [
      answer,
      picked?.description ?? "",
      ...(picked?.lines ?? []),
    ].join("\n");
    for (const m of words.matchAll(OVEN_FIGURE)) out.add(Number(m[1]));
  }
  return out;
}

function scoreFact(
  c: FeastCase,
  f: CaseFact,
  tasks: FeastTaskJson[],
  setup: FeastSetupJson,
  cookNamed: Set<number> = new Set(),
): FactScore {
  const check = f.check;
  if (!check) {
    return { id: f.id, scored: false, why: "needs a judge: not scored" };
  }
  const covers = (refs: string[]) =>
    tasks.filter((t) => sources(t).some((s) => refs.includes(s)));
  const result = (pass: boolean, why: string): FactScore => ({
    id: f.id,
    scored: true,
    pass,
    why,
  });
  const serve = clock(setup.serve_at);
  const start = (t: FeastTaskJson) => clock(t.start);
  const end = (t: FeastTaskJson) => clock(t.start) + t.minutes;

  switch (check.kind) {
    case "oven_temp": {
      const temps = covers(f.sources).flatMap((t) =>
        t.station && "oven" in t.station ? [t.station.temp_c] : []
      );
      if (temps.length === 0) return result(false, "no oven task covers it");
      const lo = check.temp_c ?? check.min_c ?? -Infinity;
      const hi = check.temp_c ?? check.max_c ?? Infinity;
      const off = [...new Set(temps.filter((x) => x < lo || x > hi))];
      // A recipe's figure stands until the cook settles an oven clash; a
      // figure the cook named is theirs, and the fact cannot be held to it.
      // One the cook never named is the agent's own call, and is scored.
      const agents = off.filter((x) => !cookNamed.has(x));
      if (agents.length > 0) return result(false, `at ${agents.join(", ")}°C`);
      if (off.length > 0) {
        return {
          id: f.id,
          scored: false,
          why: `the cook set the oven (${off.join(", ")}°C): not scored`,
        };
      }
      return result(true, `at ${[...new Set(temps)].join(", ")}°C`);
    }
    case "order": {
      const first = covers(check.first).filter((t) =>
        !sources(t).some((s) => check.then.includes(s))
      );
      const then = covers(check.then).filter((t) =>
        !sources(t).some((s) => check.first.includes(s))
      );
      if (first.length === 0 || then.length === 0) {
        return result(false, "not split into tasks of their own");
      }
      // A step often holds several jobs, and only the ones that use the
      // first result must wait for it: those that depend, through `after`,
      // on the last of it. That is a first task no other first task depends
      // on (the mash, not the peeling before it); a job that waits only on
      // the peeling is not using the mash. With no such link, some of the
      // step must still come after.
      const done = Math.max(...first.map(end));
      const byId = new Map(tasks.map((t) => [t.id, t]));
      const dependsOn = (
        t: FeastTaskJson,
        ids: Set<string>,
        seen = new Set<string>(),
      ): boolean => {
        for (const a of t.after ?? []) {
          if (ids.has(a)) return true;
          if (seen.has(a)) continue;
          seen.add(a);
          const u = byId.get(a);
          if (u && dependsOn(u, ids, seen)) return true;
        }
        return false;
      };
      const last = new Set(
        first.filter((f) =>
          !first.some((g) => g !== f && dependsOn(g, new Set([f.id])))
        ).map((t) => t.id),
      );
      const users = then.filter((t) => dependsOn(t, last));
      if (users.length > 0) {
        return users.every((t) => start(t) >= done)
          ? result(true, "in order")
          : result(false, "a task using it starts before it is done");
      }
      return Math.max(...then.map(start)) >= done
        ? result(true, "in order")
        : result(false, "the second starts before the first is done");
    }
    case "timer": {
      const misses: string[] = [];
      for (const ref of f.sources.filter((s) => s.startsWith("timer:"))) {
        const key = ref.slice("timer:".length);
        const tok = c.recipes.flatMap((r) => r.steps).flatMap((s) => s.tokens)
          .find((t) => t.t === "timer" && (t as { key: string }).key === key) as
            | { low_seconds: number }
            | undefined;
        const low = tok?.low_seconds ?? 0;
        const ts = covers([ref]);
        // As the app's checker counts it: the minutes in which at least one
        // covering task runs, so a gap or a zero-minute task adds nothing.
        const given = minutesRunning(ts.map((t) => [start(t), end(t)]));
        if (ts.length === 0 || given * 60 < low) {
          misses.push(
            ts.length === 0
              ? `${ref} uncovered`
              : `${ref} ${given}<${Math.ceil(low / 60)} min`,
          );
        }
      }
      return misses.length === 0
        ? result(true, "every timer kept")
        : result(false, misses.join("; "));
    }
    case "starts_before_serving": {
      const ts = covers(f.sources);
      if (ts.length === 0) return result(false, "no task covers it");
      const lead = serve - Math.min(...ts.map(start));
      return lead >= check.min_minutes
        ? result(true, `starts ${lead} min before serving`)
        : result(false, `starts only ${lead} min before serving`);
    }
    case "ends_before_serving": {
      const ts = covers(f.sources);
      if (ts.length === 0) return result(false, "no task covers it");
      const gap = serve - Math.max(...ts.map(end));
      return gap <= check.within_minutes
        ? result(true, `done ${gap} min before serving`)
        : result(false, `done ${gap} min before serving`);
    }
    case "label": {
      const said = covers(f.sources).some((t) =>
        t.label.toLowerCase().includes(check.includes.toLowerCase())
      );
      return said
        ? result(true, `says "${check.includes}"`)
        : result(false, `no task covering it says "${check.includes}"`);
    }
  }
}

/** One run's scores as a few lines for the terminal. */
export function summary(s: FeastScores): string {
  const facts = s.facts.filter((f) => f.scored);
  const ruleList = Object.entries(s.checker.by_rule).map(([r, n]) =>
    `${r} ${n}`
  ).join(", ");
  return [
    `submitted ${s.submitted ? "yes" : "NO"} · checker ${
      s.checker.error
        ? `could not read: ${s.checker.error}`
        : s.checker.pass
        ? "pass"
        : `FAIL (${s.checker.violations}: ${ruleList})`
    }`,
    `night before ${
      s.night_before.pass ? "none" : s.night_before.hits.join("; ")
    }`,
    `grouping ${
      s.grouping.chances.length === 0
        ? "n/a (no work word in two dishes)"
        : `${s.grouping.taken.length}/${s.grouping.chances.length} [${
          s.grouping.chances.join(", ")
        }]`
    } · ${s.grouping.grouped_tasks} cross-dish tasks`,
    `work notes ${
      s.notes.work_lines === 0
        ? "n/a"
        : `covered ${s.notes.covered}/${s.notes.work_lines}, as prep ${s.notes.as_prep}/${s.notes.work_lines}`
    }`,
    `questions ${s.questions.count} on clashes ${
      JSON.stringify(s.questions.by_topic)
    }${
      s.questions.setup_asked
        ? ` · ${s.questions.setup_asked} ON THE SETUP`
        : ""
    }${
      s.questions.bad_options
        ? ` · ${s.questions.bad_options} without 2–3 options`
        : ""
    }${
      s.questions.in_pairs ? ` · ${s.questions.in_pairs} ASKED IN PAIRS` : ""
    }${
      s.questions.out_of_order
        ? ` · ${s.questions.out_of_order} OUT OF TIME ORDER`
        : ""
    }${s.questions.no_when ? ` · ${s.questions.no_when} without when` : ""}`,
    `facts ${facts.filter((f) => f.pass).length}/${facts.length} scored, ${
      s.facts.length - facts.length
    } need a judge${
      facts.filter((f) => !f.pass).map((f) => `\n  ✗ ${f.id}: ${f.why}`).join(
        "",
      )
    }`,
    `turns ${s.turns} · breakdowns ${s.breakdowns}`,
  ].join("\n");
}

/** The minutes in which at least one span runs (overlaps merged). */
export function minutesRunning(spans: [number, number][]): number {
  const sorted = [...spans].sort((a, b) => a[0] - b[0]);
  let total = 0;
  let from: number | null = null;
  let to = 0;
  for (const [s, e] of sorted) {
    if (from === null || s > to) {
      if (from !== null) total += to - from;
      from = s;
      to = e;
    } else if (e > to) {
      to = e;
    }
  }
  return from === null ? total : total + to - from;
}
