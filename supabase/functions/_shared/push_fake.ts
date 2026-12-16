// Fakes for `push.ts`, for any door's tests: a store of devices by home, and
// a transport that records what it was handed and answers as scripted. No
// network, no Postgres.

import type {
  Delivery,
  PushDeps,
  PushDevice,
  PushMessage,
  PushPayload,
  PushReport,
  PushStore,
  PushTransport,
} from "./push.ts";

/** A store over a fixed map of home → devices; remembers what it forgot. */
export class FakePushStore implements PushStore {
  readonly forgotten: string[] = [];

  constructor(readonly byHome: Record<string, PushDevice[]> = {}) {}

  devicesOf(householdId: string): Promise<PushDevice[]> {
    return Promise.resolve(
      (this.byHome[householdId] ?? []).filter((d) =>
        !this.forgotten.includes(d.id)
      ),
    );
  }

  forget(deviceId: string): Promise<void> {
    this.forgotten.push(deviceId);
    return Promise.resolve();
  }
}

/** One send a [FakePushTransport] was handed. */
export interface SentPush {
  device: PushDevice;
  payload: PushPayload;
  collapseKey: string;
  ttlSeconds: number;
}

/** Records every send; answers [answer] for a device, `sent` by default. */
export class FakePushTransport implements PushTransport {
  readonly sent: SentPush[] = [];

  constructor(
    readonly answer: (device: PushDevice) => Delivery = () => "sent",
  ) {}

  send(
    device: PushDevice,
    payload: PushPayload,
    options: { collapseKey: string; ttlSeconds: number },
  ): Promise<Delivery> {
    this.sent.push({ device, payload, ...options });
    return Promise.resolve(this.answer(device));
  }
}

/** Fake deps over [byHome], both platforms configured. */
export function fakePushDeps(
  byHome: Record<string, PushDevice[]> = {},
): PushDeps & {
  store: FakePushStore;
  android: FakePushTransport;
  web: FakePushTransport;
} {
  return {
    store: new FakePushStore(byHome),
    android: new FakePushTransport(),
    web: new FakePushTransport(),
  };
}

/** A sender that only records the messages a door asked for. */
export class RecordingSender {
  readonly messages: PushMessage[] = [];

  constructor(
    readonly report: PushReport = { devices: 1, sent: 1, gone: 0, failed: 0 },
  ) {}

  send = (message: PushMessage): Promise<PushReport> => {
    this.messages.push(message);
    return Promise.resolve(this.report);
  };
}

/** An Android device. */
export function androidDevice(id: string): PushDevice {
  return { id, platform: "android", address: `fcm-${id}`, keys: null };
}

/** A browser subscribed to push. */
export function webDevice(id: string): PushDevice {
  return {
    id,
    platform: "web",
    address: `https://push.example/${id}`,
    keys: { p256dh: "BP", auth: "au" },
  };
}
