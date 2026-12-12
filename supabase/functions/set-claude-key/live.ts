// Production wiring for `set-claude-key`: migration 0063's key doors and the
// caller's household over REST (`_shared/claude_key_rest.ts`), the KEKs from
// the function secrets (`CLAUDE_KEY_KEK`, and `CLAUDE_KEY_KEK_PREVIOUS` while
// rotating), Anthropic's free models list as the check, and a permissive CORS
// preflight.

import { keksFromEnv } from "../_shared/claude_key.ts";
import { restFamilyOf, restKeyDoors } from "../_shared/claude_key_rest.ts";
import { CORS_HEADERS, withCors } from "../_shared/http_edge.ts";
import { checkAnthropicKey } from "./check.ts";
import { makeHandler } from "./index.ts";

const handler = makeHandler({
  familyOf: restFamilyOf(),
  doors: restKeyDoors(),
  keks: () => keksFromEnv(),
  check: (apiKey) => checkAnthropicKey(apiKey),
});

async function handle(req: Request): Promise<Response> {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: CORS_HEADERS });
  }
  return withCors(await handler(req));
}

/** Starts the edge server. Called only from `index.ts`'s `import.meta.main`. */
export function serveSetClaudeKey(): void {
  Deno.serve(handle);
}
