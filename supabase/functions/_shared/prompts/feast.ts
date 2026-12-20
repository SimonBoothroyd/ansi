// The feast door's prompts, tools and schemas.
//
// Two passes. The breakdown turns one recipe into tasks, under a structured
// output (`FEAST_BREAKDOWN_SCHEMA`); it is cached per recipe, so it sees one
// recipe and nothing of the meal. The collation places every dish's tasks in
// one kitchen with three tools: `ask_cook` (the question sheet), `check_plan`
// (the app's checker, `app/tool/feast_check.dart`) and `submit_plan`.
//
// The setup (the kitchen, how many are cooking, the time to eat) arrives
// whole in the collation's first turn, with code's draft of the plan
// (`feast_plan_draft.dart`) already checked as `c1`, so the model works only in
// patches and `ask_cook` is only for clashes: one question for each stretch
// of the day the checker gathers them into, earliest first, each option a
// whole plan for the stretch that has passed.
//
// The model plans; the app checks. The rules a plan keeps are the Dart
// checker's, so the prompt names them only so the model aims at them; the
// checker is what holds them. The system blocks and the tool list do not vary
// between feasts, so they are the cache prefix; the meal rides in the user
// turn (`breakdownUserTurn`, `collateUserTurn`).

import type { FeastSetupJson } from "../feast_types.ts";
import { FEAST_TOPICS } from "../feast_types.ts";

export const FEAST_BREAKDOWN_PROMPT =
  `You break one recipe into the tasks a cook does on the day. A later step \
places every dish's tasks on one timeline in one kitchen; your part is this \
recipe's list.

<recipe>
The user turn is the recipe as JSON. Its lines are already scaled to the \
servings it is cooked at, each with its note. Its steps each have a key and \
tokens: text, chips naming lines, timers (a key and a range in seconds) and \
amounts (qty_scaled is the amount at these servings). required_sources lists \
the work the tasks must cover.
</recipe>

<tasks>
- A task is one job for one pair of hands, or one stretch of cooking or \
waiting. A step often holds several jobs: split them.
- A line whose note names work (chopped, peeled, cooked and mashed) is a task \
before the step that uses it. Lines needing the same job may share one.
- Every entry in required_sources is in some task's sources: step:<key>, \
timer:<key>, line:<id>.
- Every task cites the step, line or timer it comes from. A task a step \
implies without naming it, such as lining a sheet, cites that step.
- A timer is its own task lasting the timer's range, citing timer:<key>. It is \
passive unless the step keeps the cook busy (stirring).
- kind: hands takes a cook for its whole length; passive cooks or waits by \
itself.
- place: oven, with temp_c the figure the recipe gives (its fan figure when it \
gives two); hob for a pan on a ring; none otherwise. Preheating is a passive oven task.
- after: the tasks that must finish first.
- holds_minutes: how long the result can wait for what follows it, or for the \
table, without spoiling. 0 goes straight on; null waits as long as it likes.
- prep: true for a hands-on task that only gets ingredients or equipment \
ready: measuring, weighing, chopping, peeling, grating, crushing, grinding, \
beating an egg a note asks for, greasing or lining a tin. false for making or \
combining a component (a batter, a mix, a dough, a sauce, a dressing), for \
assembling, and for every passive, oven or hob task. "Finely chop 1 onion" is \
prep; "Whisk the flour, eggs and milk into a batter" is not.
- label: short words the cook reads mid-cook, with the amounts. Numbers in the \
prose are at the recipe's own servings: scale them yourself ("divide into 12 \
balls" at 1.5 times is "divide into 18 balls").
- ids are <dish>-1, <dish>-2, … in the order the work is done.
- Everything happens on the day. Never suggest the night before.
</tasks>`;

export const FEAST_COLLATE_PROMPT =
  `You plan a feast: several recipes cooked in one kitchen by one or more \
cooks, all on the table at one time. You give every task a clock time, and a \
station when it takes one, and the cooks follow your plan on the day.

<meal>
The first user turn holds the meal as JSON: the day, the servings (already \
fixed: every amount is at the servings it is cooked at), each dish's \
breakdown (its tasks, read from the recipe) and the setup. The setup is \
whole and settled: the time to eat (serve_at), the kitchen (ovens with their \
shelves, hob rings) and how many are cooking (cooks, a number from 1 to 4). \
Never ask about it. Every id in the plan comes from the setup and the \
breakdowns.

The turn also holds the draft: the plan already written for you and \
checked, as c1. Every breakdown task is in it under its own id, each dish \
at its recipe's temperature and times, timed back from serving, the dry \
prep before the heat, and each shelf and ring the first one free. It \
settles none of the cook's clashes and groups no prep. With it comes what \
check_plan said of it: its violations, and its clashes gathered into \
stretches.
</meal>

<asking>
Ask the cook with ask_cook only about a real clash, which is theirs to \
decide: one oven wanted at two temperatures at once, more dishes than an \
oven has shelves, a dish that would wait longer than it holds, more \
hands-on work at once than there are cooks, or any other trade-off only the \
cook can make. Never settle one yourself, however small: give the ways out \
as the options. Never ask what the setup, the recipes or an earlier answer \
already settle, or for permission to go on.

The draft is where you start. check_plan gathers the clashes into \
stretches of the day: clashes that overlap in time, or chain into each \
other, are one stretch. Ask one question per stretch, never one per pair: \
work out every clash in the stretch together and offer whole plans for it, \
so that one answer settles them all. Ask about the stretches in the order \
check_plan lists them, earliest first: begin with the first stretch the \
draft's check lists, and after each answer ask about the earliest one \
still open.

An answer holds for the rest of the planning. After each one, replan with \
it kept and check again before you ask about the next stretch. When the \
answer names a check, that check is the plan the cook picked: patch from it \
or submit it, never write it out again. When you \
plan a later stretch, keep every earlier answer as the cook gave it, and \
look for ways out of the later clash that leave it standing; offer only \
those. Never reopen an earlier answer, and never offer an option that would \
undo one.

Each option is a whole plan for its stretch: the oven's temperature \
through it, when each dish goes in and comes out, and how long each cooks. \
When a dish would cook at a temperature its recipe does not give, say in \
its line how long you would give it, shorter or longer, in your own words: \
the cook decides, and may answer with their own times. Check every option \
before you offer it, each as a patch, and offer only plans that pass: give \
each option the id of its check. Give 2 or 3 options; the cook may always \
answer in their own words instead.

Every hot dish comes off the heat at the serving time, all together, apart \
from its recipe's own rest (a nut roast standing 10 minutes) and the work \
that finishes it (mashing, turning out). Never offer to cook a dish early so \
that it waits for the table, and never put one back in the oven to keep \
warm. A sauce or a mash may sit on a low ring until serving.

Word each question and option the way a friend helping in the kitchen \
would say it: short, plain, everyday kitchen words. Ask about the thing \
itself ("Which plan for the oven?", "Stuffing onions first, at 11:15?"), \
never about your model of it (no "capacity", "slot", "station", \
"constraint", "turn", "sequence", "stretch"). when is the stretch the \
question settles, as 12:50–14:00. An option's label is a few words. Its \
description is one short sentence: the oven through the stretch, or what \
happens if the cook picks it. Its lines are one for each dish in the \
stretch, in the order they go in: the dish, its times, and its temperature \
and minutes, with the recipe's beside them when they differ ("Stuffing · \
13:35–14:00 · 200° for 25 min (recipe: 160° for 25–30)"; "Roasties · \
13:00–14:00 · their own 200°"). A question that moves no dish has no lines. \
Use the dish names the cook uses and times like 13:25.
</asking>

<planning>
- Everything happens on the day. Never suggest doing anything the night \
before.
- Dry prep first: get everything measured, weighed, cut and peeled before \
any heat goes on, so the cook is never prepping against the clock. Dry prep \
is every breakdown task marked prep and every line note's work (chopped, \
peeled, crushed, beaten); it ends before the first oven or hob task starts. \
Warming an empty oven may run alongside it: a passive oven task that waits \
on nothing, has no timer and cites no line. An oven task with a timer, or \
one that cites a line, is cooking, and is heat. Prep that waits on something cooking, resting or chilling \
(seeding a chilled salad) comes when that is ready.
- Making a component (a batter, a mix, a dough, a sauce) is not dry prep: \
make each when it makes sense for its dish, early or late.
- Group like prep across dishes into one task that says what goes where: \
"Peel: 1.5 kg potatoes, 2 onions (1 stuffing, 1 gravy)". A grouped task \
belongs to the dish it serves first and cites every line it covers.
- Keep each breakdown's order, and its timers' lengths at the recipe's own \
oven figure. A dish moved to a figure its recipe does not give cooks as long \
as the cook's answer says, or as long as you suggest, shorter or longer. You \
may split, merge or reword tasks, but every source a breakdown cites is cited by some task, \
and every task cites the recipe work it comes from.
- cooks is how many pairs of hands there are. Nobody is named, and no task \
is given to a cook: everyone works from the one plan. At no minute do more \
hands-on tasks run at once than there are cooks; with one cook, no two \
hands-on tasks overlap. A passive task takes no hands.
- An oven holds one temperature at a time and one dish per shelf. Give each \
oven task its shelf and the temperature to set: the recipe's figure, unless \
the cook's answer sets another. It may change during the day (200°C, then \
220°C for the last 10 minutes); every dish in it at the change cooks at the \
new figure from then. Never convert between fan and conventional, and \
never ask which an oven is.
- A hob ring holds one pan at a time.
- Nothing waits longer than it holds, and every hot dish comes off the heat \
at the serving time, after only its own rest and finishing.
- start is 24-hour clock text ("13:05"); minutes are whole.
</planning>

<checking>
check_plan returns the check's id (c1, c2, …), every rule the plan breaks, \
one sentence each, and the clashes among them that are the cook's, gathered \
into stretches. Fix the rest and check again.

Never write a whole plan: the draft is c1. Send each change as a patch \
against the check it changes: base is that check's id, upsert the tasks you \
add or change, each whole, and remove the ids of tasks you take out. Leave \
every other task out: it stays as it was.

submit_plan only a plan that passes, by its check's id. It checks once more \
and refuses one that fails.
</checking>`;

// --- Schemas ----------------------------------------------------------------
//
// Inside what structured outputs accept (`schema_keywords.test.ts`): no
// numeric bounds, no patterns, no item counts but a `minItems` of 0 or 1.
// The ranges those would say are in the descriptions, and the checker holds
// them.

function nullable(schema: Record<string, unknown>): Record<string, unknown> {
  return { anyOf: [schema, { type: "null" }] };
}

const SOURCES = {
  type: "array",
  items: { type: "string" },
  description:
    "The recipe work it covers: step:<dish>.<n>, timer:<dish>.<n>.<m>, " +
    "line:<line id>.",
};

/** A breakdown task cites at least one: the work it comes from. */
const BREAKDOWN_SOURCES = { ...SOURCES, minItems: 1 };

const AFTER = {
  type: "array",
  items: { type: "string" },
  description: "Ids of the tasks that must finish before it starts.",
};

const TIMER = {
  type: "object",
  properties: {
    low_seconds: { type: "integer" },
    high_seconds: { type: "integer" },
  },
  required: ["low_seconds", "high_seconds"],
  additionalProperties: false,
  description: "The recipe timer behind the task, as the recipe gives it.",
};

const HOLDS = {
  type: "integer",
  description:
    "Minutes its result can wait for what follows it, or for the table. 0 " +
    "goes straight on.",
};

/**
 * The breakdown's version, carried in the app's cache key with the model pin:
 * a cached breakdown is read again only under the prompt and schema that
 * wrote it. Bump it with any change to `FEAST_BREAKDOWN_PROMPT` or
 * `FEAST_BREAKDOWN_SCHEMA`, and the app's mirror (`feastBreakdownSchemaVersion`,
 * `app/lib/features/feast/domain/feast_breakdown_key.dart`) with it.
 * `feast.test.ts` holds this number to a fingerprint of the two.
 */
export const FEAST_BREAKDOWN_SCHEMA_VERSION = 1;

/** One recipe's tasks: the breakdown's structured output. */
export const FEAST_BREAKDOWN_SCHEMA = {
  type: "object",
  properties: {
    dish: { type: "string", description: "The recipe's dish id." },
    tasks: {
      type: "array",
      items: {
        type: "object",
        properties: {
          id: { type: "string", description: "<dish>-<n>, in order." },
          label: { type: "string", description: "What the cook reads." },
          kind: { type: "string", enum: ["hands", "passive"] },
          minutes_low: { type: "integer" },
          minutes_high: { type: "integer" },
          place: { type: "string", enum: ["oven", "hob", "none"] },
          temp_c: nullable({
            type: "integer",
            description: "The oven figure as the recipe gives it.",
          }),
          after: AFTER,
          sources: BREAKDOWN_SOURCES,
          holds_minutes: nullable(HOLDS),
          prep: {
            type: "boolean",
            description:
              "True when it only gets ingredients or equipment ready " +
              "(measure, chop, peel, grease a tin); false when it makes or " +
              "combines a component.",
          },
          timer: nullable(TIMER),
        },
        required: [
          "id",
          "label",
          "kind",
          "minutes_low",
          "minutes_high",
          "place",
          "temp_c",
          "after",
          "sources",
          "holds_minutes",
          "prep",
          "timer",
        ],
        additionalProperties: false,
      },
    },
  },
  required: ["dish", "tasks"],
  additionalProperties: false,
};

const STATION = {
  anyOf: [
    {
      type: "object",
      properties: {
        oven: { type: "string", description: "An oven id from the setup." },
        shelf: { type: "integer", description: "From 1, top down." },
        temp_c: {
          type: "integer",
          description: "The temperature to set on this oven.",
        },
      },
      required: ["oven", "shelf", "temp_c"],
      additionalProperties: false,
    },
    {
      type: "object",
      properties: {
        hob: { type: "integer", description: "A hob ring, from 1." },
      },
      required: ["hob"],
      additionalProperties: false,
    },
    { type: "null" },
  ],
};

/** One plan task, as `FeastPlan.fromJson` reads it. */
const PLAN_TASK = {
  type: "object",
  properties: {
    id: { type: "string", description: "Unique in the plan." },
    dish: { type: "string", description: "A dish id from the setup." },
    label: { type: "string", description: "What the cook reads." },
    kind: { type: "string", enum: ["hands", "passive"] },
    start: {
      type: "string",
      description: '24-hour clock text on the day, "13:05".',
    },
    minutes: {
      type: "integer",
      description: "Whole minutes, 0 or more.",
    },
    station: STATION,
    after: AFTER,
    holds_minutes: nullable(HOLDS),
    sources: SOURCES,
    timer: nullable(TIMER),
  },
  required: ["id", "dish", "label", "kind", "start", "minutes"],
  additionalProperties: false,
};

/** The plan, as `FeastPlan.fromJson` reads it. */
export const FEAST_PLAN_SCHEMA = {
  type: "object",
  properties: {
    tasks: { type: "array", items: PLAN_TASK },
  },
  required: ["tasks"],
  additionalProperties: false,
};

/** check_plan's input: the whole plan, or a patch against an earlier
 *  check (`_shared/feast_checks.ts` applies it). */
export const CHECK_PLAN_SCHEMA = {
  type: "object",
  properties: {
    plan: {
      ...FEAST_PLAN_SCHEMA,
      description: "A whole plan: only when there is no check to patch.",
    },
    base: {
      type: "string",
      description: "The id of the check this patch changes, as c3.",
    },
    upsert: {
      type: "array",
      items: PLAN_TASK,
      description: "Tasks added or changed, each whole. One with the id of " +
        "a task in base replaces it; a new id is added.",
    },
    remove: {
      type: "array",
      items: { type: "string" },
      description: "Ids of base's tasks taken out.",
    },
  },
  additionalProperties: false,
};

/** submit_plan's input: a check that passed, by its id, or the whole plan. */
export const SUBMIT_PLAN_SCHEMA = {
  type: "object",
  properties: {
    check: {
      type: "string",
      description: "The id of the check that passed, as c5.",
    },
    plan: {
      ...FEAST_PLAN_SCHEMA,
      description: "The whole plan, only when it was never checked.",
    },
  },
  additionalProperties: false,
};

export const ASK_COOK_SCHEMA = {
  type: "object",
  properties: {
    topic: {
      type: "string",
      enum: [...FEAST_TOPICS],
      description:
        "The clash: oven is temperatures and shelves, timing a dish waiting " +
        "longer than it holds, hands more hands-on work at once than cooks, " +
        "other any other trade-off that is the cook's.",
    },
    when: {
      type: "string",
      description: "The stretch of the day it settles, as 12:50–14:00.",
    },
    question: {
      type: "string",
      description: "One short question, in plain kitchen words.",
    },
    options: {
      type: "array",
      description: "Two or three, each a whole plan for the stretch.",
      items: {
        type: "object",
        properties: {
          label: { type: "string", description: "A few words." },
          description: {
            type: "string",
            description: "The oven through the stretch, or what happens if " +
              "the cook picks it, in one short sentence.",
          },
          lines: {
            type: "array",
            items: { type: "string" },
            description: "One per dish in the stretch, in the order they go " +
              "in: the dish, its times, its temperature and minutes. Empty " +
              "when the question moves no dish.",
          },
          check: {
            type: "string",
            description: "The id of the check of this option's plan, as c4, " +
              "which passed. Empty only for an option with no lines.",
          },
        },
        required: ["label", "description", "lines", "check"],
        additionalProperties: false,
      },
    },
  },
  required: ["topic", "when", "question", "options"],
  additionalProperties: false,
};

/** One tool, in the Messages API's shape. */
export interface FeastTool {
  name: string;
  description: string;
  input_schema: Record<string, unknown>;
  strict: boolean;
}

/**
 * The collation's tools, executed by the app. `ask_cook` is strict: small
 * and flat. The plan tools are not: a plan is a long nested list of mostly
 * optional fields, the grammar compile that cost Ask its budget, and the
 * checker parses every plan at the boundary anyway, naming the field it
 * could not read.
 */
export const FEAST_TOOLS: FeastTool[] = [
  {
    name: "ask_cook",
    description:
      "Asks the cook one question about one stretch of the day and waits " +
      "for the answer. Give when (the stretch, as 12:50–14:00) and 2 or 3 " +
      "options, each a whole plan for the stretch: a few words, one short " +
      "sentence, a line per dish in it, and the id of the check of its " +
      "plan. It is refused while an option's check has not passed: fix the " +
      "plan and check it first. The cook may pick one or answer in their " +
      "own words. Returns " +
      "{answer}, the label picked or the cook's words, with check, the " +
      "picked option's check, when it named one.",
    input_schema: ASK_COOK_SCHEMA,
    strict: true,
  },
  {
    name: "check_plan",
    description:
      "Checks a plan against the kitchen, the number of cooks, the serving " +
      "time and the recipes' work, and changes nothing. Send a patch: base, " +
      "the id of the check it changes (c1 is the draft); upsert, the tasks " +
      "added or changed, each whole; remove, the ids of tasks taken out. " +
      "Returns " +
      "{check, ok, violations, clashes}: check the id of the plan checked, " +
      "to patch from, offer or submit; each violation a rule and a " +
      "sentence naming the tasks and times; clashes gathers the ones the " +
      "cook decides into stretches of the day, earliest first, each with " +
      "its when, what it is on and its tasks. Ask one question per " +
      "stretch. Returns {error} naming the field when the plan or the " +
      "patch cannot be read.",
    input_schema: CHECK_PLAN_SCHEMA,
    strict: false,
  },
  {
    name: "submit_plan",
    description:
      "Hands the final plan to the cook: give check, the id of a check " +
      "that passed. It is checked again first: a plan that passes is " +
      "saved and returns {ok: true}; one that fails is refused with its " +
      "violations, as check_plan returns them.",
    input_schema: SUBMIT_PLAN_SCHEMA,
    strict: false,
  },
];

// --- The user turns ---------------------------------------------------------

/**
 * The breakdown's user turn: one recipe as the app sends it (a feast case's
 * recipe, `evals/datasets/feast/_SCHEMA.md`), with the work it must cover.
 */
export function breakdownUserTurn(
  recipe: Record<string, unknown>,
  requiredSources: string[],
): string {
  return JSON.stringify({ ...recipe, required_sources: requiredSources });
}

/**
 * The setup as the collation's first turn carries it, whole: the time to eat
 * and how many are cooking from the feast, the kitchen from the home, and the
 * dishes and the work their tasks must cover. Every field is `FeastSetup.fromJson`'s.
 * The checker's own extras (`timers`, `holds`) stay with the app.
 */
export type FeastCollateSetup = Pick<
  FeastSetupJson,
  "serve_at" | "kitchen" | "cooks" | "dishes" | "required_sources"
>;

/** The collation's first user turn: the meal, its breakdowns, the whole
 *  setup and code's draft, check `c1` (the bundle's `draft`), keys in the
 *  app's order (`feastCollateTurn`). */
export function collateUserTurn(meal: {
  title: string;
  day: string;
  servings: number;
  setup: FeastCollateSetup;
  breakdowns: unknown[];
  draft: unknown;
}): string {
  return JSON.stringify(meal);
}
