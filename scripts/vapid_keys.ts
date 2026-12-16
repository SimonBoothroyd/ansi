// Makes the VAPID key pair Web Push signs with (exec plan 0070, slice 8):
// once per project, by the owner. Prints the two values and where each goes;
// writes nothing, sends nothing. Run: `make vapid-keys`.
//
//   VAPID_PUBLIC_KEY   65-byte uncompressed P-256 point, base64url. A function
//                      secret AND the web build's `--dart-define` (the
//                      browser subscribes with it). Public by design.
//   VAPID_PRIVATE_KEY  the 32-byte scalar, base64url. A function secret only.
//
// A new pair orphans every browser subscribed under the old one: they ring
// again once Ansi is opened there and subscribes afresh.

const pair = await crypto.subtle.generateKey(
  { name: "ECDSA", namedCurve: "P-256" },
  true,
  ["sign", "verify"],
) as CryptoKeyPair;
const jwk = await crypto.subtle.exportKey("jwk", pair.privateKey);
const raw = new Uint8Array(
  await crypto.subtle.exportKey("raw", pair.publicKey),
);

function b64url(bytes: Uint8Array): string {
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

console.log(`VAPID_PUBLIC_KEY=${b64url(raw)}`);
console.log(`VAPID_PRIVATE_KEY=${jwk.d}`);
console.log(
  "\nBoth go into the function secrets (docs/cloud-setup.md, push); the public " +
    "key also goes into the repo variable VAPID_PUBLIC_KEY for the web build. " +
    "Keep the private key nowhere else.",
);
