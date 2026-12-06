import { assertEquals } from "@std/assert";
import { HOUSEHOLD_CURRENCY_SQL, sqlDateOrder } from "./receipt_household.ts";

const HH = "11111111-2222-3333-4444-555555555555";

Deno.test("the date order is read off the household's own currency", async () => {
  const calls: { text: string; params: unknown[] }[] = [];
  const exec = <T>(text: string, params: unknown[]) => {
    calls.push({ text, params });
    return Promise.resolve([{ currency: "EUR" }] as T[]);
  };
  assertEquals(await sqlDateOrder(exec, HH)(), "day_first");
  assertEquals(calls, [{ text: HOUSEHOLD_CURRENCY_SQL, params: [HH] }]);
});

Deno.test("no row reads as a dollar household", async () => {
  const exec = <T>() => Promise.resolve([] as T[]);
  assertEquals(await sqlDateOrder(exec, HH)(), "month_first");
});
