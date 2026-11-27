/**
 * The printed quotation (Stage 20d-3): what goes on the paper, as plain data.
 *
 * The client never sees the lines. Each AREA (Kitchen, Master bedroom, ...) is
 * printed as one row per CATEGORY (Cabinets, Countertop, Accessories, ...) with
 * its text and one amount.
 *
 * EVERY FIGURE COMES FROM THE DATABASE (quotations, quotation_areas,
 * quotation_area_categories and, for one area printed alone, the function
 * quotation_area_totals). Nothing is recomputed here.
 *
 * Two papers:
 *   - combined: every area, then the quotation's own subtotal / discount / tax / total
 * A Countertop row carries its material and one sub-row per charged part
 * (metres or pieces, and the amount the database stored for it).
 *
 *   - one area: that area alone, same quotation number; two discount lines:
 *     the area's own discount, and its share of the discount on the whole
 *     quotation (the "project discount")
 */
import type { QuotationAreaCategoryRow, QuotationAreaRow } from "./quotationAreas";
import type { QuotationCountertopPartRow, QuotationCountertopRow } from "./countertops";

/** The category the database writes an area's countertop lines into. */
export const COUNTERTOP_CATEGORY = "Countertop";

/** A countertop with its parts, as the print page loads it. */
export type PaperCountertopInput = QuotationCountertopRow & { parts: QuotationCountertopPartRow[] };

/** What the paper needs from the quotation header. */
export type PaperQuotation = {
  subtotal_jod: number;
  discount_kind: "amount" | "percent";
  discount_value: number;
  discount_jod: number;
  tax_pct: number;
  tax_jod: number;
  total_jod: number;
};

/** One row of the database function quotation_area_totals(quotation). */
export type AreaTotalsRow = {
  area: string;
  name_ar: string | null;
  sort_order: number;
  subtotal_jod: number;
  area_discount_jod: number;
  net_jod: number;
  share_discount_jod: number;
  tax_jod: number;
  total_jod: number;
};

/** One part of an area's countertop, printed as a sub-row under the Countertop row. */
export type PaperCountertopPart = {
  label: string;
  /** Arabic label; falls back to the English one. */
  labelAr: string;
  /** Linear metres; null for cut-outs. */
  metres: number | null;
  /** Number of cut-outs; null for the other parts. */
  pieces: number | null;
  amount: number;
};

export type PaperCountertop = {
  material: string;
  /** Arabic name; falls back to the English one. */
  materialAr: string;
  /** Only the parts that are charged (those with a line), in their order. */
  parts: PaperCountertopPart[];
};

export type PaperRow = {
  category: string;
  /** Arabic name; falls back to the English one. */
  categoryAr: string;
  includesEn: string;
  /** Arabic text; falls back to the English one. */
  includesAr: string;
  amount: number;
  /** Set on the Countertop row of an area that has a countertop with charged parts. */
  countertop: PaperCountertop | null;
};

export type PaperArea = {
  /** "" = the lines with no area. */
  name: string;
  /** Arabic name; falls back to the English one ("" stays ""). */
  nameAr: string;
  rows: PaperRow[];
  /** Sum of the rows, before the area's discount. */
  subtotal: number;
  /** The area's own discount (0 when none). Shown inside the area only on the combined paper. */
  discount: number;
  /** Set when the area discount was typed as a percent. */
  discountPercent: number | null;
  /** subtotal - discount */
  net: number;
};

export type PaperTotals = {
  /**
   * Combined paper: the quotation's subtotal (after the area discounts, which
   * are shown inside each area). One area alone: that area's lines, before
   * any discount.
   */
  subtotal: number;
  /**
   * One area alone: the area's own discount (0 when none). Always 0 on the
   * combined paper, where each area shows its own discount in the table.
   */
  areaDiscount: number;
  /** Set when the area discount was typed as a percent. */
  areaDiscountPercent: number | null;
  /**
   * The project discount (the discount on the whole quotation): all of it on
   * the combined paper, this area's share on a single-area paper.
   */
  discount: number;
  /** Set when the project discount was typed as a percent. */
  discountPercent: number | null;
  taxPct: number;
  tax: number;
  total: number;
};

export type PaperModel = {
  /** True when one area is printed alone. */
  single: boolean;
  areas: PaperArea[];
  totals: PaperTotals;
};

/** URL value for the area with no name. */
export const GENERAL_AREA_PARAM = "__general";

export function areaToParam(name: string): string {
  return name === "" ? GENERAL_AREA_PARAM : name;
}

/** `undefined` / empty = the whole quotation. */
export function paramToArea(param: string | null | undefined): string | null {
  if (param == null || param === "") return null;
  return param === GENERAL_AREA_PARAM ? "" : param.trim();
}

function n(v: number | string | null | undefined): number {
  const x = Number(v ?? 0);
  return Number.isFinite(x) ? x : 0;
}
function r3(v: number): number {
  return Math.round(v * 1000 + Math.sign(v) * 1e-6) / 1000 + 0;
}
function text(v: string | null | undefined): string {
  return (v ?? "").trim();
}

/** The areas that have lines, in their printed order. */
export function printableAreas(areas: QuotationAreaRow[]): QuotationAreaRow[] {
  return areas
    .filter((a) => n(a.line_count) > 0)
    .sort((a, b) => a.sort_order - b.sort_order || (a.name < b.name ? -1 : a.name > b.name ? 1 : 0));
}

function buildCountertop(c: PaperCountertopInput | undefined): PaperCountertop | null {
  if (!c) return null;
  const parts = [...(c.parts ?? [])]
    .filter((p) => p.item_id != null)
    .sort((x, y) => x.sort_order - y.sort_order || (x.id < y.id ? -1 : x.id > y.id ? 1 : 0))
    .map((p) => ({
      label: text(p.label_en),
      labelAr: text(p.label_ar) || text(p.label_en),
      metres: p.kind === "cutout" ? null : n(p.metres),
      pieces: p.kind === "cutout" ? n(p.qty) : null,
      amount: n(p.amount_jod),
    }));
  if (parts.length === 0) return null;
  return {
    material: text(c.material_name_en),
    materialAr: text(c.material_name_ar) || text(c.material_name_en),
    parts,
  };
}

function buildArea(
  a: QuotationAreaRow,
  categoryRows: QuotationAreaCategoryRow[],
  countertops: PaperCountertopInput[],
): PaperArea {
  const countertop = buildCountertop(countertops.find((c) => c.area === a.name));
  const rows = categoryRows
    .filter((r) => r.area === a.name && n(r.line_count) > 0)
    .sort((x, y) => x.sort_order - y.sort_order || (x.category < y.category ? -1 : x.category > y.category ? 1 : 0))
    .map((r) => ({
      category: r.category,
      categoryAr: text(r.category_ar) || r.category,
      includesEn: text(r.includes_en),
      includesAr: text(r.includes_ar) || text(r.includes_en),
      amount: n(r.amount_jod),
      countertop: r.category === COUNTERTOP_CATEGORY ? countertop : null,
    }));
  const discount = n(a.discount_jod);
  return {
    name: a.name,
    nameAr: text(a.name_ar) || a.name,
    rows,
    subtotal: n(a.subtotal_jod),
    discount,
    discountPercent: discount > 0 && a.discount_kind === "percent" ? n(a.discount_value) : null,
    net: n(a.net_jod),
  };
}

/**
 * The paper for the whole quotation (`area` null) or for one area.
 * Returns null when there is nothing to print: no area has lines, the asked
 * area does not exist or has no lines, or its database totals are missing.
 */
export function buildPaper(
  q: PaperQuotation,
  areas: QuotationAreaRow[],
  categoryRows: QuotationAreaCategoryRow[],
  areaTotals: AreaTotalsRow[],
  area: string | null,
  countertops: PaperCountertopInput[] = [],
): PaperModel | null {
  const printable = printableAreas(areas);
  if (printable.length === 0) return null;
  const headerPercent = n(q.discount_jod) > 0 && q.discount_kind === "percent" ? n(q.discount_value) : null;

  if (area === null) {
    return {
      single: false,
      areas: printable.map((a) => buildArea(a, categoryRows, countertops)),
      totals: {
        subtotal: n(q.subtotal_jod),
        areaDiscount: 0,
        areaDiscountPercent: null,
        discount: n(q.discount_jod),
        discountPercent: headerPercent,
        taxPct: n(q.tax_pct),
        tax: n(q.tax_jod),
        total: n(q.total_jod),
      },
    };
  }

  const row = printable.find((a) => a.name === area);
  const t = areaTotals.find((x) => x.area === area);
  if (!row || !t) return null;
  const built = buildArea(row, categoryRows, countertops);
  const own = n(t.area_discount_jod);
  const share = n(t.share_discount_jod);
  return {
    single: true,
    areas: [built],
    totals: {
      subtotal: n(t.subtotal_jod),
      areaDiscount: own,
      areaDiscountPercent: own > 0 ? built.discountPercent : null,
      discount: share,
      discountPercent: share > 0 ? headerPercent : null,
      taxPct: n(q.tax_pct),
      tax: n(t.tax_jod),
      total: n(t.total_jod),
    },
  };
}

/** "27 / 11 / 2026" from a YYYY-MM-DD date; "" when there is none. */
export function paperDate(iso: string | null | undefined): string {
  const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(iso ?? "");
  return m ? `${m[3]} / ${m[2]} / ${m[1]}` : "";
}

/** "1,443.620": fils, thousands separator, no currency (the column header names it). */
export function paperAmount(v: number | null | undefined): string {
  return n(v).toLocaleString("en-US", { minimumFractionDigits: 3, maximumFractionDigits: 3 });
}

/**
 * Internal margin once the discounts are taken off (never printed).
 * `revenue` and `cost` cover only the lines whose cost is known (see
 * costSummary); the discounts are spread over ALL lines in proportion, so the
 * known-cost lines carry `revenue / linesTotal` of them.
 */
export function marginAfterDiscounts(
  revenue: number,
  cost: number,
  linesTotal: number,
  totalDiscount: number,
): { revenue: number; margin: number } {
  const share = linesTotal > 0 ? (n(totalDiscount) * n(revenue)) / linesTotal : 0;
  const net = r3(n(revenue) - share);
  return { revenue: net, margin: r3(net - n(cost)) };
}
