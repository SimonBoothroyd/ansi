// What the receipt door reads about the household itself: which way round
// its tills print a date, from the currency it pays in (0062). One SELECT,
// bound to the household from the verified token; it writes nothing
// (`import-receipt/no_alias.test.ts`).

import type { SqlExecutor } from "./match_db.ts";
import { type DateOrder, dateOrderFor } from "./receipt_parse.ts";

/** The seam the pipeline calls; resolves to month-first when it cannot tell. */
export type DateOrderFn = () => Promise<DateOrder>;

export const HOUSEHOLD_CURRENCY_SQL = `
  select h.currency
  from household h
  where h.id = $1`;

/** The household's date order, read once per call. */
export function sqlDateOrder(
  exec: SqlExecutor,
  householdId: string,
): DateOrderFn {
  return async () => {
    const rows = await exec<{ currency: string | null }>(
      HOUSEHOLD_CURRENCY_SQL,
      [householdId],
    );
    return dateOrderFor(rows[0]?.currency);
  };
}
