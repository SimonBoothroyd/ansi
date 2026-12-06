// Parses the paper's printed strings: money, a date, a weight unit.
//
// The model prints what the receipt printed and never converts (ADR-0004), so
// every number in the payload is parsed here. A figure that cannot be read
// comes back `null` and becomes a note in the review, never a zero.

// -----------------------------------------------------------------------------
// Money → integer cents
// -----------------------------------------------------------------------------

/** A minus sign as tills print it: ASCII hyphen, U+2212, or en dash. */
const MINUS = /[-−–]/;

/**
 * A printed money figure → integer cents, or `null` when it cannot be read.
 *
 * Reads a parenthesised figure `(0.55)` as negative; a leading or trailing
 * minus (`-0.55`, `0.55-`); a currency symbol or code anywhere; and either
 * separator as the decimal point. The last separator is the decimal one,
 * unless a lone comma is followed by three digits (a thousands mark).
 *
 * Parsed as digits, never through a float: `parseFloat("3.49") * 100` is
 * 348.99999999999994. A bare integer is whole dollars (`3` ⇒ 300).
 */
export function parseCents(printed: string | null | undefined): number | null {
  if (printed === null || printed === undefined) return null;
  let s = printed.trim();
  if (s === "") return null;

  let negative = false;
  // (0.55): the accountant's minus.
  const parens = s.match(/^\((.*)\)$/);
  if (parens) {
    negative = true;
    s = parens[1].trim();
  }
  // A sign at either end, stripped before the digits are read.
  if (MINUS.test(s.charAt(0))) {
    negative = true;
    s = s.slice(1).trim();
  }
  if (s.length > 0 && MINUS.test(s.charAt(s.length - 1))) {
    negative = true;
    s = s.slice(0, -1).trim();
  }
  // Currency: the symbol, the code, and the space that follows either.
  s = s.replace(/usd/ig, "").replace(/[$£€]/g, "").replace(
    /\s+/g,
    "",
  );
  if (s === "") return null;
  if (!/^[0-9.,]+$/.test(s)) return null;

  const lastDot = s.lastIndexOf(".");
  const lastComma = s.lastIndexOf(",");
  let decimalAt = Math.max(lastDot, lastComma);
  // A lone comma with three digits behind it is a thousands mark, not a point.
  if (
    decimalAt === lastComma && lastDot === -1 &&
    s.length - lastComma - 1 === 3
  ) {
    decimalAt = -1;
  }

  let whole: string;
  let frac: string;
  if (decimalAt === -1) {
    whole = s.replace(/[.,]/g, "");
    frac = "00";
  } else {
    whole = s.slice(0, decimalAt).replace(/[.,]/g, "");
    frac = s.slice(decimalAt + 1).replace(/[.,]/g, "");
    if (frac.length === 0) return null;
    // Longer fractions are truncated, not rounded: the figure is a copy.
    frac = (frac + "00").slice(0, 2);
  }
  if (whole === "") whole = "0";
  if (!/^\d+$/.test(whole) || !/^\d{2}$/.test(frac)) return null;

  const cents = Number(whole) * 100 + Number(frac);
  if (!Number.isSafeInteger(cents)) return null;
  return negative ? -cents : cents;
}

/**
 * A printed per-unit rate in cents, or `null` when it cannot be read: money,
 * with or without what surrounds it on paper (`@ 1.99/lb`, `($3.29/lb)`).
 * Brackets here only set the rate apart; they are never a minus.
 */
export function parseRateCents(
  printed: string | null | undefined,
): number | null {
  if (!printed) return null;
  const money = printed.trim()
    .replace(/^\((.*)\)$/, "$1")
    .replace(/^@/, "")
    .replace(/\s*\/\s*[a-z#]+\.?$/i, "");
  return parseCents(money);
}

/** {@link parseCents} with the sign dropped, for a deduction. */
export function parseDiscountCents(
  printed: string | null | undefined,
): number | null {
  const cents = parseCents(printed);
  return cents === null ? null : Math.abs(cents);
}

// -----------------------------------------------------------------------------
// The printed date → ISO-8601 local wall time
// -----------------------------------------------------------------------------

// A month's printed word, looked up by its first four letters and then its
// first three: English, and the abbreviations a till prints in Spanish,
// French, German, Italian, Portuguese and Dutch. `juin` and `juil` need their
// fourth letter, because `jui` is both.
const MONTHS: Record<string, number> = {
  jan: 1,
  ene: 1,
  gen: 1,
  jän: 1,
  feb: 2,
  fév: 2,
  fev: 2,
  mar: 3,
  mär: 3,
  mrz: 3,
  mrt: 3,
  maa: 3,
  apr: 4,
  abr: 4,
  avr: 4,
  may: 5,
  mai: 5,
  mag: 5,
  mei: 5,
  jun: 6,
  juin: 6,
  giu: 6,
  jul: 7,
  juil: 7,
  lug: 7,
  aug: 8,
  ago: 8,
  aoû: 8,
  aout: 8,
  sep: 9,
  sept: 9,
  set: 9,
  oct: 10,
  okt: 10,
  ott: 10,
  out: 10,
  nov: 11,
  dec: 12,
  dic: 12,
  dez: 12,
  déc: 12,
};

/** Which comes first in a slashed date nothing else settles. */
export type DateOrder = "month_first" | "day_first";

/**
 * How a household's receipts write an ambiguous slashed date, from the
 * currency it pays in (`household.currency`, 0062): month-first in dollars
 * (the US, and Canada, whose tills mostly print it so), day-first everywhere
 * else this app is used.
 */
export function dateOrderFor(currency: string | null | undefined): DateOrder {
  const code = (currency ?? "USD").trim().toUpperCase();
  return code === "USD" || code === "CAD" ? "month_first" : "day_first";
}

const pad = (n: number, width = 2) => String(n).padStart(width, "0");

/** Days in a month, so 31 February is refused rather than rolled forward. */
function validDate(y: number, m: number, d: number): boolean {
  if (m < 1 || m > 12 || d < 1) return false;
  const leap = (y % 4 === 0 && y % 100 !== 0) || y % 400 === 0;
  const days = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  return d <= days[m - 1];
}

/** A two-digit year on a till receipt is this century. */
function fullYear(raw: string): number {
  const n = Number(raw);
  return raw.length <= 2 ? 2000 + n : n;
}

/** The time of day, if the paper printed one. `null` ⇒ midnight. */
function parseClock(s: string): { h: number; min: number; sec: number } | null {
  // The hour must not follow a digit or a colon, or "2026-09-13T11:04:09"
  // matches at "04:09".
  const m = s.match(
    /(?<![\d:])(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([ap]\.?m\.?)?/i,
  );
  if (!m) return null;
  let h = Number(m[1]);
  const min = Number(m[2]);
  const sec = m[3] ? Number(m[3]) : 0;
  const meridiem = m[4]?.toLowerCase().replace(/\./g, "");
  if (meridiem === "pm" && h < 12) h += 12;
  if (meridiem === "am" && h === 12) h = 0;
  if (h > 23 || min > 59 || sec > 59) return null;
  return { h, min, sec };
}

/**
 * The printed date and time → `YYYY-MM-DDTHH:MM:SS`, local wall time with no
 * zone, or `null` when it cannot be read. The paper states no offset, and a
 * receipt scanned in another zone must still land on the day it was printed.
 *
 * Reads the forms a till prints (`09/13/26`, `13/09/2026`, `13.09.26`,
 * `09-13-2026`, `2026-09-13`, `SEP 13 2026`, `13 SEP 2026`, `13-DIC-2026`,
 * `13 déc. 2026`), each with an optional 12- or 24-hour time.
 *
 * A slashed, dashed or dotted date is settled by its numbers when they can
 * only be one way round (a first number over 12 is the day, a second over 12
 * is the day); else a dotted one is day-first, because no US till prints dots;
 * else it is read in [order], the household's way. The review can correct it.
 */
export function parseReceiptDate(
  printed: string | null | undefined,
  order: DateOrder = "month_first",
): string | null {
  if (!printed || printed.trim() === "") return null;
  const s = printed.trim();

  let y: number | null = null;
  let mo = 0;
  let d = 0;

  const iso = s.match(/\b(\d{4})-(\d{1,2})-(\d{1,2})(?!\d)/);
  // A dash separates too (`09-12-2026`). The year-first form is tried first,
  // so `2026-09-13` never reads here.
  const slashed = s.match(/\b(\d{1,2})([/.-])(\d{1,2})\2(\d{2,4})(?!\d)/);
  const monthFirst = s.match(
    /(?<![\p{L}\d])(\p{L}{3,9})\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{2,4})(?!\d)/iu,
  );
  const dayFirst = s.match(
    /(?<!\d)(\d{1,2})[\s./-]+(\p{L}{3,9})\.?,?[\s./-]+(\d{2,4})(?!\d)/iu,
  );

  if (iso) {
    y = Number(iso[1]);
    mo = Number(iso[2]);
    d = Number(iso[3]);
  } else if (slashed) {
    const a = Number(slashed[1]);
    const b = Number(slashed[3]);
    const dayLeads = a > 12 && b <= 12
      ? true
      : b > 12 && a <= 12
      ? false
      : slashed[2] === "."
      ? true
      : order === "day_first";
    d = dayLeads ? a : b;
    mo = dayLeads ? b : a;
    y = fullYear(slashed[4]);
  } else if (
    monthFirst && MONTHS[monthFirst[1].toLowerCase().slice(0, 4)] !== undefined
  ) {
    mo = MONTHS[monthFirst[1].toLowerCase().slice(0, 4)];
    d = Number(monthFirst[2]);
    y = fullYear(monthFirst[3]);
  } else if (
    monthFirst && MONTHS[monthFirst[1].toLowerCase().slice(0, 3)] !== undefined
  ) {
    mo = MONTHS[monthFirst[1].toLowerCase().slice(0, 3)];
    d = Number(monthFirst[2]);
    y = fullYear(monthFirst[3]);
  } else if (dayFirst) {
    const key = dayFirst[2].toLowerCase();
    const month = MONTHS[key.slice(0, 4)] ?? MONTHS[key.slice(0, 3)];
    if (month === undefined) return null;
    d = Number(dayFirst[1]);
    mo = month;
    y = fullYear(dayFirst[3]);
  }

  if (y === null || !validDate(y, mo, d)) return null;
  const clock = parseClock(s) ?? { h: 0, min: 0, sec: 0 };
  return `${pad(y, 4)}-${pad(mo)}-${pad(d)}T${pad(clock.h)}:${pad(clock.min)}:${
    pad(clock.sec)
  }`;
}

// -----------------------------------------------------------------------------
// The printed weight unit → a units.dart canonical id
// -----------------------------------------------------------------------------

/**
 * Every printed spelling of the four units a till weighs in, mapped to the
 * canonical id in `app/lib/core/units/units.dart`. Volume is absent, and a
 * printed `@ /ea` is a count, not a weight.
 */
const WEIGHT_UNITS: Record<string, string> = {
  lb: "lb",
  lbs: "lb",
  "lb.": "lb",
  "#": "lb",
  pound: "lb",
  pounds: "lb",
  kg: "kg",
  kgs: "kg",
  "kg.": "kg",
  kilo: "kg",
  kilos: "kg",
  kilogram: "kg",
  kilograms: "kg",
  oz: "oz",
  "oz.": "oz",
  ounce: "oz",
  ounces: "oz",
  g: "g",
  "g.": "g",
  gm: "g",
  gms: "g",
  gram: "g",
  grams: "g",
};

/** A printed unit word → its canonical id, or `null` for an unknown weight. */
export function canonicalWeightUnit(printed: string | null): string | null {
  if (!printed) return null;
  const key = printed.trim().toLowerCase().replace(/\s+/g, "");
  return WEIGHT_UNITS[key] ?? null;
}
