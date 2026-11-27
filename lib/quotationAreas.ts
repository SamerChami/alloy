/**
 * Quotation areas and categories (Stage 20d).
 *
 * An AREA is a part of the client's project (Kitchen, Master bedroom, TV unit):
 * the line's `section`, compared trimmed; lines with no section form the area "".
 * A CATEGORY groups an area's lines for the paper (Cabinets, Countertop,
 * Accessories, ...): the client sees one amount per category, not the lines.
 *
 * THE DATABASE IS THE SOURCE OF TRUTH
 * (supabase/migrations/20261127120000_quotation_areas.sql): it creates the
 * area and category rows and works out every amount. `areaTotals` mirrors the
 * rules so the screen can preview while the user types. Change BOTH together.
 *
 * Rules:
 *   area subtotal = sum of its line totals
 *   area discount = percent: subtotal x value / 100 (rounded to fils)
 *                   amount:  value, never more than the subtotal
 *   area net      = subtotal - discount
 *   quotation subtotal = sum of the area nets
 *   then as before: discount on the whole, tax, total.
 */
import { lineTotal, type DiscountKind, type QuotationTotals } from "./quotationTotals";

export const DEFAULT_CATEGORY = "Cabinets";

export type QuotationAreaRow = {
  quotation_id: string;
  /** "" = lines with no section. */
  name: string;
  name_ar: string | null;
  sort_order: number;
  discount_kind: DiscountKind;
  discount_value: number;
  subtotal_jod: number;
  discount_jod: number;
  net_jod: number;
  line_count: number;
};

export type QuotationAreaCategoryRow = {
  quotation_id: string;
  area: string;
  category: string;
  category_ar: string | null;
  includes_en: string | null;
  includes_ar: string | null;
  sort_order: number;
  amount_jod: number;
  line_count: number;
};

export type QuoteCategoryRow = {
  id: string;
  name_en: string;
  name_ar: string | null;
  includes_en: string | null;
  includes_ar: string | null;
  sort_order: number;
  is_active: boolean;
};

export const QUOTATION_AREA_COLUMNS =
  "quotation_id, name, name_ar, sort_order, discount_kind, discount_value, subtotal_jod, discount_jod, net_jod, line_count";
export const QUOTATION_AREA_CATEGORY_COLUMNS =
  "quotation_id, area, category, category_ar, includes_en, includes_ar, sort_order, amount_jod, line_count";
export const QUOTE_CATEGORY_COLUMNS = "id, name_en, name_ar, includes_en, includes_ar, sort_order, is_active";

/** Round to 3 decimals (fils), tolerant of floating-point noise. */
function r3(n: number): number {
  return Math.round(n * 1000 + Math.sign(n) * 1e-6) / 1000 + 0;
}
function num(n: number): number {
  return Number.isFinite(n) ? n : 0;
}

/** The area a line belongs to: its section, trimmed ("" when it has none). */
export function areaKey(section: string | null | undefined): string {
  return (section ?? "").trim();
}

/** The category a line belongs to: trimmed, "Cabinets" when blank (same as the database). */
export function categoryKey(category: string | null | undefined): string {
  return (category ?? "").trim() || DEFAULT_CATEGORY;
}

/** A discount typed as percent or amount, on a base amount. */
export function discountOn(base: number, kind: DiscountKind, value: number): number {
  const v = Math.max(0, num(value));
  return kind === "percent" ? r3((base * Math.min(v, 100)) / 100) : r3(Math.min(v, base));
}

export type AreaLineInput = { section: string | null; qty: number; unitPriceJod: number };
export type AreaDiscountInput = { name: string; discountKind: DiscountKind; discountValue: number };

export type AreaTotal = { name: string; subtotal: number; discount: number; net: number };
export type QuotationAreaTotals = QuotationTotals & {
  /** One entry per area that has lines, in first-appearance order of the lines. */
  areas: AreaTotal[];
  /** Sum of the line totals, before any discount. */
  linesTotal: number;
  /** Sum of the area discounts. `subtotal` is linesTotal - areaDiscount. */
  areaDiscount: number;
};

/** Preview of every figure the database stores for a draft. */
export function areaTotals(
  lines: AreaLineInput[],
  areaDiscounts: AreaDiscountInput[],
  opts: { discountKind: DiscountKind; discountValue: number; taxPct: number },
): QuotationAreaTotals {
  const order: string[] = [];
  const sums = new Map<string, number>();
  for (const l of lines) {
    const key = areaKey(l.section);
    if (!sums.has(key)) {
      sums.set(key, 0);
      order.push(key);
    }
    sums.set(key, (sums.get(key) ?? 0) + lineTotal(l.qty, l.unitPriceJod));
  }
  const areas: AreaTotal[] = order.map((name) => {
    const subtotal = r3(sums.get(name) ?? 0);
    const d = areaDiscounts.find((a) => a.name === name);
    const discount = d ? discountOn(subtotal, d.discountKind, d.discountValue) : 0;
    return { name, subtotal, discount, net: r3(subtotal - discount) };
  });
  const linesTotal = r3(areas.reduce((s, a) => s + a.subtotal, 0));
  const areaDiscount = r3(areas.reduce((s, a) => s + a.discount, 0));
  const subtotal = r3(areas.reduce((s, a) => s + a.net, 0));
  const discount = discountOn(subtotal, opts.discountKind, opts.discountValue);
  const net = r3(subtotal - discount);
  const tax = r3((net * Math.max(0, num(opts.taxPct))) / 100);
  return { areas, linesTotal, areaDiscount, subtotal, discount, net, tax, total: r3(net + tax) };
}

export type CategoryGroup<T> = {
  category: string;
  /** The printed-texts row for this area + category, when the database has made it. */
  row: QuotationAreaCategoryRow | null;
  lines: T[];
  amount: number;
};
export type AreaGroup<T> = {
  /** "" = lines with no section. */
  area: string;
  row: QuotationAreaRow | null;
  categories: CategoryGroup<T>[];
  subtotal: number;
};

/**
 * Lines grouped by area, then by category, for the editor and the paper.
 * Areas follow the area rows' sort_order (areas the database has not listed
 * yet come last, in first-appearance order); categories follow their rows'
 * sort_order, then name; lines keep sort_order, then id.
 * Only areas and categories that have lines are returned.
 */
export function groupByAreaCategory<
  T extends { id: string; section: string | null; category: string | null; sort_order: number; qty: number; unit_price_jod: number },
>(lines: T[], areaRows: QuotationAreaRow[], categoryRows: QuotationAreaCategoryRow[]): AreaGroup<T>[] {
  const sorted = [...lines].sort((a, b) => a.sort_order - b.sort_order || (a.id < b.id ? -1 : a.id > b.id ? 1 : 0));
  const groups: AreaGroup<T>[] = [];
  const byArea = new Map<string, AreaGroup<T>>();
  for (const l of sorted) {
    const area = areaKey(l.section);
    let g = byArea.get(area);
    if (!g) {
      g = { area, row: areaRows.find((r) => r.name === area) ?? null, categories: [], subtotal: 0 };
      byArea.set(area, g);
      groups.push(g);
    }
    const category = categoryKey(l.category);
    let c = g.categories.find((x) => x.category === category);
    if (!c) {
      c = {
        category,
        row: categoryRows.find((r) => r.area === area && r.category === category) ?? null,
        lines: [],
        amount: 0,
      };
      g.categories.push(c);
    }
    const t = lineTotal(Number(l.qty), Number(l.unit_price_jod));
    c.lines.push(l);
    c.amount = r3(c.amount + t);
    g.subtotal = r3(g.subtotal + t);
  }
  const big = Number.MAX_SAFE_INTEGER;
  const stable = groups.map((g, i) => ({ g, i }));
  stable.sort((a, b) => (a.g.row?.sort_order ?? big) - (b.g.row?.sort_order ?? big) || a.i - b.i);
  for (const { g } of stable) {
    g.categories.sort(
      (a, b) =>
        (a.row?.sort_order ?? big) - (b.row?.sort_order ?? big) ||
        (a.category < b.category ? -1 : a.category > b.category ? 1 : 0),
    );
  }
  return stable.map((x) => x.g);
}

/** Category names to offer: the active standard ones in their order, then any others already used. */
export function categoryChoices(standard: QuoteCategoryRow[], used: Array<string | null | undefined>): string[] {
  const out = [...standard]
    .filter((c) => c.is_active)
    .sort((a, b) => a.sort_order - b.sort_order || (a.name_en < b.name_en ? -1 : 1))
    .map((c) => c.name_en.trim());
  for (const u of used) {
    const name = categoryKey(u);
    if (!out.some((o) => o.toLowerCase() === name.toLowerCase())) out.push(name);
  }
  return out;
}
