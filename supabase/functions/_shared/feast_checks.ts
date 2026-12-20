// The plans checked in one conversation, by id, so the model works only in
// patches: code's draft is `c1`, carried whole in the first turn, and every
// change after it is a `check_plan` patch against an earlier check; a
// question's options name their checks, and the plan is submitted by id.
//
// Nothing is stored for it. The checks are rebuilt from the conversation
// itself (`FeastChecks.fromConversation`): the first turn's draft, then each
// `check_plan` input in order. The same conversation gives the same ids and
// plans every time, so a step that runs a turn's tools again, after a
// question is answered, finds them where they were. Ids count up through the
// whole conversation, every round.
//
// The server (`feast-plan/step.ts`) and the eval runner (`feast_run.ts`) both
// read the tools' inputs here, so a patch means the same thing to each.

/** A plan as the model sends it: `{tasks: [...]}`, read by the checker. */
export type FeastPlanObject = Record<string, unknown>;

/** A `check_plan` input read: the next check's id and the whole plan it
 *  names, or why it cannot be read. */
export type CheckRead =
  | { check: string; plan: FeastPlanObject }
  | { error: string };

function isObject(v: unknown): v is Record<string, unknown> {
  return v != null && typeof v === "object" && !Array.isArray(v);
}

function idOf(task: unknown): string | null {
  return isObject(task) && typeof task.id === "string" ? task.id : null;
}

/** The plans checked so far in one conversation, by id. */
export class FeastChecks {
  #plans = new Map<string, FeastPlanObject>();

  /** The checks of a conversation whose draft, `c1`, is [draft] (none
   *  before the draft was code's) and whose `check_plan` inputs, in order,
   *  are [inputs]. One that could not be read takes no id, as it did then. */
  static replay(inputs: Iterable<unknown>, draft?: unknown): FeastChecks {
    const checks = new FeastChecks();
    if (isObject(draft)) checks.add({ plan: draft });
    for (const input of inputs) checks.add(input);
    return checks;
  }

  /** The checks of a conversation, from its first turn's draft and its
   *  assistant turns' `check_plan` inputs. */
  static fromConversation(
    messages: readonly { role: string; content: unknown }[],
  ): FeastChecks {
    return FeastChecks.replay(checkInputs(messages), draftOf(messages));
  }

  /** The plan checked as [id], or undefined. */
  plan(id: string): FeastPlanObject | undefined {
    const plan = this.#plans.get(id);
    return plan === undefined ? undefined : structuredClone(plan);
  }

  /** The ids so far, in order. */
  get ids(): string[] {
    return [...this.#plans.keys()];
  }

  /** Why [id] names no check, in words the model can act on. */
  #unknown(field: string, id: unknown): string {
    const ids = this.ids;
    const latest = ids.length === 0
      ? "there is no check yet: send the whole plan"
      : `the latest is ${ids[ids.length - 1]}`;
    return `${field}: no check ${JSON.stringify(id)}; ${latest}`;
  }

  /**
   * A `check_plan` input: `{plan}`, the whole plan, or `{base, upsert,
   * remove}`, a patch against the check `base`. A patch's `upsert` holds
   * whole tasks: one whose id is in the base replaces that task where it
   * stands, a new one goes at the end; `remove` takes tasks out by id. Read,
   * the plan is the next check; unread, it takes no id.
   */
  add(input: unknown): CheckRead {
    const read = this.#build(input);
    if ("error" in read) return read;
    const check = `c${this.#plans.size + 1}`;
    this.#plans.set(check, read.plan);
    return { check, plan: structuredClone(read.plan) };
  }

  #build(input: unknown): { plan: FeastPlanObject } | { error: string } {
    if (!isObject(input)) return { error: "input: expected an object" };
    const patching = input.base !== undefined || input.upsert !== undefined ||
      input.remove !== undefined;
    if (input.plan !== undefined) {
      if (patching) {
        return {
          error: "input: give plan (the whole plan) or a patch (base, " +
            "upsert, remove), not both",
        };
      }
      if (!isObject(input.plan)) {
        return { error: "input.plan: expected an object" };
      }
      return { plan: structuredClone(input.plan) };
    }
    if (!patching) {
      return {
        error: "input: give plan (the whole plan) or a patch: base (a " +
          "check's id), upsert and remove",
      };
    }
    if (typeof input.base !== "string") {
      return { error: "input.base: required, a check's id such as c1" };
    }
    const base = this.#plans.get(input.base);
    if (base === undefined) {
      return { error: this.#unknown("input.base", input.base) };
    }
    if (!Array.isArray(base.tasks)) {
      return {
        error:
          `input.base: ${input.base} has no task list; send the whole plan`,
      };
    }

    const upsert = input.upsert ?? [];
    if (!Array.isArray(upsert)) {
      return { error: "input.upsert: expected a list of tasks" };
    }
    const upserts = new Map<string, Record<string, unknown>>();
    for (const [n, task] of upsert.entries()) {
      const id = idOf(task);
      if (id === null || id.trim() === "") {
        return { error: `input.upsert[${n}].id: required` };
      }
      if (upserts.has(id)) {
        return { error: `input.upsert[${n}]: ${id} is given twice` };
      }
      upserts.set(id, structuredClone(task) as Record<string, unknown>);
    }

    const remove = input.remove ?? [];
    if (!Array.isArray(remove)) {
      return { error: "input.remove: expected a list of task ids" };
    }
    const baseIds = new Set(
      base.tasks.map(idOf).filter((id): id is string => id !== null),
    );
    const removes = new Set<string>();
    for (const [n, id] of remove.entries()) {
      if (typeof id !== "string") {
        return { error: `input.remove[${n}]: expected a task id` };
      }
      if (!baseIds.has(id)) {
        return {
          error: `input.remove[${n}]: no task ${id} in ${input.base}`,
        };
      }
      if (upserts.has(id)) {
        return {
          error: `input.remove[${n}]: ${id} is in upsert too; give it once`,
        };
      }
      removes.add(id);
    }

    const tasks: unknown[] = [];
    for (const task of base.tasks) {
      const id = idOf(task);
      if (id !== null && removes.has(id)) continue;
      if (id !== null && upserts.has(id)) {
        tasks.push(upserts.get(id));
        upserts.delete(id);
        continue;
      }
      tasks.push(structuredClone(task));
    }
    tasks.push(...upserts.values());
    return { plan: { ...structuredClone(base), tasks } };
  }

  /**
   * A `submit_plan` input: `{check}`, a check's id, or `{plan}`, the whole
   * plan. The plan it names, and the check's id when it names one.
   */
  submitted(
    input: unknown,
  ): { check?: string; plan: FeastPlanObject } | { error: string } {
    if (!isObject(input)) return { error: "input: expected an object" };
    if (input.check !== undefined) {
      if (input.plan !== undefined) {
        return { error: "input: give check or plan, not both" };
      }
      if (typeof input.check !== "string") {
        return { error: "input.check: a check's id such as c4" };
      }
      const plan = this.plan(input.check);
      if (plan === undefined) {
        return { error: this.#unknown("input.check", input.check) };
      }
      return { check: input.check, plan };
    }
    if (!isObject(input.plan)) {
      return {
        error: "input: give check (the id of a check that passed) or plan",
      };
    }
    return { plan: structuredClone(input.plan) };
  }

  /**
   * Each `ask_cook` option's `check`, `""` where it names none, or the first
   * that names no check so far.
   */
  optionChecks(input: unknown): { checks: string[] } | { error: string } {
    const options = isObject(input) && Array.isArray(input.options)
      ? input.options
      : [];
    const checks: string[] = [];
    for (const [n, o] of options.entries()) {
      const raw = isObject(o) ? o.check : undefined;
      const check = typeof raw === "string" ? raw.trim() : "";
      if (check !== "" && !this.#plans.has(check)) {
        return { error: this.#unknown(`input.options[${n}].check`, check) };
      }
      checks.push(check);
    }
    return { checks };
  }
}

/**
 * Why `ask_cook` is refused because of an option's plan, or null: an option
 * with lines is a plan, so it names its check, and every check an option
 * names passed ([passed]). [named] is `optionChecks`'s. The model fixes the
 * plan, checks it, then asks; as `submit_plan` refuses a plan that fails.
 */
export function unpassedOption(
  input: unknown,
  named: string[],
  passed: (check: string) => boolean,
): string | null {
  const options = isObject(input) && Array.isArray(input.options)
    ? input.options
    : [];
  for (const [n, check] of named.entries()) {
    const o = options[n];
    const lines = isObject(o) && Array.isArray(o.lines) &&
      o.lines.some((l) => typeof l === "string" && l.trim() !== "");
    if (check === "") {
      if (!lines) continue;
      return `input.options[${n}].check: this option is a plan; check it, ` +
        "and give the id of a check that passed";
    }
    if (!passed(check)) {
      return `input.options[${n}].check: ${check} did not pass; fix the ` +
        "plan, check it again, and offer only plans that pass";
    }
  }
  return null;
}

/** The draft plan the first turn carries, or undefined. */
export function draftOf(
  messages: readonly { role: string; content: unknown }[],
): unknown {
  const first = messages[0];
  if (!first || first.role !== "user" || typeof first.content !== "string") {
    return undefined;
  }
  try {
    const turn = JSON.parse(first.content);
    return isObject(turn) && isObject(turn.draft) ? turn.draft.plan : undefined;
  } catch {
    return undefined;
  }
}

/** Every `check_plan` input in a conversation's assistant turns, in order. */
export function checkInputs(
  messages: Iterable<{ role: string; content: unknown }>,
): unknown[] {
  const out: unknown[] = [];
  for (const m of messages) {
    if (m.role !== "assistant" || !Array.isArray(m.content)) continue;
    for (const b of m.content) {
      if (
        isObject(b) && b.type === "tool_use" && b.name === "check_plan"
      ) {
        out.push(b.input);
      }
    }
  }
  return out;
}

/**
 * `ask_cook`'s result: the cook's answer, and when it is an option's label
 * and that option named its check, the check, so the model submits or
 * patches from it without writing it again.
 */
export function cookAnswer(
  answer: string,
  input: unknown,
): { answer: string; check?: string } {
  const options = isObject(input) && Array.isArray(input.options)
    ? input.options
    : [];
  const picked = options.find((o) =>
    isObject(o) && typeof o.label === "string" &&
    o.label.trim() === answer.trim()
  ) as Record<string, unknown> | undefined;
  const check = typeof picked?.check === "string" ? picked.check.trim() : "";
  return check === "" ? { answer } : { answer, check };
}
