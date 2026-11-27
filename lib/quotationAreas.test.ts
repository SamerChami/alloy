import { describe, expect, it } from "vitest";
import {
  areaKey,
  areaTotals,
  categoryChoices,
  categoryKey,
  discountOn,
  groupByAreaCategory,
  type QuotationAreaCategoryRow,
  type QuotationAreaRow,
  type QuoteCategoryRow,
} from "./quotationAreas";
import { quotationTotals } from "./quotationTotals";

// The worked example of supabase/tests/20d_area_checks.sql (A3, A4). The
// database trigger must give the same figures.
const lines = [
  { section: " Kitchen", qty: 2, unitPriceJod: 19.5 },
  { section: "Kitchen", qty: 1, unitPriceJod: 120 },
  { section: null, qty: 3, unitPriceJod: 7.25 },
  { section: "Bedroom", qty: 1, unitPriceJod: 1000.333 },
  { section: "Bedroom", qty: 1, unitPriceJod: 333.333 },
];
const discounts = [
  { name: "Kitchen", discountKind: "percent" as const, discountValue: 10 },
  { name: "Bedroom", discountKind: "amount" as const, discountValue: 50 },
];

describe("area totals", () => {
  it("the worked example (A3)", () => {
    const t = areaTotals(lines, discounts, { discountKind: "amount", discountValue: 100, taxPct: 16 });
    expect(t.areas).toEqual([
      { name: "Kitchen", subtotal: 159, discount: 15.9, net: 143.1 },
      { name: "", subtotal: 21.75, discount: 0, net: 21.75 },
      { name: "Bedroom", subtotal: 1333.666, discount: 50, net: 1283.666 },
    ]);
    expect(t.linesTotal).toBe(1514.416);
    expect(t.areaDiscount).toBe(65.9);
    expect(t.subtotal).toBe(1448.516);
    expect(t.discount).toBe(100);
    expect(t.tax).toBe(215.763);
    expect(t.total).toBe(1564.279);
  });

  it("7 % on the whole (A4)", () => {
    const t = areaTotals(lines, discounts, { discountKind: "percent", discountValue: 7, taxPct: 16 });
    expect([t.discount, t.tax, t.total]).toEqual([101.396, 215.539, 1562.659]);
  });

  it("with no area discount it equals the Stage 20a totals", () => {
    const opts = { discountKind: "percent" as const, discountValue: 10, taxPct: 16 };
    const a = areaTotals(lines, [], opts);
    const b = quotationTotals(lines, opts);
    expect({ subtotal: a.subtotal, discount: a.discount, net: a.net, tax: a.tax, total: a.total }).toEqual(b);
    expect(a.areaDiscount).toBe(0);
  });

  it("an area discount is never more than its area; a discount for an area with no lines is ignored", () => {
    const t = areaTotals(
      [{ section: "K", qty: 1, unitPriceJod: 40 }],
      [
        { name: "K", discountKind: "amount", discountValue: 500 },
        { name: "Gone", discountKind: "amount", discountValue: 10 },
      ],
      { discountKind: "amount", discountValue: 0, taxPct: 16 },
    );
    expect(t.areas).toEqual([{ name: "K", subtotal: 40, discount: 40, net: 0 }]);
    expect(t.total).toBe(0);
  });

  it("discountOn caps a percent at 100 and ignores negatives", () => {
    expect(discountOn(80, "percent", 150)).toBe(80);
    expect(discountOn(80, "amount", -5)).toBe(0);
    expect(discountOn(159, "percent", 10)).toBe(15.9);
  });
});

describe("grouping", () => {
  const mk = (id: string, section: string | null, category: string | null, sort: number, price: number) => ({
    id,
    section,
    category,
    sort_order: sort,
    qty: 1,
    unit_price_jod: price,
  });
  const area = (name: string, sort: number): QuotationAreaRow => ({
    quotation_id: "q",
    name,
    name_ar: null,
    sort_order: sort,
    discount_kind: "amount",
    discount_value: 0,
    subtotal_jod: 0,
    discount_jod: 0,
    net_jod: 0,
    line_count: 1,
  });
  const cat = (a: string, c: string, sort: number): QuotationAreaCategoryRow => ({
    quotation_id: "q",
    area: a,
    category: c,
    category_ar: null,
    includes_en: null,
    includes_ar: null,
    sort_order: sort,
    amount_jod: 0,
    line_count: 1,
  });

  it("areas by their row order, categories by theirs, lines by sort order", () => {
    const g = groupByAreaCategory(
      [
        mk("a", "Bedroom", "Cabinets", 1, 10),
        mk("b", "Kitchen ", "Accessories", 2, 5),
        mk("c", "Kitchen", "", 3, 100),
        mk("d", "Kitchen", "Cabinets", 4, 50),
        mk("e", "New", null, 5, 1),
      ],
      [area("Kitchen", 1), area("Bedroom", 2)],
      [cat("Kitchen", "Cabinets", 10), cat("Kitchen", "Accessories", 30)],
    );
    expect(g.map((x) => x.area)).toEqual(["Kitchen", "Bedroom", "New"]);
    expect(g[0].categories.map((c) => [c.category, c.amount, c.lines.map((l) => l.id)])).toEqual([
      ["Cabinets", 150, ["c", "d"]],
      ["Accessories", 5, ["b"]],
    ]);
    expect(g[0].subtotal).toBe(155);
    expect(g[2].row).toBeNull();
    expect(g[2].categories[0].category).toBe("Cabinets");
  });

  it("keys", () => {
    expect(areaKey("  Kitchen ")).toBe("Kitchen");
    expect(areaKey(null)).toBe("");
    expect(categoryKey("  ")).toBe("Cabinets");
    expect(categoryKey(" Countertop ")).toBe("Countertop");
  });

  it("category choices: active standard ones in order, then others in use, no duplicates", () => {
    const std: QuoteCategoryRow[] = [
      { id: "3", name_en: "Accessories", name_ar: null, includes_en: null, includes_ar: null, sort_order: 30, is_active: true },
      { id: "1", name_en: "Cabinets", name_ar: null, includes_en: null, includes_ar: null, sort_order: 10, is_active: true },
      { id: "2", name_en: "Countertop", name_ar: null, includes_en: null, includes_ar: null, sort_order: 20, is_active: false },
    ];
    expect(categoryChoices(std, ["Handles", "cabinets", null, "Handles"])).toEqual(["Cabinets", "Accessories", "Handles"]);
  });
});
