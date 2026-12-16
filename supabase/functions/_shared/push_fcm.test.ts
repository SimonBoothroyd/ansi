// FCM HTTP v1 (exec plan 0070, slice 8): the service account's assertion
// verifies with its public key, the access token is kept and renewed, the
// message is a high-priority data message, and what Google's answers mean.

import { assert, assertEquals } from "@std/assert";
import {
  FCM_SCOPE,
  fcmAssertion,
  fcmMessage,
  fcmTransport,
  parseServiceAccount,
  type ServiceAccount,
} from "./push_fcm.ts";
import { fromBase64Url } from "./push_web.ts";
import { androidDevice } from "./push_fake.ts";

async function account(): Promise<
  { account: ServiceAccount; verify: CryptoKey }
> {
  const pair = await crypto.subtle.generateKey(
    {
      name: "RSASSA-PKCS1-v1_5",
      modulusLength: 2048,
      publicExponent: new Uint8Array([1, 0, 1]),
      hash: "SHA-256",
    },
    true,
    ["sign", "verify"],
  ) as CryptoKeyPair;
  const der = new Uint8Array(
    await crypto.subtle.exportKey("pkcs8", pair.privateKey),
  );
  let bin = "";
  for (const b of der) bin += String.fromCharCode(b);
  const pem = `-----BEGIN PRIVATE KEY-----\n${
    btoa(bin).match(/.{1,64}/g)!.join("\n")
  }\n-----END PRIVATE KEY-----\n`;
  const parsed = parseServiceAccount(JSON.stringify({
    type: "service_account",
    project_id: "ansi-test",
    client_email: "push@ansi-test.iam.gserviceaccount.com",
    private_key: pem,
    token_uri: "https://oauth2.example/token",
  }))!;
  return { account: parsed, verify: pair.publicKey };
}

Deno.test("only a service-account JSON reads as one", () => {
  assertEquals(parseServiceAccount("{"), null);
  assertEquals(parseServiceAccount(JSON.stringify({ project_id: "p" })), null);
  assertEquals(
    parseServiceAccount(JSON.stringify({
      project_id: "p",
      client_email: "e",
      private_key: "-----BEGIN PRIVATE KEY-----x",
    }))?.tokenUri,
    "https://oauth2.googleapis.com/token",
  );
});

Deno.test("the assertion is signed by the service account for the messaging scope", async () => {
  const { account: a, verify } = await account();
  const jwt = await fcmAssertion(a, 1_000);
  const [h, c, s] = jwt.split(".");
  const read = (part: string) =>
    JSON.parse(new TextDecoder().decode(fromBase64Url(part)));
  assertEquals(read(h), { alg: "RS256", typ: "JWT" });
  assertEquals(read(c), {
    iss: "push@ansi-test.iam.gserviceaccount.com",
    scope: FCM_SCOPE,
    aud: "https://oauth2.example/token",
    iat: 1_000,
    exp: 4_600,
  });
  assert(
    await crypto.subtle.verify(
      "RSASSA-PKCS1-v1_5",
      verify,
      fromBase64Url(s) as BufferSource,
      new TextEncoder().encode(`${h}.${c}`),
    ),
  );
});

Deno.test("a push is a high-priority data message with its collapse key and life", () => {
  assertEquals(
    fcmMessage("fcm-ada", { kind: "feast_timer", title: "t" }, {
      collapseKey: "feast:f:t",
      ttlSeconds: 300,
    }),
    {
      message: {
        token: "fcm-ada",
        data: { kind: "feast_timer", title: "t" },
        android: { priority: "HIGH", ttl: "300s", collapse_key: "feast:f:t" },
      },
    },
  );
});

/** A fake Google: the token door and the send door, answering as scripted. */
function google(sends: Response[], tokens = 0) {
  const calls: { url: string; init: RequestInit }[] = [];
  const fetcher: typeof fetch = (url, init) => {
    calls.push({ url: String(url), init: init! });
    if (String(url) === "https://oauth2.example/token") {
      tokens++;
      return Promise.resolve(Response.json({
        access_token: `access-${tokens}`,
        expires_in: 3600,
      }));
    }
    return Promise.resolve(sends.shift()!);
  };
  return { calls, fetcher, tokens: () => tokens };
}

const OPTIONS = { collapseKey: "k", ttlSeconds: 300 };

Deno.test("the access token is fetched once and kept across sends", async () => {
  const { account: a } = await account();
  const g = google([new Response("{}"), new Response("{}")]);
  const transport = fcmTransport(a, g.fetcher, () => 10_000);
  assertEquals(await transport.send(androidDevice("ada"), {}, OPTIONS), "sent");
  assertEquals(await transport.send(androidDevice("jun"), {}, OPTIONS), "sent");
  assertEquals(g.tokens(), 1);
  const send = g.calls[1];
  assertEquals(
    send.url,
    "https://fcm.googleapis.com/v1/projects/ansi-test/messages:send",
  );
  assertEquals(
    (send.init.headers as Record<string, string>)["authorization"],
    "Bearer access-1",
  );
  assertEquals(JSON.parse(send.init.body as string).message.token, "fcm-ada");
});

Deno.test("an access token Google stops taking is fetched again, once", async () => {
  const { account: a } = await account();
  const g = google([
    new Response("{}", { status: 401 }),
    new Response("{}"),
  ]);
  const transport = fcmTransport(a, g.fetcher, () => 10_000);
  assertEquals(await transport.send(androidDevice("ada"), {}, OPTIONS), "sent");
  assertEquals(g.tokens(), 2);
});

Deno.test("an unregistered device is gone; anything else fails and stays", async () => {
  const { account: a } = await account();
  const error = (status: number, code: string) =>
    Response.json({
      error: {
        status: code,
        details: [{
          "@type": "type.googleapis.com/google.firebase.fcm.v1.FcmError",
          errorCode: code,
        }],
      },
    }, { status });
  const g = google([
    error(404, "UNREGISTERED"),
    error(403, "SENDER_ID_MISMATCH"),
    error(400, "INVALID_ARGUMENT"),
    error(503, "UNAVAILABLE"),
  ]);
  const transport = fcmTransport(a, g.fetcher, () => 10_000);
  const d = androidDevice("ada");
  assertEquals(await transport.send(d, {}, OPTIONS), "gone");
  assertEquals(await transport.send(d, {}, OPTIONS), "gone");
  assertEquals(await transport.send(d, {}, OPTIONS), "failed");
  assertEquals(await transport.send(d, {}, OPTIONS), "failed");
});

Deno.test("a service account Google refuses sends nothing", async () => {
  const { account: a } = await account();
  let sends = 0;
  const transport = fcmTransport(a, (url) => {
    if (String(url).includes("messages:send")) sends++;
    return Promise.resolve(new Response("{}", { status: 400 }));
  });
  assertEquals(
    await transport.send(androidDevice("ada"), {}, OPTIONS),
    "failed",
  );
  assertEquals(sends, 0);
});
