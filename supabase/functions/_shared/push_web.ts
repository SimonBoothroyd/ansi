// Web Push, as a browser's push service takes it (exec plan 0070, slice 8):
// the payload encrypted to the subscription (RFC 8291, `aes128gcm`, RFC
// 8188), and the sender proved by a VAPID JWT (RFC 8292) signed with the
// server's P-256 key. WebCrypto only; no library. The iPad's installed web
// app and any browser that subscribed are reached this way.
//
// The pair is made once by `scripts/vapid_keys.ts`: the public key, 65 bytes
// uncompressed, base64url, is the app's `VAPID_PUBLIC_KEY` (its
// `applicationServerKey`) and the function secret of the same name; the
// private key, the 32-byte scalar, base64url, is `VAPID_PRIVATE_KEY`.

import type {
  Delivery,
  PushDevice,
  PushPayload,
  PushTransport,
} from "./push.ts";

const enc = new TextEncoder();

/** base64url (padding and whitespace allowed) → bytes. */
export function fromBase64Url(text: string): Uint8Array {
  const clean = text.replace(/\s+/g, "").replace(/=+$/, "")
    .replace(/-/g, "+").replace(/_/g, "/");
  const padded = clean + "=".repeat((4 - (clean.length % 4)) % 4);
  const bin = atob(padded);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

/** bytes → base64url, unpadded. */
export function toBase64Url(bytes: Uint8Array): string {
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function concat(...parts: Uint8Array[]): Uint8Array {
  const out = new Uint8Array(parts.reduce((n, p) => n + p.length, 0));
  let at = 0;
  for (const p of parts) {
    out.set(p, at);
    at += p.length;
  }
  return out;
}

async function hmac(key: Uint8Array, data: Uint8Array): Promise<Uint8Array> {
  const k = await crypto.subtle.importKey(
    "raw",
    key as BufferSource,
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  return new Uint8Array(
    await crypto.subtle.sign("HMAC", k, data as BufferSource),
  );
}

/** HKDF-Expand for one block (≤ 32 bytes): the only length RFC 8291 needs. */
async function expand(
  prk: Uint8Array,
  info: Uint8Array,
  length: number,
): Promise<Uint8Array> {
  return (await hmac(prk, concat(info, new Uint8Array([1])))).slice(0, length);
}

/** A P-256 public key's JWK coordinates, from its 65 uncompressed bytes. */
function coordinates(publicKey: Uint8Array): { x: string; y: string } {
  if (publicKey.length !== 65 || publicKey[0] !== 4) {
    throw new Error("not an uncompressed P-256 public key");
  }
  return {
    x: toBase64Url(publicKey.slice(1, 33)),
    y: toBase64Url(publicKey.slice(33, 65)),
  };
}

/** The server's VAPID pair, ready to sign. */
export interface VapidKeys {
  /** The public key as the app and the `k=` parameter carry it. */
  publicKey: string;
  signer: CryptoKey;
}

/** Reads the pair from its two base64url strings; null if it is not one. */
export async function vapidKeys(
  publicKey: string,
  privateKey: string,
): Promise<VapidKeys | null> {
  try {
    const pub = fromBase64Url(publicKey);
    const signer = await crypto.subtle.importKey(
      "jwk",
      {
        kty: "EC",
        crv: "P-256",
        d: toBase64Url(fromBase64Url(privateKey)),
        ...coordinates(pub),
      },
      { name: "ECDSA", namedCurve: "P-256" },
      false,
      ["sign"],
    );
    return { publicKey: toBase64Url(pub), signer };
  } catch {
    return null;
  }
}

/** The VAPID JWT for one push service, valid for twelve hours. */
export async function vapidJwt(
  keys: VapidKeys,
  audience: string,
  subject: string,
  nowSeconds: number,
): Promise<string> {
  const part = (o: unknown) => toBase64Url(enc.encode(JSON.stringify(o)));
  const unsigned = `${part({ typ: "JWT", alg: "ES256" })}.${
    part({ aud: audience, exp: nowSeconds + 12 * 3600, sub: subject })
  }`;
  // WebCrypto's ECDSA signature is r ‖ s, 64 bytes: JWS's ES256 form.
  const signature = new Uint8Array(
    await crypto.subtle.sign(
      { name: "ECDSA", hash: "SHA-256" },
      keys.signer,
      enc.encode(unsigned),
    ),
  );
  return `${unsigned}.${toBase64Url(signature)}`;
}

/** The record size every message is written with (RFC 8188). */
const RECORD_SIZE = 4096;

/** The most plaintext one record takes: the size less the tag and delimiter. */
export const MAX_WEB_PUSH_PLAINTEXT = RECORD_SIZE - 16 - 1;

/** What [encryptForSubscription] may be handed instead of fresh randomness. */
export interface EncryptSeed {
  /** The sender's one-off ECDH pair. */
  senderKeys: CryptoKeyPair;
  salt: Uint8Array;
}

/**
 * [plaintext] encrypted to a subscription's `p256dh` and `auth` (RFC 8291):
 * the whole `aes128gcm` body, header and one record.
 */
export async function encryptForSubscription(
  plaintext: Uint8Array,
  subscription: { p256dh: string; auth: string },
  seed?: EncryptSeed,
): Promise<Uint8Array> {
  if (plaintext.length > MAX_WEB_PUSH_PLAINTEXT) {
    throw new Error("a push message is larger than one record");
  }
  const uaPublic = fromBase64Url(subscription.p256dh);
  const authSecret = fromBase64Url(subscription.auth);
  const senderKeys = seed?.senderKeys ??
    await crypto.subtle.generateKey(
      { name: "ECDH", namedCurve: "P-256" },
      true,
      ["deriveBits"],
    ) as CryptoKeyPair;
  const salt = seed?.salt ?? crypto.getRandomValues(new Uint8Array(16));
  const asPublic = new Uint8Array(
    await crypto.subtle.exportKey("raw", senderKeys.publicKey),
  );
  const uaKey = await crypto.subtle.importKey(
    "raw",
    uaPublic as BufferSource,
    { name: "ECDH", namedCurve: "P-256" },
    false,
    [],
  );
  const ecdhSecret = new Uint8Array(
    await crypto.subtle.deriveBits(
      { name: "ECDH", public: uaKey },
      senderKeys.privateKey,
      256,
    ),
  );
  const prkKey = await hmac(authSecret, ecdhSecret);
  const keyInfo = concat(
    enc.encode("WebPush: info\0"),
    uaPublic,
    asPublic,
  );
  const ikm = await expand(prkKey, keyInfo, 32);
  const prk = await hmac(salt, ikm);
  const cek = await expand(
    prk,
    enc.encode("Content-Encoding: aes128gcm\0"),
    16,
  );
  const nonce = await expand(prk, enc.encode("Content-Encoding: nonce\0"), 12);
  const aes = await crypto.subtle.importKey(
    "raw",
    cek as BufferSource,
    "AES-GCM",
    false,
    ["encrypt"],
  );
  const record = new Uint8Array(
    await crypto.subtle.encrypt(
      { name: "AES-GCM", iv: nonce as BufferSource },
      aes,
      concat(plaintext, new Uint8Array([2])) as BufferSource,
    ),
  );
  const header = new Uint8Array(16 + 4 + 1 + asPublic.length);
  header.set(salt, 0);
  new DataView(header.buffer).setUint32(16, RECORD_SIZE);
  header[20] = asPublic.length;
  header.set(asPublic, 21);
  return concat(header, record);
}

/**
 * A Topic header from a collapse key: at most 32 characters of the base64url
 * alphabet (RFC 8030 §5.4), so the key is hashed.
 */
export async function webPushTopic(collapseKey: string): Promise<string> {
  const digest = new Uint8Array(
    await crypto.subtle.digest("SHA-256", enc.encode(collapseKey)),
  );
  return toBase64Url(digest).slice(0, 32);
}

/** Web Push to a browser's push service. */
export function webPushTransport(config: {
  vapid: VapidKeys;
  subject: string;
  fetcher: typeof fetch;
  now?: () => number;
}): PushTransport {
  const now = config.now ?? Date.now;
  return {
    async send(
      device: PushDevice,
      payload: PushPayload,
      options,
    ): Promise<Delivery> {
      if (!device.keys) return "failed";
      let audience: string;
      try {
        audience = new URL(device.address).origin;
      } catch {
        return "gone";
      }
      const body = await encryptForSubscription(
        enc.encode(JSON.stringify(payload)),
        device.keys,
      );
      const jwt = await vapidJwt(
        config.vapid,
        audience,
        config.subject,
        Math.floor(now() / 1000),
      );
      const res = await config.fetcher(device.address, {
        method: "POST",
        headers: {
          "authorization": `vapid t=${jwt}, k=${config.vapid.publicKey}`,
          "content-encoding": "aes128gcm",
          "content-type": "application/octet-stream",
          "ttl": String(options.ttlSeconds),
          "urgency": "high",
          "topic": await webPushTopic(options.collapseKey),
        },
        body: body as BodyInit,
      });
      await res.body?.cancel();
      if (res.ok) return "sent";
      // The subscription is no more: unsubscribed, expired or revoked.
      if (res.status === 404 || res.status === 410) return "gone";
      console.warn("push: a web push was refused", { status: res.status });
      return "failed";
    },
  };
}
