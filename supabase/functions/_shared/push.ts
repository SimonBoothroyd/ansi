// Push: the one way the server reaches a home's devices with Ansi closed
// (exec plan 0070, slice 8). A feast's timers ring through it
// (`feast-ring/`), and any later server door that has something to say to a
// home says it here.
//
// THE CONTRACT
//
//   sendToHousehold(
//     { householdId, kind, title, body, data?, collapseKey?, ttlSeconds? },
//     deps,
//   ) → { devices, sent, gone, failed }
//
//   householdId  The HOME (a `household` row, the feast's `household_id`).
//                Every device of everyone who lives there with *Ring on this
//                phone* on (`push_devices_of`, migration 0070) is reached;
//                nobody is picked.
//   kind         What it is, which the device reads to show it:
//                  `feast_timer`  a timer done: the alarm channel, insistent
//                                 for a minute, with +1 min and `does`
//                                 (*It's out*; *Stop* without it). Its
//                                 `data` carries `timer_id`
//                                 (`feast:<feast>:<task>`), `feast_id`,
//                                 `task_id`, `ends_at` and `feast_name`
//                                 (the line that heads it).
//                  `feast_start`  something due to go in that nobody has
//                                 said is: an ordinary notification with
//                                 `does` (*It's in*) as its one button.
//                  anything else  an ordinary notification on the devices'
//                                 general channel; a tap opens `data.route`.
//   title, body  The notification's two lines, as the device shows them.
//   data         Flat string pairs the device reads. `route` (an app path,
//                `/feasts/<id>/planning`) is where a tap opens the app.
//   collapseKey  A later push with the same key replaces the earlier one on
//                every device (FCM's collapse key, Web Push's Topic, the
//                notification's tag). Defaults to `kind`.
//   ttlSeconds   How long a push may wait for an offline device: past it, it
//                is dropped. Default 300: a timer late by more is no timer.
//
// The wire is the same on both: one flat JSON object of strings (`kind`,
// `title`, `body`, `tag`, then `data`), sent to Android as an FCM HTTP v1
// DATA message (high priority, so the app's own service shows it and its
// buttons), and to a browser as a Web Push message (aes128gcm, VAPID) that
// the app's service worker (`app/web/push/sw.js`) shows.
//
// A device the push service says is gone (an uninstalled app, a revoked
// subscription) is forgotten (`deleted_at`); a send that fails otherwise is
// counted and left. Nothing here logs a device's address or a key.
//
// Secrets (function secrets, none of them committed):
//   FCM_SERVICE_ACCOUNT  the Firebase project's service-account JSON, whole
//   VAPID_PUBLIC_KEY     the VAPID pair (`scripts/vapid_keys.ts`), base64url
//   VAPID_PRIVATE_KEY
//   VAPID_SUBJECT        optional: a mailto: or https: contact for the push
//                        services, `https://getansi.app` when unset
// Either platform unset, its devices are skipped and counted as failed.
//
// Tests use `push_fake.ts`: a fake store and fake transports.

import { fcmTransport, parseServiceAccount } from "./push_fcm.ts";
import { vapidKeys, webPushTransport } from "./push_web.ts";

/** Where a device is reached. */
export type PushPlatform = "android" | "web";

/** One device a push reaches: its row of `push_device`. */
export interface PushDevice {
  id: string;
  platform: PushPlatform;
  /** An FCM registration token, or a Web Push subscription's endpoint. */
  address: string;
  /** A Web Push subscription's keys; null on Android. */
  keys: { p256dh: string; auth: string } | null;
}

/** What a door asks to be said to a home. */
export interface PushMessage {
  householdId: string;
  kind: string;
  title: string;
  body: string;
  data?: Record<string, string>;
  collapseKey?: string;
  ttlSeconds?: number;
}

/** What reaches a device: one flat object of strings. */
export type PushPayload = Record<string, string>;

/** How one send went. */
export type Delivery = "sent" | "gone" | "failed";

/** What a send to a home did. */
export interface PushReport {
  devices: number;
  sent: number;
  gone: number;
  failed: number;
}

/** The devices of a home, and forgetting one. */
export interface PushStore {
  devicesOf(householdId: string): Promise<PushDevice[]>;
  forget(deviceId: string): Promise<void>;
}

/** One platform's push service. */
export interface PushTransport {
  send(
    device: PushDevice,
    payload: PushPayload,
    options: { collapseKey: string; ttlSeconds: number },
  ): Promise<Delivery>;
}

/** The sender's collaborators: the live ones from [pushDepsFrom], fakes in tests. */
export interface PushDeps {
  store: PushStore;
  /** Null when Firebase is not configured. */
  android: PushTransport | null;
  /** Null when the VAPID pair is not configured. */
  web: PushTransport | null;
}

/** How long a push waits for an offline device, unless the door says. */
export const DEFAULT_TTL_SECONDS = 300;

/** The kind a feast timer's push is. */
export const FEAST_TIMER_KIND = "feast_timer";

/** The kind of a push for something due to go in. */
export const FEAST_START_KIND = "feast_start";

/** The wire form of [message]: `kind`, `title`, `body`, `tag`, then `data`. */
export function pushPayload(message: PushMessage): PushPayload {
  return {
    ...(message.data ?? {}),
    kind: message.kind,
    title: message.title,
    body: message.body,
    tag: message.collapseKey ?? message.kind,
  };
}

/**
 * Sends [message] to every device of the home that rings, at once. A device
 * the service says is gone is forgotten. Never throws for a device; throws
 * only when the home's devices cannot be read.
 */
export async function sendToHousehold(
  message: PushMessage,
  deps: PushDeps,
): Promise<PushReport> {
  const devices = await deps.store.devicesOf(message.householdId);
  const payload = pushPayload(message);
  const options = {
    collapseKey: message.collapseKey ?? message.kind,
    ttlSeconds: message.ttlSeconds ?? DEFAULT_TTL_SECONDS,
  };
  const report: PushReport = {
    devices: devices.length,
    sent: 0,
    gone: 0,
    failed: 0,
  };
  await Promise.all(devices.map(async (device) => {
    const transport = device.platform === "android" ? deps.android : deps.web;
    let delivery: Delivery = "failed";
    if (transport) {
      try {
        delivery = await transport.send(device, payload, options);
      } catch (e) {
        console.warn("push: a send threw", {
          platform: device.platform,
          error: e instanceof Error ? e.name : "unknown",
        });
      }
    }
    report[delivery]++;
    if (delivery === "gone") {
      try {
        await deps.store.forget(device.id);
      } catch {
        console.warn("push: a gone device was not forgotten", {
          device: device.id,
        });
      }
    }
  }));
  return report;
}

/** A query against Postgres as the service role. */
export type PushSql = <T = Record<string, unknown>>(
  text: string,
  params: unknown[],
) => Promise<T[]>;

/** [PushStore] over `push_devices_of` and `push_device` (migration 0070). */
export function sqlPushStore(sql: PushSql): PushStore {
  return {
    async devicesOf(householdId) {
      const rows = await sql<{
        id: string;
        platform: string;
        token: string;
        keys: { p256dh?: unknown; auth?: unknown } | null;
      }>(
        "select id, platform, token, keys from push_devices_of($1)",
        [householdId],
      );
      const devices: PushDevice[] = [];
      for (const r of rows) {
        if (r.platform === "android") {
          devices.push({
            id: r.id,
            platform: "android",
            address: r.token,
            keys: null,
          });
        } else if (
          r.platform === "web" && typeof r.keys?.p256dh === "string" &&
          typeof r.keys?.auth === "string"
        ) {
          devices.push({
            id: r.id,
            platform: "web",
            address: r.token,
            keys: { p256dh: r.keys.p256dh, auth: r.keys.auth },
          });
        }
      }
      return devices;
    },
    async forget(deviceId) {
      await sql(
        "update push_device set deleted_at = now(), updated_at = now() " +
          "where id = $1 and deleted_at is null",
        [deviceId],
      );
    },
  };
}

/** The subject a push service is told to write to, unless one is set. */
export const DEFAULT_VAPID_SUBJECT = "https://getansi.app";

/**
 * The live sender over [sql], with whichever platforms the secrets in [env]
 * configure. A platform whose secret is missing or unreadable is null, and
 * said once in the log by name, never by value.
 */
export async function pushDepsFrom(
  env: (name: string) => string | undefined,
  sql: PushSql,
  fetcher: typeof fetch = fetch,
): Promise<PushDeps> {
  let android: PushTransport | null = null;
  const account = env("FCM_SERVICE_ACCOUNT");
  if (account?.trim()) {
    const parsed = parseServiceAccount(account);
    if (parsed) {
      android = fcmTransport(parsed, fetcher);
    } else {
      console.warn("push: FCM_SERVICE_ACCOUNT is not a service-account JSON");
    }
  }
  let web: PushTransport | null = null;
  const pub = env("VAPID_PUBLIC_KEY");
  const priv = env("VAPID_PRIVATE_KEY");
  if (pub?.trim() && priv?.trim()) {
    const pair = await vapidKeys(pub, priv);
    if (pair) {
      web = webPushTransport({
        vapid: pair,
        subject: env("VAPID_SUBJECT")?.trim() || DEFAULT_VAPID_SUBJECT,
        fetcher,
      });
    } else {
      console.warn("push: the VAPID pair does not read as a P-256 pair");
    }
  }
  return { store: sqlPushStore(sql), android, web };
}
