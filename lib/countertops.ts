/**
 * Countertops priced by the linear metre (Stage 21).
 *
 * THE DATABASE IS THE SOURCE OF TRUTH
 * (supabase/migrations/20261127210000_countertops.sql): it converts a
 * material's price to a price per metre, works out every part's metres and
 * amount, and writes the countertop lines. The two functions here mirror its
 * rules so a screen can preview a figure before saving. Change BOTH together.
 *
 * Rules:
 *   linear metre   = area in m2 / depth (settings: 0.6 m)
 *   price per metre from the supplier's unit:
 *     lm     as it is
 *     m2     x depth in m
 *     sheet  / (sheet area / depth) = the metres one sheet gives
 *   a part's metres = its area in mm2 / 10^6 / depth in m, rounded UP to 0.01
 *   work surface    = sum over the area's cabinets that take a top of
 *                     qty x width x (depth + overhang)
 */

export type CountertopPriceUnit = "lm" | "m2" | "sheet";

export type CountertopPartKind =
  | "top"
  | "upstand"
  | "cladding"
  | "waterfall"
  | "plinth"
  | "table"
  | "other"
  | "cutout";

export type CountertopMaterialRow = {
  id: string;
  name_en: string;
  name_ar: string | null;
  supplier_id: string | null;
  length_mm: number | null;
  width_mm: number | null;
  thickness_mm: number | null;
  price_unit: CountertopPriceUnit;
  cost_jod: number;
  price_jod: number;
  cutout_cost_jod: number;
  cutout_price_jod: number;
  notes: string | null;
  is_active: boolean;
};

export type CountertopSettings = {
  countertop_overhang_mm: number;
  countertop_depth_mm: number;
  countertop_cladding_height_mm: number;
  countertop_upstand_height_mm: number;
};

export type QuotationCountertopRow = {
  id: string;
  quotation_id: string;
  area: string;
  material_id: string;
  material_name_en: string;
  material_name_ar: string | null;
  list_price_per_m_jod: number;
  price_per_m_jod: number;
  cost_per_m_jod: number;
  list_cutout_price_jod: number;
  cutout_price_jod: number;
  cutout_cost_jod: number;
  overhang_mm: number;
  upstand_height_mm: number;
  cladding_height_mm: number;
  depth_mm: number;
  run_mm: number;
};

export type QuotationCountertopPartRow = {
  id: string;
  countertop_id: string;
  kind: CountertopPartKind;
  label_en: string | null;
  label_ar: string | null;
  length_mm: number | null;
  width_mm: number | null;
  qty: number;
  sort_order: number;
  metres: number | null;
  amount_jod: number;
  item_id: string | null;
  auto: boolean;
};

export const COUNTERTOP_MATERIAL_COLUMNS =
  "id, name_en, name_ar, supplier_id, length_mm, width_mm, thickness_mm, price_unit, cost_jod, price_jod, cutout_cost_jod, cutout_price_jod, notes, is_active";
export const COUNTERTOP_SETTINGS_COLUMNS =
  "countertop_overhang_mm, countertop_depth_mm, countertop_cladding_height_mm, countertop_upstand_height_mm";
export const QUOTATION_COUNTERTOP_COLUMNS =
  "id, quotation_id, area, material_id, material_name_en, material_name_ar, list_price_per_m_jod, price_per_m_jod, cost_per_m_jod, list_cutout_price_jod, cutout_price_jod, cutout_cost_jod, overhang_mm, upstand_height_mm, cladding_height_mm, depth_mm, run_mm";
export const QUOTATION_COUNTERTOP_PART_COLUMNS =
  "id, countertop_id, kind, label_en, label_ar, length_mm, width_mm, qty, sort_order, metres, amount_jod, item_id, auto";

/** The parts a user can add (the work surface comes with the countertop). */
export const COUNTERTOP_TYPED_KINDS: CountertopPartKind[] = [
  "upstand",
  "cladding",
  "waterfall",
  "plinth",
  "table",
  "other",
  "cutout",
];

function r3(n: number): number {
  return Math.round(n * 1000 + Math.sign(n) * 1e-6) / 1000 + 0;
}

/**
 * A price (or cost) per linear metre from a price per lm / m2 / sheet.
 * Returns null when it cannot be worked out (a sheet with no size).
 */
export function countertopPerMetre(
  amount: number,
  unit: CountertopPriceUnit,
  lengthMm: number | null,
  widthMm: number | null,
  depthMm: number,
): number | null {
  if (!Number.isFinite(amount) || !Number.isFinite(depthMm) || depthMm <= 0) return null;
  if (unit === "lm") return r3(amount);
  if (unit === "m2") return r3((amount * depthMm) / 1000);
  const area = Number(lengthMm) * Number(widthMm);
  if (!Number.isFinite(area) || area <= 0) return null;
  return r3((amount * depthMm * 1000) / area);
}

/** Linear metres of an area given in mm2, rounded UP to 0.01 m. */
export function countertopMetres(areaMm2: number, depthMm: number): number {
  if (!Number.isFinite(areaMm2) || areaMm2 <= 0 || !Number.isFinite(depthMm) || depthMm <= 0) return 0;
  // hundredths of a metre; the tiny subtraction keeps 90.00000000001 from becoming 91
  return Math.ceil(areaMm2 / (depthMm * 10) - 1e-9) / 100;
}

/** The work surface's area (mm2) and run (mm) from the cabinets that take a top. */
export function workSurface(
  cabinets: Array<{ qty: number; width_mm: number | null; depth_mm: number | null; has_countertop: boolean }>,
  overhangMm: number,
): { areaMm2: number; runMm: number; ignored: number } {
  let areaMm2 = 0;
  let runMm = 0;
  let ignored = 0;
  for (const c of cabinets) {
    if (!c.has_countertop) continue;
    if (c.width_mm == null || c.depth_mm == null) {
      ignored += 1;
      continue;
    }
    areaMm2 += Number(c.qty) * Number(c.width_mm) * (Number(c.depth_mm) + overhangMm);
    runMm += Number(c.qty) * Number(c.width_mm);
  }
  return { areaMm2, runMm, ignored };
}
