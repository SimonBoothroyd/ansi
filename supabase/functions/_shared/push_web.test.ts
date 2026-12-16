// Web Push (exec plan 0070, slice 8): the encryption against RFC 8291's own
// worked example (Appendix A), the VAPID JWT verified with the public key, and
// what a push service's answers mean.

import { assert, assertEquals, assertRejects } from "@std/assert";
import {
  encryptForSubscription,
  fromBase64Url,
  MAX_WEB_PUSH_PLAINTEXT,
  toBase64Url,
  vapidJwt,
  vapidKeys,
  webPushTopic,
  webPushTransport,
} from "./push_web.ts";
import { webDevice } from "./push_fake.ts";

// RFC 8291, Appendix A.
const RFC = {
  plaintext: "V2hlbiBJIGdyb3cgdXAsIEkgd2FudCB0byBiZSBhIHdhdGVybWVsb24",
  asPublic: "BP4z9KsN6nGRTbVYI_c7VJSPQTBtkgcy27mlmlMoZIIg" +
    "Dll6e3vCYLocInmYWAmS6TlzAC8wEqKK6PBru3jl7A8",
  asPrivate: "yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw",
  uaPublic: "BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-" +
    "JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4",
  salt: "DGv6ra1nlYgDCS1FRnbzlw",
  auth: "BTBZMqHH6r4Tts7J_aSIgg",
  header: "DGv6ra1nlYgDCS1FRnbzlwAAEABBBP4z9KsN6nGRTbVYI_c7VJSPQTBtkgcy27ml" +
    "mlMoZIIgDll6e3vCYLocInmYWAmS6TlzAC8wEqKK6PBru3jl7A8",
  ciphertext:
    "8pfeW0KbunFT06SuDKoJH9Ql87S1QUrdirN6GcG7sFz1y1sqLgVi1VhjVkHsUoEs" +
    "bI_0LpXMuGvnzQ",
};

async function rfcSenderKeys(): Promise<CryptoKeyPair> {
  const pub = fromBase64Url(RFC.asPublic);
  const x = toBase64Url(pub.slice(1, 33));
  const y = toBase64Url(pub.slice(33, 65));
  const alg = { name: "ECDH", namedCurve: "P-256" };
  return {
    privateKey: await crypto.subtle.importKey(
      "jwk",
      { kty: "EC", crv: "P-256", d: RFC.asPrivate, x, y },
      alg,
      true,
      ["deriveBits"],
    ),
    publicKey: await crypto.subtle.importKey(
      "jwk",
      { kty: "EC", crv: "P-256", x, y },
      alg,
      true,
      [],
    ),
  };
}

Deno.test("the message is encrypted exactly as RFC 8291's worked example", async () => {
  const body = await encryptForSubscription(
    fromBase64Url(RFC.plaintext),
    { p256dh: RFC.uaPublic, auth: RFC.auth },
    { senderKeys: await rfcSenderKeys(), salt: fromBase64Url(RFC.salt) },
  );
  assertEquals(toBase64Url(body.slice(0, 86)), RFC.header);
  assertEquals(toBase64Url(body.slice(86)), RFC.ciphertext);
});

Deno.test("a message larger than one record is refused before it is sent", async () => {
  await assertRejects(() =>
    encryptForSubscription(
      new Uint8Array(MAX_WEB_PUSH_PLAINTEXT + 1),
      { p256dh: RFC.uaPublic, auth: RFC.auth },
    )
  );
});

async function freshPair(): Promise<{ pub: string; priv: string }> {
  const pair = await crypto.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-256" },
    true,
    ["sign", "verify"],
  ) as CryptoKeyPair;
  const jwk = await crypto.subtle.exportKey("jwk", pair.privateKey);
  const pub = new Uint8Array(
    await crypto.subtle.exportKey("raw", pair.publicKey),
  );
  return { pub: toBase64Url(pub), priv: jwk.d! };
}

Deno.test("the VAPID JWT names the push service and verifies with the public key", async () => {
  const { pub, priv } = await freshPair();
  const keys = (await vapidKeys(pub, priv))!;
  assertEquals(keys.publicKey, pub);
  const jwt = await vapidJwt(
    keys,
    "https://web.push.apple.com",
    "https://getansi.app",
    1_000,
  );
  const [h, c, s] = jwt.split(".");
  assertEquals(JSON.parse(new TextDecoder().decode(fromBase64Url(h))), {
    typ: "JWT",
    alg: "ES256",
  });
  assertEquals(JSON.parse(new TextDecoder().decode(fromBase64Url(c))), {
    aud: "https://web.push.apple.com",
    exp: 1_000 + 12 * 3600,
    sub: "https://getansi.app",
  });
  const verifier = await crypto.subtle.importKey(
    "raw",
    fromBase64Url(pub) as BufferSource,
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["verify"],
  );
  assert(
    await crypto.subtle.verify(
      { name: "ECDSA", hash: "SHA-256" },
      verifier,
      fromBase64Url(s) as BufferSource,
      new TextEncoder().encode(`${h}.${c}`),
    ),
  );
});

Deno.test("a pair that is not one reads as none", async () => {
  assertEquals(await vapidKeys("short", "short"), null);
});

Deno.test("a Topic is 32 base64url characters, the same for the same key", async () => {
  const a = await webPushTopic(
    "feast:1d6c0f6e-1f0b-4c33-9a43-5f3e2c1b0a99:roast",
  );
  assertEquals(a.length, 32);
  assert(/^[A-Za-z0-9_-]+$/.test(a));
  assertEquals(
    a,
    await webPushTopic("feast:1d6c0f6e-1f0b-4c33-9a43-5f3e2c1b0a99:roast"),
  );
});

Deno.test("a send posts the encrypted body with VAPID, and reads the answer", async () => {
  const { pub, priv } = await freshPair();
  const ua = await crypto.subtle.generateKey(
    { name: "ECDH", namedCurve: "P-256" },
    true,
    ["deriveBits"],
  ) as CryptoKeyPair;
  const device = {
    ...webDevice("ipad"),
    keys: {
      p256dh: toBase64Url(
        new Uint8Array(await crypto.subtle.exportKey("raw", ua.publicKey)),
      ),
      auth: toBase64Url(crypto.getRandomValues(new Uint8Array(16))),
    },
  };
  const statuses = [201, 410, 500];
  const seen: { url: string; init: RequestInit }[] = [];
  const transport = webPushTransport({
    vapid: (await vapidKeys(pub, priv))!,
    subject: "https://getansi.app",
    fetcher: (url, init) => {
      seen.push({ url: String(url), init: init! });
      return Promise.resolve(new Response(null, { status: statuses.shift() }));
    },
    now: () => 5_000_000,
  });
  const options = { collapseKey: "feast:f:t", ttlSeconds: 300 };
  const payload = { kind: "feast_timer", title: "t", body: "b", tag: "x" };
  assertEquals(await transport.send(device, payload, options), "sent");
  assertEquals(await transport.send(device, payload, options), "gone");
  assertEquals(await transport.send(device, payload, options), "failed");
  const first = seen[0];
  assertEquals(first.url, "https://push.example/ipad");
  const headers = first.init.headers as Record<string, string>;
  assert(headers["authorization"].startsWith("vapid t="));
  assert(headers["authorization"].endsWith(`, k=${pub}`));
  assertEquals(headers["content-encoding"], "aes128gcm");
  assertEquals(headers["ttl"], "300");
  assertEquals(headers["urgency"], "high");
  assertEquals(headers["topic"], await webPushTopic("feast:f:t"));
  const body = first.init.body as Uint8Array;
  assertEquals(body[20], 65);
  assert(body.length > 86 + 16);
});

Deno.test("a subscription with no keys, or no readable endpoint, is not sent", async () => {
  const { pub, priv } = await freshPair();
  let calls = 0;
  const transport = webPushTransport({
    vapid: (await vapidKeys(pub, priv))!,
    subject: "https://getansi.app",
    fetcher: () => {
      calls++;
      return Promise.resolve(new Response(null, { status: 201 }));
    },
  });
  const options = { collapseKey: "k", ttlSeconds: 60 };
  assertEquals(
    await transport.send({ ...webDevice("a"), keys: null }, {}, options),
    "failed",
  );
  assertEquals(
    await transport.send(
      { ...webDevice("a"), address: "not a url" },
      {},
      options,
    ),
    "gone",
  );
  assertEquals(calls, 0);
});
