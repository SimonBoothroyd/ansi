// Is this an Anthropic key Anthropic accepts? Asked with the free call: list
// one model. It costs nothing and spends no credit, so a key with an empty
// balance still reads as accepted; the first real call marks `no_credit`.

const MODELS_URL = "https://api.anthropic.com/v1/models?limit=1";
const ANTHROPIC_VERSION = "2023-06-01";
/** The check is one small GET; a slow answer is a busy one. */
const CHECK_TIMEOUT_MS = 10_000;

export type KeyCheck = "ok" | "refused" | "busy";

/**
 * Asks Anthropic whether it accepts `apiKey`. 2xx is ok; 401/403 is a
 * refusal; anything else, a network failure or a timeout is busy (try again),
 * because a key must not be called bad on Anthropic's bad minute. Logs the
 * status only, never the key or the answer's body.
 */
export async function checkAnthropicKey(
  apiKey: string,
  fetchImpl: typeof fetch = fetch,
): Promise<KeyCheck> {
  let status: number;
  try {
    const res = await fetchImpl(MODELS_URL, {
      method: "GET",
      headers: { "x-api-key": apiKey, "anthropic-version": ANTHROPIC_VERSION },
      signal: AbortSignal.timeout(CHECK_TIMEOUT_MS),
    });
    status = res.status;
    await res.body?.cancel();
  } catch (e) {
    console.error(
      `set-claude-key: the key check did not reach Anthropic (${
        e instanceof Error ? e.name : "unknown"
      })`,
    );
    return "busy";
  }
  if (status >= 200 && status < 300) return "ok";
  if (status === 401 || status === 403) return "refused";
  console.error(`set-claude-key: the key check answered HTTP ${status}`);
  return "busy";
}
