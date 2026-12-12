// Production wiring for `read-label`: a `ClaudeLabelAdapter` over the same
// pinned model the two import doors use, on the household's own Claude key
// (`_shared/claude_door.ts`), the shared caller gate (`_shared/auth.ts`), and
// a permissive CORS preflight.
//
// There is no Postgres seam here, and that is the point — this door reads an
// image and hands the figures back. It never opens a connection, so there is
// no pool, no database url to read, and nothing for a write to be introduced
// into. `no_write.test.ts` refuses a statement verb, the driver or that url's
// name in any file this door owns, which is why none of them appears above.
// The household's key is read through migration 0063's key doors over REST
// (`_shared/claude_key_rest.ts`), which name no table.

import { ClaudeLabelAdapter } from "../_shared/adapters/claude_label.ts";
import { CORS_HEADERS, jsonResponse, withCors } from "../_shared/http_edge.ts";
import { readCaller } from "../_shared/auth.ts";
import {
  isClosed,
  liveKeyWiring,
  openClaudeDoor,
} from "../_shared/claude_door.ts";
import { type LabelDeps, makeHandler } from "./index.ts";

async function handle(req: Request): Promise<Response> {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: CORS_HEADERS });
  }
  const caller = readCaller(req);
  if ("error" in caller) {
    return withCors(jsonResponse(caller.status, { error: caller.error }));
  }

  const door = await openClaudeDoor(req, caller, liveKeyWiring(), "read-label");
  if (isClosed(door)) return withCors(jsonResponse(door.status, door.body));
  const deps: LabelDeps = {
    adapter: door.watch(new ClaudeLabelAdapter({ apiKey: door.apiKey })),
  };
  return withCors(await makeHandler(deps)(req));
}

/** Starts the edge server. Called only from `index.ts`'s `import.meta.main`. */
export function serveReadLabel(): void {
  Deno.serve(handle);
}
