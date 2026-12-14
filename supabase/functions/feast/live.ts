// Production wiring for `feast`: a `ClaudeFeastAdapter` over the door's own
// pin, on the household's own Claude key (`_shared/claude_door.ts`), the
// shared caller gate (`_shared/auth.ts`), and a permissive CORS preflight.
//
// There is no Postgres seam here, and that is the point — the household's
// recipes reach this door only as the app sent them. `no_write.test.ts`
// refuses a statement verb, the driver or the connection string's name in any
// file this door owns. The household's key is read through the key doors over
// REST (`_shared/claude_key_rest.ts`), which name no table.

import { ClaudeFeastAdapter } from "../_shared/adapters/claude_feast.ts";
import { CORS_HEADERS, jsonResponse, withCors } from "../_shared/http_edge.ts";
import { readCaller } from "../_shared/auth.ts";
import {
  isClosed,
  liveKeyWiring,
  openClaudeDoor,
} from "../_shared/claude_door.ts";
import { type FeastDeps, makeHandler } from "./index.ts";

async function handle(req: Request): Promise<Response> {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: CORS_HEADERS });
  }
  const caller = readCaller(req);
  if ("error" in caller) {
    return withCors(jsonResponse(caller.status, { error: caller.error }));
  }

  const door = await openClaudeDoor(req, caller, liveKeyWiring(), "feast");
  if (isClosed(door)) return withCors(jsonResponse(door.status, door.body));
  const deps: FeastDeps = {
    adapter: door.watch(new ClaudeFeastAdapter({ apiKey: door.apiKey })),
  };
  return withCors(await makeHandler(deps)(req));
}

/** Starts the edge server. Called only from `index.ts`'s `import.meta.main`. */
export function serveFeast(): void {
  Deno.serve(handle);
}
