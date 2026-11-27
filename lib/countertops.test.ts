import { describe, expect, it } from "vitest";
import { countertopMetres, countertopPerMetre, workSurface } from "./countertops";

// Same figures as supabase/tests/21a_countertop_checks.sql (C2, C3, C4).

describe("price per metre", () => {
  it("per metre, per m2, per sheet (C2)", () => {
    expect(countertopPerMetre(120, "lm", null, null, 600)).toBe(120);
    expect(countertopPerMetre(200, "m2", 3200, 1600, 600)).toBe(120);
    expect(countertopPerMetre(768, "sheet", 3200, 1600, 600)).toBe(90);
    expect(countertopPerMetre(400, "sheet", 3200, 1600, 600)).toBe(46.875);
    expect(countertopPerMetre(200, "m2", null, null, 650)).toBe(130);
  });
  it("a sheet with no size cannot be priced", () => {
    expect(countertopPerMetre(768, "sheet", null, 1600, 600)).toBeNull();
    expect(countertopPerMetre(768, "sheet", 0, 1600, 600)).toBeNull();
  });
});

describe("metres, rounded up to 0.01", () => {
  it("exact values stay exact", () => {
    expect(countertopMetres(900 * 600, 600)).toBe(0.9);
    expect(countertopMetres(2750 * 600, 600)).toBe(2.75);
    expect(countertopMetres(880 * 600, 600)).toBe(0.88);
    expect(countertopMetres(333.3 * 600 * 3, 600)).toBe(1);
  });
  it("anything over goes up (C3, C4)", () => {
    expect(countertopMetres(2750 * 570, 600)).toBe(2.62); // 2.6125
    expect(countertopMetres(2300 * 620, 600)).toBe(2.38); // 2.3767
    expect(countertopMetres(1, 600)).toBe(0.01);
    expect(countertopMetres(1200 * 800, 600)).toBe(1.6);
  });
  it("nothing gives nothing", () => {
    expect(countertopMetres(0, 600)).toBe(0);
    expect(countertopMetres(1000, 0)).toBe(0);
  });
});

describe("work surface", () => {
  const cabs = [
    { qty: 1, width_mm: 900, depth_mm: 580, has_countertop: true },
    { qty: 1, width_mm: 600, depth_mm: 580, has_countertop: true },
    { qty: 1, width_mm: 800, depth_mm: 580, has_countertop: true },
    { qty: 1, width_mm: 450, depth_mm: 580, has_countertop: true },
    { qty: 1, width_mm: 900, depth_mm: 350, has_countertop: false },
    { qty: 1, width_mm: null, depth_mm: 580, has_countertop: true },
  ];
  it("the worked example: 2750 mm of cabinets -> 2.75 m (C3)", () => {
    const w = workSurface(cabs, 20);
    expect(w.runMm).toBe(2750);
    expect(w.ignored).toBe(1);
    expect(countertopMetres(w.areaMm2, 600)).toBe(2.75);
  });
  it("quantity counts; a deeper overhang gives more (C4, C5)", () => {
    expect(countertopMetres(workSurface([{ qty: 2, width_mm: 900, depth_mm: 580, has_countertop: true }], 20).areaMm2, 600)).toBe(1.8);
    expect(countertopMetres(workSurface(cabs.slice(0, 3), 40).areaMm2, 600)).toBe(2.38);
  });
});
