// What a feast being planned on the server tells the home's devices, and the
// seam it is told through. `feast-plan` calls the notifier after the commit
// that moved the run, never before, so a push never names a state that
// rolled back. The default says nothing: the run's progress, its question
// and its outcome reach every device by sync whether or not anything is
// pushed. The sender of push (slice 8) is wired in here.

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
