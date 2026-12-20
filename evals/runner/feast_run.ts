// The feast subscription runs (the runbook is `FEAST.md`).
// A Claude Code subagent plays the feast agent with the real prompts and
// tool descriptions, and calls its tools through this helper, which logs
// every call itself: the transcript is the helper's record, not the agent's.
//
//   cd evals    # `deno task feast` is the deno run line, with its permissions
//   deno task feast start <case> --model <id> --effort <level>  # a run dir and its brief
//   deno task feast meal <run>                         # the collation's first turn
//   deno task feast tool <run> <tool> <input.json>     # one tool call; prints its result
//   deno task feast answer <run> <words>               # answers the waiting question
//   deno task feast score <run> [--total-tokens n] [--input-tokens n --output-tokens n]
//
// A run lives in `runs/feast/<case>/<model>-<effort>-<n>/`, which is
// gitignored with the rest of `runs/`: it holds the case's recipes. The paid
// check (`run_feast_live.ts`) saves its runs beside them, as
// `<model>-<effort>-live-<n>/`, through the same tools and scorer.

import {
  breakdownUserTurn,
  collateUserTurn,
  FEAST_BREAKDOWN_PROMPT,
  FEAST_BREAKDOWN_SCHEMA,
  FEAST_COLLATE_PROMPT,
  FEAST_TOOLS,
  type FeastCollateSetup,
} from "../../supabase/functions/_shared/prompts/feast.ts";
import { schemaProblems } from "../../supabase/functions/_shared/json_schema_lite.ts";
import {
  cookAnswer,
  FeastChecks,
  unpassedOption,
} from "../../supabase/functions/_shared/feast_checks.ts";
import {
  bundledFeastDraft,
  type FeastPlanDraft,
} from "../../supabase/functions/feast-plan/domain.ts";
import type {
  AskCookResult,
  Breakdown,
  FeastCheckResult,
  FeastClashJson,
  FeastHoldJson,
  FeastPlanJson,
  FeastSetupJson,
  FeastViolationJson,
} from "../../supabase/functions/_shared/feast_types.ts";
import { type FeastCase, scriptAnswer } from "./feast_case.ts";
import { priceRow, usd } from "./pricing.ts";
import {
  type CheckOutput,
  scoreFeast,
  summary,
  type TranscriptEntry,
} from "./score_feast.ts";

const EVALS = new URL("../", import.meta.url);
const APP = new URL("../../app/", import.meta.url);
const CASES = new URL("datasets/feast/", EVALS);
const RUNS = new URL("runs/feast/", EVALS);

/** The exit code that tells the agent to stop and hand a question back. */
const ASK_A_PERSON = 3;

function die(why: string): never {
  console.error(`feast_run: ${why}`);
  Deno.exit(2);
}

function flag(args: string[], name: string): string | undefined {
  const i = args.indexOf(`--${name}`);
  return i < 0 ? undefined : args[i + 1];
}

async function readJson<T>(url: URL): Promise<T> {
  return JSON.parse(await Deno.readTextFile(url)) as T;
}

async function writeJson(url: URL, value: unknown): Promise<void> {
  await Deno.writeTextFile(url, JSON.stringify(value, null, 2) + "\n");
}

function runDir(arg: string | undefined): URL {
  if (!arg) die("name a run directory");
  const abs = arg.startsWith("/") ? arg : `${Deno.cwd()}/${arg}`;
  return new URL(`file://${abs.replace(/\/?$/, "/")}`);
}

export interface RunInfo {
  case: string;
  model: string;
  effort: string;
  n: number;
  started: string;
  rev: string | null;
  prompt_sha: string;
  finished?: string;
  reported?: Record<string, number>;
  cost?: Record<string, unknown>;
  /** A paid run (`run_feast_live.ts`): what it was billed, call by call. */
  live?: boolean;
  billed?: Record<string, unknown>;
}

async function sha256(text: string): Promise<string> {
  const bytes = new TextEncoder().encode(text);
  const hash = await crypto.subtle.digest("SHA-256", bytes);
  return [...new Uint8Array(hash)].map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

/** The prompts and tools a run was given, as one hash: runs on different
 *  prompts are not compared. */
export function promptText(): string {
  return JSON.stringify([
    FEAST_BREAKDOWN_PROMPT,
    FEAST_BREAKDOWN_SCHEMA,
    FEAST_COLLATE_PROMPT,
    FEAST_TOOLS,
  ]);
}

async function gitRev(): Promise<string | null> {
  try {
    const out = await new Deno.Command("git", {
      args: ["rev-parse", "--short", "HEAD"],
      cwd: EVALS,
      stdout: "piped",
      stderr: "null",
    }).output();
    return out.success ? new TextDecoder().decode(out.stdout).trim() : null;
  } catch {
    return null;
  }
}

/** The recipe the breakdown reads: the case's own, and the work it owes.
 *  `recipe` and `owed` are what the adapter is handed; `turn` is the user
 *  turn it builds from them. */
export function recipeTurns(c: FeastCase): {
  dish: string;
  recipe: Record<string, unknown>;
  owed: string[];
  turn: string;
}[] {
  return c.recipes.map((r) => {
    const { recipe_id: _, ...recipe } = r;
    const owed = c.setup.required_sources.filter((s) =>
      s.slice(s.indexOf(":") + 1).startsWith(`${r.dish}.`) ||
      r.groups.some((g) => g.lines.some((l) => s === `line:${l.id}`))
    );
    return {
      dish: r.dish,
      recipe,
      owed,
      turn: breakdownUserTurn(recipe, owed),
    };
  });
}

/** The setup as the collation's first turn carries it: whole, as the app
 *  sends it, without the checker's own extras. */
export function collateSetup(c: FeastCase): FeastCollateSetup {
  return {
    serve_at: c.setup.serve_at,
    kitchen: c.setup.kitchen,
    cooks: c.setup.cooks,
    dishes: c.setup.dishes,
    required_sources: c.setup.required_sources,
  };
}

/** The subagent's whole brief. */
export function brief(c: FeastCase, dir: string, evalsDir: string): string {
  const R =
    `cd ${evalsDir} && deno run --allow-read --allow-write --allow-run=dart,git runner/feast_run.ts`;
  const tools = FEAST_TOOLS.map((t) =>
    `### ${t.name}\n\n${t.description}\n\n\`\`\`json\n${
      JSON.stringify(t.input_schema, null, 2)
    }\n\`\`\``
  ).join("\n\n");
  const recipes = recipeTurns(c).map((r) =>
    `### ${r.dish}\n\n\`\`\`json\n${r.turn}\n\`\`\``
  ).join("\n\n");
  return `# Feast eval run: you are the feast agent

You play the agent behind the app's Feast feature, for an eval of it. Act as
that agent would through the API: the system prompts and tools below are the
real ones. Work only through the commands below. Do not open any other file
in the repo (not the case, not the runner, not the checker), and write only
inside \`${dir}work/\`.

## Phase 1: the breakdowns

For each recipe below, act as this system prompt says, on that recipe alone.

<system>
${FEAST_BREAKDOWN_PROMPT}
</system>

Your answer for one recipe is JSON keeping this schema:

\`\`\`json
${JSON.stringify(FEAST_BREAKDOWN_SCHEMA, null, 2)}
\`\`\`

Write it to \`${dir}work/breakdown-<dish>.json\` and save it:

    ${R} tool ${dir} breakdown ${dir}work/breakdown-<dish>.json

Fix and save again if it prints problems.

${recipes}

## Phase 2: the collation

Now act as this system prompt says, with the tools below.

<system>
${FEAST_COLLATE_PROMPT}
</system>

The first user turn is printed by:

    ${R} meal ${dir}

To call a tool, write its input JSON to \`${dir}work/<n>-<tool>.json\`
(n counts up from 1) and run:

    ${R} tool ${dir} <tool> ${dir}work/<n>-<tool>.json

What it prints is the tool's result. Call one tool at a time.

**When ask_cook exits with code ${ASK_A_PERSON}** it prints \`{"pending": true, …}\`:
the question is for a person. End your turn at once with only the line
\`ASK_COOK <the input JSON you sent>\`. You will be resumed with the answer,
as the tool's result.

${tools}

## Ending

Stop when submit_plan returns \`{"ok": true}\`. End with one line:
\`SUBMITTED\`, or \`GAVE UP: <why>\` if you cannot reach a plan that passes.
`;
}

async function nextRun(caseId: string, stem: string): Promise<number> {
  let n = 1;
  try {
    for await (const e of Deno.readDir(new URL(`${caseId}/`, RUNS))) {
      const m = new RegExp(`^${stem}-(\\d+)$`).exec(e.name);
      if (m) n = Math.max(n, Number(m[1]) + 1);
    }
  } catch (e) {
    if (!(e instanceof Deno.errors.NotFound)) throw e;
  }
  return n;
}

export async function loadRun(dir: URL) {
  const info = await readJson<RunInfo>(new URL("run.json", dir));
  const c = await readJson<FeastCase>(new URL(`${info.case}.json`, CASES));
  const transcript = await readJson<TranscriptEntry[]>(
    new URL("transcript.json", dir),
  );
  return { info, c, transcript };
}

/**
 * Each breakdown task's hold, prep mark and oven figure, by its id, with the
 * refs it cites: what the checker holds a plan's holds and dry prep to, and
 * how it knows a dish moved off its recipe's figure. The
 * breakdown read one recipe blind to the meal, so these are the recipe's,
 * never the collation's to change. A breakdown saved before the prep mark
 * reads as not prep, leaving only the line notes held as prep.
 */
export function holdsFromBreakdowns(
  breakdowns: Breakdown[],
): Record<string, FeastHoldJson> {
  const out: Record<string, FeastHoldJson> = {};
  for (const b of breakdowns) {
    for (const t of b.tasks) {
      out[t.id] = {
        holds_minutes: t.holds_minutes,
        sources: [...t.sources],
        prep: t.prep === true,
        ...(t.place === "oven" && t.temp_c != null ? { temp_c: t.temp_c } : {}),
      };
    }
  }
  return out;
}

/** The breakdowns a run saved, one per dish it has one for. */
async function savedBreakdowns(c: FeastCase, dir: URL): Promise<Breakdown[]> {
  const out: Breakdown[] = [];
  for (const r of c.recipes) {
    try {
      out.push(
        await readJson<Breakdown>(new URL(`breakdowns/${r.dish}.json`, dir)),
      );
    } catch (e) {
      if (!(e instanceof Deno.errors.NotFound)) throw e;
    }
  }
  return out;
}

/** The setup a plan is checked against: the case's, and the holds from the
 *  run's own breakdowns. */
async function checkSetup(c: FeastCase, dir: URL): Promise<FeastSetupJson> {
  const setup = structuredClone(c.setup) as FeastSetupJson;
  setup.holds = holdsFromBreakdowns(await savedBreakdowns(c, dir));
  return setup;
}

/** The app's checker on [plan], as `feast_check --json` reports it. */
export async function runChecker(
  setup: FeastSetupJson,
  plan: unknown,
): Promise<CheckOutput> {
  const child = new Deno.Command("dart", {
    args: ["run", "tool/feast_check.dart", "--json", "-"],
    cwd: APP,
    stdin: "piped",
    stdout: "piped",
    stderr: "piped",
  }).spawn();
  const writer = child.stdin.getWriter();
  await writer.write(new TextEncoder().encode(JSON.stringify({ setup, plan })));
  await writer.close();
  const out = await child.output();
  const text = new TextDecoder().decode(out.stdout).trim();
  if (out.code === 2) return JSON.parse(text) as { error: string };
  if (out.code !== 0 && out.code !== 1) {
    throw new Error(
      `feast_check failed: ${new TextDecoder().decode(out.stderr)}`,
    );
  }
  const read = JSON.parse(text) as {
    violations: FeastViolationJson[];
    clashes: FeastClashJson[];
  };
  return { violations: read.violations, clashes: read.clashes };
}

/** The checks of a run: code's draft, `c1`, then its transcript's
 *  `check_plan` calls in order. What a patch, a submit by id and an
 *  option's check name. */
export function transcriptChecks(
  transcript: TranscriptEntry[],
  draft?: unknown,
): FeastChecks {
  return FeastChecks.replay(
    transcript.filter((e) => e.tool === "check_plan").map((e) => e.input),
    draft,
  );
}

/**
 * The plan of the last `check_plan` or `submit_plan` in [transcript], a
 * patch applied and a check's id read, or code's [draft] when there is
 * none: the run's best plan when it never submitted one.
 */
export function lastPlan(
  transcript: TranscriptEntry[],
  draft?: unknown,
): FeastPlanJson | null {
  const checks = FeastChecks.replay([], draft);
  let last = (checks.plan("c1") ?? null) as FeastPlanJson | null;
  for (const e of transcript) {
    if (e.tool !== "check_plan" && e.tool !== "submit_plan") continue;
    const read = e.tool === "check_plan"
      ? checks.add(e.input)
      : checks.submitted(e.input);
    if (!("error" in read)) last = read.plan as unknown as FeastPlanJson;
  }
  return last;
}

/** check_plan and submit_plan, as the app answers them. */
async function checkTool(
  c: FeastCase,
  dir: URL,
  plan: unknown,
): Promise<FeastCheckResult> {
  const setup = await checkSetup(c, dir);
  const out = await runChecker(setup, plan);
  if ("error" in out) return { ok: false, error: out.error };
  return out.violations.length === 0
    ? { ok: true, violations: [], clashes: [] }
    : { ok: false, violations: out.violations, clashes: out.clashes ?? [] };
}

/** What one tool call came to: its result, or a question for a person. */
export type ToolOutcome = { result: unknown } | { pending: true };

/**
 * One tool call of a run, as the app would answer it: validated, logged to
 * `transcript.json`, and its side effects saved (a breakdown, the submitted
 * plan). `ask_cook` is answered from the case's script; with no scripted
 * answer the question is logged as waiting and the outcome is `pending`.
 * Shared by the subscription helper's `tool` command and the paid check.
 */
export async function callTool(
  dir: URL,
  name: string,
  input: unknown,
): Promise<ToolOutcome> {
  const { c, transcript } = await loadRun(dir);
  const pending = transcript.find((e) => e.result === null);
  if (pending) {
    throw new Error("a question is waiting for its answer (feast_run answer)");
  }
  const log = async (result: unknown) => {
    transcript.push({
      tool: name as TranscriptEntry["tool"],
      input,
      result,
    });
    await writeJson(new URL("transcript.json", dir), transcript);
  };

  switch (name) {
    case "breakdown": {
      const problems = schemaProblems(FEAST_BREAKDOWN_SCHEMA, input);
      const dish = (input as { dish?: string }).dish;
      if (!c.recipes.some((r) => r.dish === dish)) {
        problems.push(`$.dish: not a dish of this meal: ${dish}`);
      }
      const result = problems.length ? { ok: false, problems } : { ok: true };
      await log(result);
      if (problems.length === 0) {
        await Deno.mkdir(new URL("breakdowns/", dir), { recursive: true });
        await writeJson(new URL(`breakdowns/${dish}.json`, dir), input);
      }
      return { result };
    }
    case "ask_cook": {
      const def = FEAST_TOOLS.find((t) => t.name === "ask_cook")!;
      const problems = schemaProblems(def.input_schema, input);
      const n = (input as { options?: unknown[] }).options?.length ?? 0;
      if (n < 2 || n > 4) problems.push(`$.options: ${n}, not 2 to 4`);
      const checks = transcriptChecks(transcript, await savedDraft(dir));
      const named = checks.optionChecks(input);
      if ("error" in named) {
        problems.push(named.error);
      } else {
        const passes = new Map<string, boolean>();
        for (const id of new Set(named.checks.filter((c) => c !== ""))) {
          passes.set(id, (await checkTool(c, dir, checks.plan(id))).ok);
        }
        const refused = unpassedOption(
          input,
          named.checks,
          (id) => passes.get(id) === true,
        );
        if (refused) problems.push(refused);
      }
      if (problems.length) {
        const result = { error: problems.join("; ") };
        await log(result);
        return { result };
      }
      const topic = (input as { topic: string }).topic;
      const asked = transcript.filter((e) =>
        e.tool === "ask_cook" &&
        (e.input as { topic?: string }).topic === topic
      ).length;
      const scripted = scriptAnswer(c, topic, asked);
      if (!scripted) {
        await log(null);
        return { pending: true };
      }
      const result: AskCookResult = cookAnswer(scripted.answer, input);
      await log(result);
      return { result };
    }
    case "check_plan":
    case "submit_plan": {
      const checks = transcriptChecks(transcript, await savedDraft(dir));
      const read = name === "check_plan"
        ? checks.add(input)
        : checks.submitted(input);
      if ("error" in read) {
        const result = { ok: false, error: read.error };
        await log(result);
        return { result };
      }
      const checked = await checkTool(c, dir, read.plan);
      const result = read.check ? { check: read.check, ...checked } : checked;
      if (name === "submit_plan" && result.ok) {
        await writeJson(new URL("plan.json", dir), read.plan);
        (result as { saved?: boolean }).saved = true;
      }
      await log(result);
      return { result };
    }
    default:
      throw new Error(`no tool ${name}`);
  }
}

async function tool(args: string[]) {
  const dir = runDir(args[0]);
  const name = args[1];
  const file = args[2] ?? die("name the input file");
  const input = JSON.parse(await Deno.readTextFile(file));
  let outcome: ToolOutcome;
  try {
    outcome = await callTool(dir, name, input);
  } catch (e) {
    die(e instanceof Error ? e.message : String(e));
  }
  if ("pending" in outcome) {
    console.log(JSON.stringify({
      pending: true,
      note: "This question is for a person. Stop and hand it back.",
    }));
    Deno.exit(ASK_A_PERSON);
  }
  console.log(JSON.stringify(outcome.result));
}

async function answer(args: string[]) {
  const dir = runDir(args[0]);
  const words = args[1] ?? die("give the cook's answer");
  const { transcript } = await loadRun(dir);
  const pending = transcript.find((e) => e.result === null);
  if (!pending) die("no question is waiting");
  const result: AskCookResult = cookAnswer(words, pending.input);
  pending.result = result;
  await writeJson(new URL("transcript.json", dir), transcript);
  // What the orchestrator relays to the agent, as the tool's result.
  console.log(JSON.stringify(result));
}

/** What a reported token count costs, as a range when only a total is known. */
export function priceReported(
  model: string,
  reported: { total?: number; input?: number; output?: number },
): Record<string, unknown> {
  const row = priceRow(model);
  if (!row) return { usd: null, why: `no pricing row for ${model}` };
  const caveat =
    "A subagent's count includes Claude Code's own instructions and tools, " +
    "so it overstates input; output (thinking included) is the closer guide.";
  if (reported.input !== undefined && reported.output !== undefined) {
    const usdIn = reported.input / 1e6 * row.usd_per_mtok_input;
    const usdOut = reported.output / 1e6 * row.usd_per_mtok_output;
    return {
      usd_input: usdIn,
      usd_output: usdOut,
      usd_total: usdIn + usdOut,
      priced_with: row,
      caveat,
    };
  }
  if (reported.total !== undefined) {
    return {
      usd_low: reported.total / 1e6 * row.usd_per_mtok_input,
      usd_high: reported.total / 1e6 * row.usd_per_mtok_output,
      priced_with: row,
      caveat: `${caveat} Only a total was reported: low prices it all as ` +
        "input, high all as output.",
    };
  }
  return { usd: null, why: "no tokens reported" };
}

/**
 * Scores a saved run and writes `check.json`, `scores.json` and the run's
 * `finished` (and anything in [extra]) to `run.json`. Returns the summary
 * lines. Shared by `score` and the paid check.
 */
export async function scoreRun(
  dir: URL,
  extra: Partial<RunInfo> = {},
): Promise<
  { info: RunInfo; scores: ReturnType<typeof scoreFeast>; text: string }
> {
  const { info: saved, c, transcript } = await loadRun(dir);
  let plan: FeastPlanJson | null = null;
  try {
    plan = await readJson<FeastPlanJson>(new URL("plan.json", dir));
  } catch (e) {
    if (!(e instanceof Deno.errors.NotFound)) throw e;
    // Never submitted: score the last plan it checked, as the app would show
    // its best plan with what still clashes.
    plan = lastPlan(transcript, await savedDraft(dir));
  }
  const check = plan === null
    ? null
    : await runChecker(await checkSetup(c, dir), plan);
  const scores = scoreFeast({ case: c, plan, transcript, check });
  const info: RunInfo = {
    ...saved,
    ...extra,
    finished: new Date().toISOString(),
  };
  await writeJson(new URL("run.json", dir), info);
  await writeJson(new URL("check.json", dir), check);
  await writeJson(new URL("scores.json", dir), scores);
  const text = `${info.case} · ${info.model} · ${info.effort} · run ${
    info.live ? "live " : ""
  }${info.n}\n${summary(scores)}`;
  return { info, scores, text };
}

async function score(args: string[]) {
  const dir = runDir(args[0]);
  const num = (name: string) => {
    const v = flag(args, name);
    return v === undefined ? undefined : Number(v);
  };
  const reported = Object.fromEntries(
    Object.entries({
      total: num("total-tokens"),
      input: num("input-tokens"),
      output: num("output-tokens"),
      tool_uses: num("tool-uses"),
      duration_ms: num("duration-ms"),
    }).filter(([, v]) => v !== undefined),
  ) as Record<string, number>;
  const extra: Partial<RunInfo> = {};
  if (Object.keys(reported).length) extra.reported = reported;
  if (reported.total !== undefined || reported.output !== undefined) {
    const { info } = await loadRun(dir);
    extra.cost = priceReported(info.model, reported);
  }
  const { info, text } = await scoreRun(dir, extra);
  console.log(text);
  const cost = info.cost as
    | { usd_low?: number; usd_high?: number; usd_total?: number }
    | undefined;
  if (cost?.usd_total !== undefined) {
    console.log(`cost ${usd(cost.usd_total)} (overstated: see run.json)`);
  } else if (cost?.usd_low !== undefined) {
    console.log(
      `cost ${usd(cost.usd_low)}–${
        usd(cost.usd_high!)
      } (overstated: see run.json)`,
    );
  }
}

/**
 * Makes a run's directory and its `run.json` and empty transcript. A paid
 * run's directory is `<model>-<effort>-live-<n>/`, numbered apart from the
 * subscription runs, and has no brief: no subagent reads one.
 */
export async function startRun(
  caseId: string,
  model: string,
  effort: string,
  opts: { live?: boolean } = {},
): Promise<{ dir: URL; info: RunInfo; c: FeastCase }> {
  if (!/^[a-z0-9-]+$/.test(model) || !/^[a-z]+$/.test(effort)) {
    throw new Error("--model and --effort are plain ids");
  }
  const c = await readJson<FeastCase>(new URL(`${caseId}.json`, CASES));
  const stem = `${model}-${effort}${opts.live ? "-live" : ""}`;
  const n = await nextRun(caseId, stem);
  const dir = new URL(`${caseId}/${stem}-${n}/`, RUNS);
  await Deno.mkdir(new URL("work/", dir), { recursive: true });
  const info: RunInfo = {
    case: caseId,
    model,
    effort,
    n,
    started: new Date().toISOString(),
    rev: await gitRev(),
    prompt_sha: await sha256(promptText()),
    ...(opts.live ? { live: true } : {}),
  };
  await writeJson(new URL("run.json", dir), info);
  await writeJson(new URL("transcript.json", dir), []);
  if (!opts.live) {
    await Deno.writeTextFile(
      new URL("brief.md", dir),
      brief(c, dir.pathname, EVALS.pathname),
    );
  }
  return { dir, info, c };
}

async function start(args: string[]) {
  const caseId = args[0] ?? die("name a case");
  const model = flag(args, "model") ?? die("give --model");
  const effort = flag(args, "effort") ?? die("give --effort");
  if (!priceRow(model)) {
    console.error(`feast_run: ${model} has no pricing row; its cost reads n/a`);
  }
  try {
    const { dir } = await startRun(caseId, model, effort);
    console.log(dir.pathname);
  } catch (e) {
    die(e instanceof Error ? e.message : String(e));
  }
}

/** Code's draft plan the run's first turn carried (`draft.json`), or
 *  undefined before there is one. */
async function savedDraft(dir: URL): Promise<unknown> {
  try {
    return (await readJson<FeastPlanDraft>(new URL("draft.json", dir))).plan;
  } catch (e) {
    if (e instanceof Deno.errors.NotFound) return undefined;
    throw e;
  }
}

/**
 * The collation's first user turn, from the run's saved breakdowns: the
 * app's, code's draft in it (the bundle's, checked as `c1` against the setup
 * `check_plan` uses), which is saved as `draft.json`.
 */
export async function mealTurn(dir: URL): Promise<string> {
  const { c } = await loadRun(dir);
  const breakdowns = [];
  for (const r of c.recipes) {
    try {
      breakdowns.push(
        await readJson(new URL(`breakdowns/${r.dish}.json`, dir)),
      );
    } catch (e) {
      if (e instanceof Deno.errors.NotFound) {
        throw new Error(`no breakdown saved for ${r.dish} yet`);
      }
      throw e;
    }
  }
  const draft = bundledFeastDraft(await checkSetup(c, dir), breakdowns);
  await writeJson(new URL("draft.json", dir), draft);
  return collateUserTurn({
    title: c.title,
    day: c.day,
    servings: c.servings.target,
    setup: collateSetup(c),
    breakdowns,
    draft,
  });
}

async function meal(args: string[]) {
  try {
    console.log(await mealTurn(runDir(args[0])));
  } catch (e) {
    die(e instanceof Error ? e.message : String(e));
  }
}

if (import.meta.main) {
  const [command, ...rest] = Deno.args;
  switch (command) {
    case "start":
      await start(rest);
      break;
    case "meal":
      await meal(rest);
      break;
    case "tool":
      await tool(rest);
      break;
    case "answer":
      await answer(rest);
      break;
    case "score":
      await score(rest);
      break;
    default:
      die("usage: feast_run.ts start|meal|tool|answer|score …");
  }
}
