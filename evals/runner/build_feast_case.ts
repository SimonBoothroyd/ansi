// Builds a feast case (exec plan 0070) from a household's own recipe rows.
//
// It reads the cloud database READ-ONLY through the linked `supabase` CLI
// (`db query --remote --read-only`), so it needs no key of its own and can
// write nothing there. The case it writes holds recipe text, so it lands in
// `datasets/feast/`, which is gitignored: only this script and the contract
// (`datasets/feast/_SCHEMA.md`) are tracked.
//
//   cd evals
//   deno run --allow-run=supabase --allow-read --allow-write \
//     runner/build_feast_case.ts --household <uuid> --id <case> \
//     --title "<meal>" --day <yyyy-mm-dd> \
//     [--set-by <recipe uuid> | --servings <n>] \
//     [--serve-at <hh:mm>] [--kitchen '<json>'] [--cooks <n>] \
//     <recipe uuid>...
//
// The recipes are listed in the order the meal shows them. `--set-by` names
// the dish made whole: its own servings set every other dish's. The setup is
// whole, as the app sends it: `--serve-at` (the feast's time to eat),
// `--kitchen` (the home's, `{"ovens": [{"id", "name", "shelves"}],
// "hob_rings"}`) and `--cooks` (the feast's count, 1 to 4; nobody is named).
// A new case needs all three; a rebuild keeps the old file's unless given (an
// old file's named cooks become their count). Writes `datasets/feast/<case>.json`. Rebuilding keeps what was
// written by hand in the old file (rulings, facts, the cook script and the
// setup), and `feast_case.test.ts` then says if a fact cites a step that is
// no longer there.

import {
  caseProblems,
  type FeastCase,
  type RecipeRows,
  recipesFromRows,
} from "./feast_case.ts";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const REPO = new URL("../../", import.meta.url);

function usage(why: string): never {
  console.error(`build_feast_case: ${why}`);
  console.error(
    "usage: build_feast_case.ts --household <uuid> --id <case> --title <meal> " +
      "--day <yyyy-mm-dd> [--set-by <recipe uuid> | --servings <n>] " +
      "[--serve-at <hh:mm>] [--kitchen <json>] [--cooks <n>] <recipe uuid>...",
  );
  Deno.exit(2);
}

function parseArgs(args: string[]) {
  const flags: Record<string, string> = {};
  const ids: string[] = [];
  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (a.startsWith("--")) {
      const v = args[++i];
      if (v === undefined) usage(`${a} needs a value`);
      flags[a.slice(2)] = v;
    } else ids.push(a);
  }
  const household = flags["household"] ?? usage("no --household");
  const id = flags["id"] ?? usage("no --id");
  if (!/^[a-z0-9-]+$/.test(id)) usage("--id is lower-case words and dashes");
  const day = flags["day"] ?? usage("no --day");
  if (!/^\d{4}-\d{2}-\d{2}$/.test(day)) usage("--day is yyyy-mm-dd");
  const setBy = flags["set-by"] ?? null;
  const servings = flags["servings"] ? Number(flags["servings"]) : null;
  if ((setBy === null) === (servings === null)) {
    usage("give one of --set-by and --servings");
  }
  if (servings !== null && !(servings > 0)) usage("--servings is a number");
  if (ids.length === 0) usage("no recipes");
  for (const u of [household, ...ids, ...(setBy ? [setBy] : [])]) {
    // Every id goes into the SQL text, so nothing but a uuid may.
    if (!UUID.test(u)) usage(`not a uuid: ${u}`);
  }
  if (setBy !== null && !ids.includes(setBy)) {
    usage("--set-by is one of the recipes");
  }
  const count = (v: string | undefined) => {
    if (v === undefined) return undefined;
    const n = Number(v);
    if (!Number.isInteger(n) || n < 1 || n > 4) {
      usage("--cooks is how many are cooking, 1 to 4");
    }
    return n;
  };
  const json = (name: string) => {
    const v = flags[name];
    if (v === undefined) return undefined;
    try {
      return JSON.parse(v);
    } catch {
      usage(`--${name} is JSON`);
    }
  };
  return {
    serveAt: flags["serve-at"] as string | undefined,
    kitchen: json("kitchen") as FeastCase["setup"]["kitchen"] | undefined,
    cooks: count(flags["cooks"]),
    household,
    id,
    title: flags["title"] ?? usage("no --title"),
    day,
    setBy,
    servings,
    ids,
  };
}

/**
 * The share page's rows (`supabase/functions/share-recipe/payload.ts`),
 * trimmed to what a cook plans from, for several recipes of one household.
 */
export function rowsSql(household: string, ids: string[]): string {
  const list = ids.map((i) => `'${i}'`).join(", ");
  return `
with ids as (
  select r.id from recipe r
   where r.household_id = '${household}'
     and r.deleted_at is null
     and r.id in (${list})
)
select json_build_object(
  'recipes', (
    select coalesce(json_agg(json_build_object(
      'id', r.id, 'title', r.title, 'servings_base', r.servings_base,
      'steps', r.steps)), '[]'::json)
      from recipe r join ids on ids.id = r.id
  ),
  'groups', (
    select coalesce(json_agg(json_build_object(
      'id', g.id, 'recipe_id', g.recipe_id, 'name', g.name,
      'sort_order', g.sort_order
    ) order by g.sort_order, g.created_at), '[]'::json)
      from ingredient_group g join ids on ids.id = g.recipe_id
     where g.deleted_at is null and g.household_id = '${household}'
  ),
  'lines', (
    select coalesce(json_agg(json_build_object(
      'id', li.id, 'group_id', li.group_id,
      'ingredient', ing.canonical_name,
      'quantity', li.quantity, 'unit', li.unit, 'note', li.note,
      'optional', li.optional, 'measure_label', im.label,
      'sub_recipe_id', li.sub_recipe_id, 'sub_title', sub.title,
      'recipe_measure_id', li.recipe_measure_id
    ) order by li.sort_order, li.created_at), '[]'::json)
      from recipe_line_item li
      join ingredient_group g
        on g.id = li.group_id and g.deleted_at is null
      join ids on ids.id = g.recipe_id
      left join ingredient ing
        on ing.id = li.ingredient_id and ing.household_id = li.household_id
      left join ingredient_measure im
        on im.id = li.measure_id and im.deleted_at is null
      left join recipe sub
        on sub.id = li.sub_recipe_id and sub.deleted_at is null
       and sub.household_id = li.household_id
     where li.deleted_at is null and li.household_id = '${household}'
  ),
  'recipe_measures', (
    select coalesce(json_agg(json_build_object(
      'id', rm.id, 'recipe_id', rm.recipe_id, 'label', rm.label,
      'amount', rm.amount, 'unit', rm.unit)), '[]'::json)
      from recipe_measure rm join ids on ids.id = rm.recipe_id
     where rm.deleted_at is null
  )
)::text as payload`;
}

async function readRows(sql: string): Promise<RecipeRows> {
  const out = await new Deno.Command("supabase", {
    args: [
      "db",
      "query",
      "--remote",
      "--read-only",
      "--output-format",
      "json",
      sql,
    ],
    cwd: REPO,
    stdout: "piped",
    stderr: "piped",
  }).output();
  if (!out.success) {
    throw new Error(
      `supabase db query failed: ${new TextDecoder().decode(out.stderr)}`,
    );
  }
  const body = JSON.parse(new TextDecoder().decode(out.stdout)) as {
    rows: { payload: string }[];
  };
  const payload = body.rows?.[0]?.payload;
  if (typeof payload !== "string") {
    throw new Error("the query returned no rows");
  }
  return JSON.parse(payload) as RecipeRows;
}

async function readOld(path: URL): Promise<FeastCase | null> {
  try {
    return JSON.parse(await Deno.readTextFile(path)) as FeastCase;
  } catch (e) {
    if (e instanceof Deno.errors.NotFound) return null;
    throw e;
  }
}

if (import.meta.main) {
  const a = parseArgs(Deno.args);
  const rows = await readRows(rowsSql(a.household, a.ids));
  const setter = a.setBy === null
    ? null
    : rows.recipes.find((r) => r.id === a.setBy);
  if (a.setBy !== null && !setter) usage(`--set-by ${a.setBy} was not found`);
  const servings = setter ? Number(setter.servings_base) : a.servings!;
  const { recipes, required, timers } = recipesFromRows(
    rows,
    a.ids,
    servings,
  );

  const out = new URL(`../datasets/feast/${a.id}.json`, import.meta.url);
  const old = await readOld(out);
  const serveAt = a.serveAt ?? old?.setup.serve_at ??
    usage("a new case needs --serve-at");
  const kitchen = a.kitchen ?? old?.setup.kitchen ??
    usage("a new case needs --kitchen");
  // A case from before cooks were a count named each one: keep how many.
  const oldCooks: unknown = old?.setup.cooks;
  const cooks = a.cooks ??
    (Array.isArray(oldCooks) ? oldCooks.length : old?.setup.cooks) ??
    usage("a new case needs --cooks");

  const c: FeastCase = {
    id: a.id,
    title: a.title,
    day: a.day,
    rulings: old?.rulings ?? [],
    servings: {
      set_by: setter
        ? recipes.find((r) => r.recipe_id === setter.id)!.dish
        : null,
      target: servings,
    },
    recipes,
    setup: {
      serve_at: serveAt,
      kitchen,
      cooks,
      dishes: recipes.map((r) => ({ id: r.dish, title: r.title })),
      required_sources: required,
      timers,
    },
    facts: old?.facts ?? [],
    cook_script: old?.cook_script ?? [],
  };

  await Deno.mkdir(new URL(".", out), { recursive: true });
  await Deno.writeTextFile(out, JSON.stringify(c, null, 2) + "\n");
  console.log(`wrote ${out.pathname}`);
  for (const r of recipes) {
    const lines = r.groups.flatMap((g) => g.lines);
    const timers = r.steps.flatMap((s) => s.tokens).filter((t) =>
      t.t === "timer"
    );
    console.log(
      `  ${r.dish}: ${r.steps.length} steps, ${timers.length} timers, ` +
        `${lines.length} lines (${
          lines.filter((l) => l.note_is_work).length
        } with work), ×${r.scale}`,
    );
  }
  const problems = caseProblems(c);
  for (const p of problems) console.log(`  ! ${p}`);
  if (problems.length > 0) Deno.exitCode = 1;
}
