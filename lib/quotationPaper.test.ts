import { describe, expect, it } from "vitest";
import type { QuotationAreaCategoryRow, QuotationAreaRow } from "./quotationAreas";
import {
  areaToParam,
  buildPaper,
  marginAfterDiscounts,
  paperAmount,
  paperDate,
  paramToArea,
  printableAreas,
  type AreaTotalsRow,
  type PaperCountertopInput,
  type PaperQuotation,
} from "./quotationPaper";

// The worked example of supabase/tests/20d_area_checks.sql (A3, A4):
// Kitchen 159.000 - 10 % = 143.100 | Bedroom 1333.666 - 50 = 1283.666 | no area 21.750
// subtotal 1448.516 | discount 100.000 | tax 215.763 | total 1564.279
const area = (name: string, sort: number, sub: number, disc: number, kind: "amount" | "percent", value: number, lines = 2): QuotationAreaRow => ({
  quotation_id: "q",
  name,
  name_ar: name === "Kitchen" ? "المطبخ" : null,
  sort_order: sort,
  discount_kind: kind,
  discount_value: value,
  subtotal_jod: sub,
  discount_jod: disc,
  net_jod: Math.round((sub - disc) * 1000) / 1000,
  line_count: lines,
});
const cat = (a: string, c: string, sort: number, amount: number, lines = 1, ar: string | null = null): QuotationAreaCategoryRow => ({
  quotation_id: "q",
  area: a,
  category: c,
  category_ar: ar,
  includes_en: c + " text",
  includes_ar: null,
  sort_order: sort,
  amount_jod: amount,
  line_count: lines,
});
const areas = [
  area("Bedroom", 3, 1333.666, 50, "amount", 50),
  area("", 1, 21.75, 0, "amount", 0, 1),
  area("Kitchen", 2, 159, 15.9, "percent", 10),
  area("Empty", 4, 0, 0, "amount", 30, 0),
];
const cats = [
  cat("Kitchen", "Countertop", 20, 120),
  cat("Kitchen", "Cabinets", 10, 39, 1, "الخزائن"),
  cat("Kitchen", "Accessories", 30, 0, 0),
  cat("", "Cabinets", 10, 21.75),
  cat("Bedroom", "Handles", 1000, 333.333),
  cat("Bedroom", "Cabinets", 10, 1000.333),
];
const q: PaperQuotation = {
  subtotal_jod: 1448.516,
  discount_kind: "amount",
  discount_value: 100,
  discount_jod: 100,
  tax_pct: 16,
  tax_jod: 215.763,
  total_jod: 1564.279,
};
const totals: AreaTotalsRow[] = [
  { area: "", name_ar: null, sort_order: 1, subtotal_jod: 21.75, area_discount_jod: 0, net_jod: 21.75, share_discount_jod: 1.502, tax_jod: 3.24, total_jod: 23.488 },
  { area: "Kitchen", name_ar: "المطبخ", sort_order: 2, subtotal_jod: 159, area_discount_jod: 15.9, net_jod: 143.1, share_discount_jod: 9.879, tax_jod: 21.315, total_jod: 154.536 },
  { area: "Bedroom", name_ar: null, sort_order: 3, subtotal_jod: 1333.666, area_discount_jod: 50, net_jod: 1283.666, share_discount_jod: 88.619, tax_jod: 191.208, total_jod: 1386.255 },
];

describe("the combined paper", () => {
  const p = buildPaper(q, areas, cats, totals, null)!;
  it("areas with lines, in their order; rows with lines, in theirs", () => {
    expect(p.single).toBe(false);
    expect(p.areas.map((a) => a.name)).toEqual(["", "Kitchen", "Bedroom"]);
    expect(p.areas[1].rows.map((r) => [r.category, r.amount])).toEqual([
      ["Cabinets", 39],
      ["Countertop", 120],
    ]);
    expect(p.areas[2].rows.map((r) => r.category)).toEqual(["Cabinets", "Handles"]);
  });
  it("area figures and the quotation's own totals, untouched", () => {
    expect(p.areas[1]).toMatchObject({ subtotal: 159, discount: 15.9, discountPercent: 10, net: 143.1, nameAr: "المطبخ" });
    expect(p.areas[2]).toMatchObject({ subtotal: 1333.666, discount: 50, discountPercent: null, net: 1283.666, nameAr: "Bedroom" });
    expect(p.totals).toEqual({
      subtotal: 1448.516,
      areaDiscount: 0,
      areaDiscountPercent: null,
      discount: 100,
      discountPercent: null,
      taxPct: 16,
      tax: 215.763,
      total: 1564.279,
    });
  });
  it("Arabic falls back to English", () => {
    expect(p.areas[1].rows[0]).toMatchObject({
      categoryAr: "الخزائن",
      includesEn: "Cabinets text",
      includesAr: "Cabinets text",
      countertop: null,
    });
    expect(p.areas[1].rows[1].categoryAr).toBe("Countertop");
  });
  it("a percent discount on the whole is named", () => {
    const p2 = buildPaper({ ...q, discount_kind: "percent", discount_value: 7, discount_jod: 101.396 }, areas, cats, totals, null)!;
    expect(p2.totals.discountPercent).toBe(7);
  });
});

describe("one area printed alone", () => {
  it("Kitchen: its own discount and its share of the project discount, on two lines", () => {
    const p = buildPaper(q, areas, cats, totals, "Kitchen")!;
    expect(p.single).toBe(true);
    expect(p.areas).toHaveLength(1);
    expect(p.totals).toEqual({
      subtotal: 159,
      areaDiscount: 15.9,
      areaDiscountPercent: 10,
      discount: 9.879,
      discountPercent: null,
      taxPct: 16,
      tax: 21.315,
      total: 154.536,
    });
    const t = p.totals;
    expect(Math.round((t.subtotal - t.areaDiscount - t.discount + t.tax) * 1000) / 1000).toBe(t.total);
  });
  it("the three areas add up to the quotation", () => {
    const parts = ["", "Kitchen", "Bedroom"].map((a) => buildPaper(q, areas, cats, totals, a)!.totals);
    const sum = (k: "tax" | "total") => Math.round(parts.reduce((s, t) => s + t[k], 0) * 1000) / 1000;
    expect(sum("tax")).toBe(q.tax_jod);
    expect(sum("total")).toBe(q.total_jod);
  });
  it("each discount line names its own percent", () => {
    const noHeader = { ...q, discount_value: 0, discount_jod: 0 };
    const t0 = totals.map((t) => ({ ...t, share_discount_jod: 0 }));
    expect(buildPaper(noHeader, areas, cats, t0, "Kitchen")!.totals).toMatchObject({
      areaDiscount: 15.9,
      areaDiscountPercent: 10,
      discount: 0,
      discountPercent: null,
    });
    expect(buildPaper(noHeader, areas, cats, t0, "Bedroom")!.totals).toMatchObject({ areaDiscount: 50, areaDiscountPercent: null });
    const pct = { ...q, discount_kind: "percent" as const, discount_value: 7, discount_jod: 101.396 };
    expect(buildPaper(pct, areas, cats, totals, "")!.totals).toMatchObject({ areaDiscount: 0, discount: 1.502, discountPercent: 7 });
    expect(buildPaper(pct, areas, cats, totals, "Kitchen")!.totals).toMatchObject({
      areaDiscountPercent: 10,
      discount: 9.879,
      discountPercent: 7,
    });
  });
  it("nothing to print", () => {
    expect(buildPaper(q, areas, cats, totals, "Empty")).toBeNull();
    expect(buildPaper(q, areas, cats, totals, "Nope")).toBeNull();
    expect(buildPaper(q, areas, cats, [], "Kitchen")).toBeNull();
    expect(buildPaper(q, [], [], [], null)).toBeNull();
  });
});

describe("helpers", () => {
  it("area parameter", () => {
    expect(areaToParam("")).toBe("__general");
    expect(areaToParam("Kitchen")).toBe("Kitchen");
    expect(paramToArea("__general")).toBe("");
    expect(paramToArea(" Kitchen ")).toBe("Kitchen");
    expect(paramToArea(undefined)).toBeNull();
    expect(paramToArea("")).toBeNull();
  });
  it("printable areas", () => {
    expect(printableAreas(areas).map((a) => a.name)).toEqual(["", "Kitchen", "Bedroom"]);
  });
  it("date and amount", () => {
    expect(paperDate("2026-11-27")).toBe("27 / 11 / 2026");
    expect(paperDate(null)).toBe("");
    expect(paperAmount(1443.62)).toBe("1,443.620");
    expect(paperAmount(0)).toBe("0.000");
  });
  it("margin after discounts", () => {
    // all costs known: 229.500 of lines, 32.950 of discounts, cost 150
    expect(marginAfterDiscounts(229.5, 150, 229.5, 32.95)).toEqual({ revenue: 196.55, margin: 46.55 });
    // half the lines have a known cost: they carry half the discount
    expect(marginAfterDiscounts(100, 60, 200, 20)).toEqual({ revenue: 90, margin: 30 });
    expect(marginAfterDiscounts(0, 0, 0, 0)).toEqual({ revenue: 0, margin: 0 });
  });
});

describe("countertop parts under the Countertop row", () => {
  // The worked example of supabase/tests/21a_countertop_checks.sql (C3):
  // work surface 2.75 m 330.000, cladding 2.62 m 314.400, waterfall 0.88 m 105.600,
  // two cut-outs 30.000 = 780.000; a plinth at zero has no line and is not printed.
  const part = (
    id: string,
    kind: PaperCountertopInput["parts"][number]["kind"],
    en: string,
    ar: string | null,
    sort: number,
    metres: number | null,
    amount: number,
    qty = 1,
    item: string | null = "line-" + id,
  ) => ({
    id,
    countertop_id: "c1",
    kind,
    label_en: en,
    label_ar: ar,
    length_mm: null,
    width_mm: null,
    qty,
    sort_order: sort,
    metres,
    amount_jod: amount,
    item_id: item,
    auto: false,
  });
  const ct: PaperCountertopInput = {
    id: "c1",
    quotation_id: "q",
    area: "Kitchen",
    material_id: "m",
    material_name_en: "TEST quartz",
    material_name_ar: null,
    list_price_per_m_jod: 120,
    price_per_m_jod: 120,
    cost_per_m_jod: 70,
    list_cutout_price_jod: 15,
    cutout_price_jod: 15,
    cutout_cost_jod: 8,
    overhang_mm: 20,
    upstand_height_mm: 100,
    cladding_height_mm: 600,
    depth_mm: 600,
    run_mm: 2750,
    parts: [
      part("p3", "cutout", "Cut-outs", "فتحات", 3, null, 30, 2),
      part("p0", "top", "Work surface", "سطح العمل", 0, 2.75, 330),
      part("p4", "plinth", "Plinth", null, 4, 0, 0, 1, null),
      part("p1", "cladding", "Wall cladding", null, 1, 2.62, 314.4),
      part("p2", "waterfall", "Waterfall side", null, 2, 0.88, 105.6),
    ],
  };
  const kitchenCats = [cat("Kitchen", "Cabinets", 10, 450, 5), cat("Kitchen", "Countertop", 20, 780, 4)];
  const kitchen = [area("Kitchen", 1, 1230, 0, "amount", 0, 9)];
  const hq: PaperQuotation = { ...q, subtotal_jod: 1230, discount_value: 0, discount_jod: 0, tax_jod: 196.8, total_jod: 1426.8 };

  it("material and charged parts, in order; the amounts are the stored ones", () => {
    const p = buildPaper(hq, kitchen, kitchenCats, [], null, [ct])!;
    const row = p.areas[0].rows[1];
    expect(row.category).toBe("Countertop");
    expect(row.amount).toBe(780);
    expect(row.countertop).toEqual({
      material: "TEST quartz",
      materialAr: "TEST quartz",
      parts: [
        { label: "Work surface", labelAr: "سطح العمل", metres: 2.75, pieces: null, amount: 330 },
        { label: "Wall cladding", labelAr: "Wall cladding", metres: 2.62, pieces: null, amount: 314.4 },
        { label: "Waterfall side", labelAr: "Waterfall side", metres: 0.88, pieces: null, amount: 105.6 },
        { label: "Cut-outs", labelAr: "فتحات", metres: null, pieces: 2, amount: 30 },
      ],
    });
    const sum = row.countertop!.parts.reduce((s, x) => s + x.amount, 0);
    expect(Math.round(sum * 1000) / 1000).toBe(row.amount);
    expect(p.areas[0].rows[0].countertop).toBeNull();
  });

  it("no countertop for the area, or none passed: a plain row", () => {
    expect(buildPaper(hq, kitchen, kitchenCats, [], null)!.areas[0].rows[1].countertop).toBeNull();
    expect(buildPaper(hq, kitchen, kitchenCats, [], null, [{ ...ct, area: "Other" }])!.areas[0].rows[1].countertop).toBeNull();
    expect(buildPaper(hq, kitchen, kitchenCats, [], null, [{ ...ct, parts: [] }])!.areas[0].rows[1].countertop).toBeNull();
  });
});
