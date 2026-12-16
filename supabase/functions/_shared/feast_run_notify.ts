// What a feast being planned on the server tells the home's devices, and the
// seam it is told through. `feast-plan` calls the notifier after the commit
// that moved the run, never before, so a push never names a state that
// rolled back. The default says nothing: the run's progress, its question
// and its outcome reach every device by sync whether or not anything is
// pushed. `pushFeastRunNotifier` (below) tells them by slice 8's sender.

/** The run a notice is about, in the words a push needs. */
export interface FeastRunNoticeRun {
  runId: string;
  /** The home (`household.id`) whose devices are told. */
  homeId: string;
  feastId: string;
  /** The feast's name: `Christmas dinner`. */
  title: string;
  /** The feast's day, `YYYY-MM-DD`. */
  day: string;
}

export type FeastRunNotice =
  /** Claude asks the cook something: the run is waiting on an answer. */
  | {
    kind: "question";
    run: FeastRunNoticeRun;
    topic: string;
    question: string;
  }
  /** The same question, an hour on, still unanswered: said once. */
  | {
    kind: "reminder";
    run: FeastRunNoticeRun;
    topic: string;
    question: string;
  }
  /** Planned: the first job's start and the time to eat, `HH:MM`. */
  | {
    kind: "planned";
    run: FeastRunNoticeRun;
    startAt: string | null;
    eatAt: string;
  }
  /** Claude stopped before everything fit, or at the spend cap. */
  | { kind: "not_quite"; run: FeastRunNoticeRun; capped: boolean }
  /** Stopped: by a cook, or with `message` saying why. */
  | { kind: "stopped"; run: FeastRunNoticeRun; message: string | null };

export interface FeastRunNotifier {
  notify(notice: FeastRunNotice): Promise<void>;
}

/** Tells nobody. */
export const silentFeastRunNotifier: FeastRunNotifier = {
  notify: () => Promise.resolve(),
};

// --- Told by push (slice 8's sender) -----------------------------------------

/** A push as `_shared/push.ts` sends it: what this notifier needs of it. */
export interface FeastRunPush {
  householdId: string;
  kind: string;
  title: string;
  body: string;
  data?: Record<string, string>;
  collapseKey?: string;
  ttlSeconds?: number;
}

/** The push kind every planning notice goes out as: the devices' general
 *  channel, a tap opening `data.route`. */
export const FEAST_RUN_PUSH_KIND = "feast_run";

/** A planning push may wait a day for a phone that is off: a question or a
 *  plan is still news tomorrow, unlike a timer. */
const RUN_PUSH_TTL_SECONDS = 24 * 60 * 60;

const WEEKDAYS = [
  "Sunday",
  "Monday",
  "Tuesday",
  "Wednesday",
  "Thursday",
  "Friday",
  "Saturday",
];

/** `2026-12-25` → `Friday`; the date itself when it is not one. */
function weekdayOf(day: string): string {
  const d = new Date(`${day}T12:00:00Z`);
  return Number.isNaN(d.getTime()) ? day : WEEKDAYS[d.getUTCDay()];
}

/** The push a notice is, or null for one nobody needs told: a cook's own
 *  *Stop planning* is seen by the cook who tapped it, and by sync. */
export function feastRunPush(notice: FeastRunNotice): FeastRunPush | null {
  const run = notice.run;
  const planning = `/feasts/${run.feastId}/planning`;
  const base = {
    householdId: run.homeId,
    kind: FEAST_RUN_PUSH_KIND,
    ttlSeconds: RUN_PUSH_TTL_SECONDS,
  };
  const data = (route: string) => ({
    route,
    feast_id: run.feastId,
    feast_name: run.title,
  });
  switch (notice.kind) {
    case "question":
    case "reminder":
      // The reminder replaces the question's push, so a drawer holds one.
      return {
        ...base,
        title: notice.kind === "question"
          ? "Claude has a question"
          : "Claude is still waiting on your answer",
        body: notice.question,
        data: data(planning),
        collapseKey: `feast-run:${run.runId}:question`,
      };
    case "planned":
      return {
        ...base,
        title: "Planned",
        body: notice.startAt
          ? `For ${
            weekdayOf(run.day)
          }: start prepping at ${notice.startAt}, eat at ${notice.eatAt}.`
          : `For ${weekdayOf(run.day)}: eat at ${notice.eatAt}.`,
        data: data(`/feasts/${run.feastId}`),
        collapseKey: `feast-run:${run.runId}:question`,
      };
    case "not_quite":
      return {
        ...base,
        title: "Not quite there",
        body: notice.capped
          ? "Claude has spent this feast's cap. Open it to choose what's next."
          : "Claude couldn't fit everything. Open the feast to choose what's next.",
        data: data(planning),
        collapseKey: `feast-run:${run.runId}:question`,
      };
    case "stopped":
      if (notice.message === null) return null;
      return {
        ...base,
        title: "Planning stopped",
        body: notice.message,
        data: data(planning),
        collapseKey: `feast-run:${run.runId}:question`,
      };
  }
}

/** Tells the home's devices by push through [send] (`sendToHousehold` with
 *  the live deps). A failed send is the caller's to log: `feast-plan` never
 *  fails a step over a push. */
export function pushFeastRunNotifier(
  send: (push: FeastRunPush) => Promise<unknown>,
): FeastRunNotifier {
  return {
    notify: async (notice) => {
      const push = feastRunPush(notice);
      if (push) await send(push);
    },
  };
}
