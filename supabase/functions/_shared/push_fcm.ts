// Firebase Cloud Messaging, HTTP v1 (exec plan 0070, slice 8): the Android
// phones. The project's service account signs a JWT (RS256, WebCrypto), which
// Google trades for an access token, kept until a minute before it ends; each
// push is one `messages:send` of a high-priority DATA message, so the app's
// own service shows it with its buttons whether Ansi is open or not.
//
// The service account is the function secret `FCM_SERVICE_ACCOUNT`, the JSON
// file the Firebase console downloads, whole.

import type {
  Delivery,
  PushDevice,
  PushPayload,
  PushTransport,
} from "./push.ts";
import { fromBase64Url, toBase64Url } from "./push_web.ts";

/** What of the service account the sender reads. */
export interface ServiceAccount {
  projectId: string;
  clientEmail: string;
  privateKeyPem: string;
  tokenUri: string;
}

/** The scope a send needs. */
export const FCM_SCOPE = "https://www.googleapis.com/auth/firebase.messaging";

const GOOGLE_TOKEN_URI = "https://oauth2.googleapis.com/token";

/** Reads the service-account JSON; null when it is not one. */
export function parseServiceAccount(json: string): ServiceAccount | null {
  try {
    const o = JSON.parse(json) as Record<string, unknown>;
    const projectId = o.project_id;
    const clientEmail = o.client_email;
    const privateKeyPem = o.private_key;
    if (
      typeof projectId !== "string" || typeof clientEmail !== "string" ||
      typeof privateKeyPem !== "string" || !projectId || !clientEmail ||
      !privateKeyPem.includes("PRIVATE KEY")
    ) {
      return null;
    }
    const tokenUri = typeof o.token_uri === "string" && o.token_uri
      ? o.token_uri
      : GOOGLE_TOKEN_URI;
    return { projectId, clientEmail, privateKeyPem, tokenUri };
  } catch {
    return null;
  }
}

const enc = new TextEncoder();

async function signer(pem: string): Promise<CryptoKey> {
  const der = fromBase64Url(
    pem.replace(/-----(BEGIN|END) PRIVATE KEY-----/g, "").replace(/\s+/g, ""),
  );
  return await crypto.subtle.importKey(
    "pkcs8",
    der as BufferSource,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
}

/** The signed assertion Google trades for an access token. */
export async function fcmAssertion(
  account: ServiceAccount,
  nowSeconds: number,
): Promise<string> {
  const part = (o: unknown) => toBase64Url(enc.encode(JSON.stringify(o)));
  const unsigned = `${part({ alg: "RS256", typ: "JWT" })}.${
    part({
      iss: account.clientEmail,
      scope: FCM_SCOPE,
      aud: account.tokenUri,
      iat: nowSeconds,
      exp: nowSeconds + 3600,
    })
  }`;
  const signature = new Uint8Array(
    await crypto.subtle.sign(
      "RSASSA-PKCS1-v1_5",
      await signer(account.privateKeyPem),
      enc.encode(unsigned),
    ),
  );
  return `${unsigned}.${toBase64Url(signature)}`;
}

/** The FCM v1 request body for one device. Every data value is a string. */
export function fcmMessage(
  address: string,
  payload: PushPayload,
  options: { collapseKey: string; ttlSeconds: number },
): Record<string, unknown> {
  return {
    message: {
      token: address,
      data: payload,
      android: {
        priority: "HIGH",
        ttl: `${options.ttlSeconds}s`,
        collapse_key: options.collapseKey,
      },
    },
  };
}

/** The FCM error codes that mean the device is no more. */
const GONE_CODES = new Set(["UNREGISTERED", "SENDER_ID_MISMATCH"]);

async function fcmErrorCode(res: Response): Promise<string | null> {
  try {
    const body = await res.json() as {
      error?: { status?: string; details?: { errorCode?: string }[] };
    };
    return body.error?.details?.find((d) => d.errorCode)?.errorCode ??
      body.error?.status ?? null;
  } catch {
    return null;
  }
}

/** FCM HTTP v1 over [account]. */
export function fcmTransport(
  account: ServiceAccount,
  fetcher: typeof fetch,
  now: () => number = Date.now,
): PushTransport {
  let access: { value: string; until: number } | null = null;

  async function accessToken(fresh: boolean): Promise<string | null> {
    if (!fresh && access && access.until > now()) return access.value;
    const res = await fetcher(account.tokenUri, {
      method: "POST",
      headers: { "content-type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
        assertion: await fcmAssertion(account, Math.floor(now() / 1000)),
      }),
    });
    if (!res.ok) {
      await res.body?.cancel();
      console.warn("push: Google refused the service account", {
        status: res.status,
      });
      return null;
    }
    const body = await res.json() as {
      access_token?: string;
      expires_in?: number;
    };
    if (typeof body.access_token !== "string") return null;
    access = {
      value: body.access_token,
      until: now() + ((body.expires_in ?? 3600) - 60) * 1000,
    };
    return access.value;
  }

  const url =
    `https://fcm.googleapis.com/v1/projects/${account.projectId}/messages:send`;

  return {
    async send(device: PushDevice, payload, options): Promise<Delivery> {
      for (const fresh of [false, true]) {
        const bearer = await accessToken(fresh);
        if (!bearer) return "failed";
        const res = await fetcher(url, {
          method: "POST",
          headers: {
            "content-type": "application/json",
            "authorization": `Bearer ${bearer}`,
          },
          body: JSON.stringify(fcmMessage(device.address, payload, options)),
        });
        if (res.ok) {
          await res.body?.cancel();
          return "sent";
        }
        // An access token Google has stopped taking: one fresh try.
        if (res.status === 401 && !fresh) {
          await res.body?.cancel();
          continue;
        }
        const code = await fcmErrorCode(res);
        // Not a 400: INVALID_ARGUMENT is as often the message as the device.
        if (res.status === 404 || (code !== null && GONE_CODES.has(code))) {
          return "gone";
        }
        console.warn("push: FCM refused a send", { status: res.status, code });
        return "failed";
      }
      return "failed";
    },
  };
}
