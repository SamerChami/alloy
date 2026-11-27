import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase-server";
import { ComponentsShell } from "./ComponentsShell";
import type { Component } from "./types";
import type { BandingType } from "../products/bom_types";
import {
  COUNTERTOP_MATERIAL_COLUMNS,
  COUNTERTOP_SETTINGS_COLUMNS,
  type CountertopMaterialRow,
  type CountertopSettings,
} from "@/lib/countertops";
import type { SupplierOption } from "./CountertopMaterialsCard";

const OFFICE_ROLES = [
  "admin",
  "sales_manager",
  "design_manager",
  "production_manager",
  "analyzing_manager",
];

export default async function ComponentsPage({
  searchParams,
}: {
  searchParams: Promise<{ inactive?: string }>;
}) {
  const showInactive = (await searchParams).inactive === "1";
  const supabase = await createClient();

  const {
    data: { user },
  } = await supabase.auth.getUser();

  // Profile first: money is office-only (Stage 18d), so non-office users are
  // sent away before any query on `products` runs.
  const { data: profile } = await supabase
    .from("profiles")
    .select("role")
    .eq("id", user?.id ?? "")
    .single();

  if (!OFFICE_ROLES.includes(profile?.role ?? "")) redirect("/dashboard");

  const [
    { data: components },
    { data: bandingTypes },
    { data: ctMaterials },
    { data: ctSettings },
    { data: suppliers },
  ] = await Promise.all([
    supabase
    .from("products")
    .select(
      "id, sku, code, name_en, name_ar, subcategory, unit, unit_price_jod, cost_jod, track_stock, stock_qty, reorder_level, width_mm, height_mm, depth_mm, description, drive_url, is_active, takes_countertop"
    )
    .eq("item_kind", "component")
    .eq("is_active", !showInactive)
    .order("subcategory")
    .order("name_en"),
    supabase
      .from("banding_types")
      .select("id, name, price_per_m_jod, is_active")
      .order("name"),
    supabase
      .from("countertop_materials")
      .select(COUNTERTOP_MATERIAL_COLUMNS)
      .order("name_en"),
    supabase.from("pricing_settings").select(COUNTERTOP_SETTINGS_COLUMNS).single(),
    supabase.from("suppliers").select("id, name").order("name"),
  ]);

  return (
    <ComponentsShell
      initialComponents={(components ?? []) as Component[]}
      isOffice={true}
      showInactive={showInactive}
      bandingTypes={(bandingTypes ?? []) as BandingType[]}
      countertopMaterials={(ctMaterials ?? []) as unknown as CountertopMaterialRow[]}
      countertopSettings={
        (ctSettings as unknown as CountertopSettings | null) ?? {
          // The database defaults, used only to price the material form's preview.
          countertop_overhang_mm: 20,
          countertop_depth_mm: 600,
          countertop_cladding_height_mm: 570,
          countertop_upstand_height_mm: 60,
        }
      }
      countertopSettingsLoaded={ctSettings != null}
      suppliers={(suppliers ?? []) as SupplierOption[]}
    />
  );
}
