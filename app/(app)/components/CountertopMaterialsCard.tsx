"use client";

import { useId, useState } from "react";
import { useRouter } from "next/navigation";
import { LayoutPanelTop, Pencil, Plus } from "lucide-react";
import { createClient } from "@/lib/supabase-browser";
import { useLang } from "@/components/lang-provider";
import { jod } from "@/lib/utils";
import {
  countertopPerMetre,
  type CountertopMaterialRow,
  type CountertopPriceUnit,
  type CountertopSettings,
} from "@/lib/countertops";
import type { TKey } from "@/lib/i18n";

export type SupplierOption = { id: string; name: string };

const UNITS: CountertopPriceUnit[] = ["lm", "m2", "sheet"];
const UNIT_KEY: Record<CountertopPriceUnit, TKey> = {
  lm: "countertopUnitLm",
  m2: "countertopUnitM2",
  sheet: "countertopUnitSheet",
};

type FormState = {
  name_en: string;
  name_ar: string;
  supplier_id: string;
  price_unit: CountertopPriceUnit;
  length_mm: string;
  width_mm: string;
  thickness_mm: string;
  cost_jod: string;
  price_jod: string;
  cutout_cost_jod: string;
  cutout_price_jod: string;
  notes: string;
  is_active: boolean;
};

const str = (n: number | null | undefined) => (n == null ? "" : String(n));

function fromMaterial(m: CountertopMaterialRow | null): FormState {
  return {
    name_en: m?.name_en ?? "",
    name_ar: m?.name_ar ?? "",
    supplier_id: m?.supplier_id ?? "",
    price_unit: m?.price_unit ?? "lm",
    length_mm: str(m?.length_mm),
    width_mm: str(m?.width_mm),
    thickness_mm: str(m?.thickness_mm),
    cost_jod: m ? String(m.cost_jod) : "0",
    price_jod: m ? String(m.price_jod) : "0",
    cutout_cost_jod: m ? String(m.cutout_cost_jod) : "0",
    cutout_price_jod: m ? String(m.cutout_price_jod) : "0",
    notes: m?.notes ?? "",
    is_active: m?.is_active ?? true,
  };
}

const num = (s: string) => (s.trim() === "" ? null : Number(s));

function MaterialForm({
  material,
  suppliers,
  settings,
  onClose,
}: {
  material: CountertopMaterialRow | null;
  suppliers: SupplierOption[];
  settings: CountertopSettings;
  onClose: () => void;
}) {
  const { t } = useLang();
  const router = useRouter();
  const uid = useId();
  const [form, setForm] = useState<FormState>(() => fromMaterial(material));
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const set =
    (key: keyof FormState) =>
    (e: React.ChangeEvent<HTMLInputElement | HTMLTextAreaElement | HTMLSelectElement>) => {
      // A message about a field goes away as soon as the form changes.
      setError(null);
      setForm((p) => ({ ...p, [key]: e.target.value }));
    };

  const depth = Number(settings.countertop_depth_mm);
  const len = num(form.length_mm);
  const wid = num(form.width_mm);
  const perPrice = countertopPerMetre(Number(form.price_jod), form.price_unit, len, wid, depth);
  const perCost = countertopPerMetre(Number(form.cost_jod), form.price_unit, len, wid, depth);

  async function handleSave() {
    setError(null);
    if (!form.name_en.trim()) {
      setError(t("countertopNameRequired"));
      return;
    }
    const money = [form.cost_jod, form.price_jod, form.cutout_cost_jod, form.cutout_price_jod].map(Number);
    const sizes = [len, wid, num(form.thickness_mm)];
    if (
      money.some((n) => !Number.isFinite(n) || n < 0) ||
      sizes.some((n) => n !== null && (!Number.isFinite(n) || n <= 0))
    ) {
      setError(t("countertopInvalid"));
      return;
    }
    if (form.price_unit === "sheet" && (len === null || wid === null)) {
      setError(t("countertopSheetNeedsSize"));
      return;
    }
    const payload = {
      name_en: form.name_en.trim(),
      name_ar: form.name_ar.trim() || null,
      supplier_id: form.supplier_id || null,
      price_unit: form.price_unit,
      length_mm: len,
      width_mm: wid,
      thickness_mm: num(form.thickness_mm),
      cost_jod: money[0],
      price_jod: money[1],
      cutout_cost_jod: money[2],
      cutout_price_jod: money[3],
      notes: form.notes.trim() || null,
      ...(material ? { is_active: form.is_active } : {}),
    };
    setSaving(true);
    const db = createClient().from("countertop_materials");
    const { error: err } = material
      ? await db.update(payload).eq("id", material.id)
      : await db.insert(payload);
    setSaving(false);
    if (err) {
      setError(err.message);
      return;
    }
    router.refresh();
    onClose();
  }

  const field = (key: keyof FormState, label: TKey, step: string, extra?: string) => (
    <div className={extra}>
      <label htmlFor={`${uid}-${key}`} className="block text-sm font-medium mb-1">
        {t(label)}
      </label>
      <input
        id={`${uid}-${key}`}
        className="input"
        type="number"
        min="0"
        step={step}
        dir="ltr"
        value={form[key] as string}
        onChange={set(key)}
      />
    </div>
  );

  return (
    <div className="border border-line rounded-lg p-4 mt-4 space-y-3">
      <h3 className="text-sm font-semibold">
        {t(material ? "countertopEditMaterial" : "countertopAddMaterial")}
      </h3>
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3">
        <div>
          <label htmlFor={`${uid}-name_en`} className="block text-sm font-medium mb-1">
            {t("nameEn")} *
          </label>
          <input id={`${uid}-name_en`} className="input" value={form.name_en} onChange={set("name_en")} />
        </div>
        <div>
          <label htmlFor={`${uid}-name_ar`} className="block text-sm font-medium mb-1">
            {t("nameAr")}
          </label>
          <input id={`${uid}-name_ar`} className="input" dir="rtl" value={form.name_ar} onChange={set("name_ar")} />
        </div>
        <div>
          <label htmlFor={`${uid}-supplier`} className="block text-sm font-medium mb-1">
            {t("supplier")}
          </label>
          <select id={`${uid}-supplier`} className="input" value={form.supplier_id} onChange={set("supplier_id")}>
            <option value="">—</option>
            {suppliers.map((s) => (
              <option key={s.id} value={s.id}>
                {s.name}
              </option>
            ))}
          </select>
        </div>
        <div>
          <label htmlFor={`${uid}-unit`} className="block text-sm font-medium mb-1">
            {t("countertopPricedPer")}
          </label>
          <select id={`${uid}-unit`} className="input" value={form.price_unit} onChange={set("price_unit")}>
            {UNITS.map((u) => (
              <option key={u} value={u}>
                {t(UNIT_KEY[u])}
              </option>
            ))}
          </select>
        </div>
        {field("length_mm", "countertopLength", "1")}
        {field("width_mm", "countertopWidth", "1")}
        {field("thickness_mm", "countertopThickness", "1")}
        {form.price_unit === "lm" && (
          <p className="text-xs text-slate sm:col-span-2 lg:col-span-4">{t("countertopSizeOptional")}</p>
        )}
        {field("cost_jod", "countertopCost", "0.001")}
        {field("price_jod", "countertopRetail", "0.001")}
        {field("cutout_cost_jod", "countertopCutoutCost", "0.001")}
        {field("cutout_price_jod", "countertopCutoutPrice", "0.001")}
        <div className="sm:col-span-2">
          <label htmlFor={`${uid}-notes`} className="block text-sm font-medium mb-1">
            {t("notes")}
          </label>
          <input id={`${uid}-notes`} className="input" value={form.notes} onChange={set("notes")} />
        </div>
        {material && (
          <label className="flex items-center gap-2 cursor-pointer select-none self-end pb-2">
            <input
              type="checkbox"
              className="w-4 h-4 accent-brass"
              checked={form.is_active}
              onChange={(e) => setForm((p) => ({ ...p, is_active: e.target.checked }))}
            />
            <span className="text-sm font-medium">{t("active")}</span>
          </label>
        )}
      </div>

      {perPrice !== null && perCost !== null ? (
        <p className="text-xs text-slate">
          {t("countertopPerMetrePreview")
            .split(/(\{price\}|\{cost\})/)
            .map((part, i) =>
              part === "{price}" || part === "{cost}" ? (
                <span key={i} dir="ltr" className="[unicode-bidi:isolate]">
                  {jod(part === "{price}" ? perPrice : perCost)}
                </span>
              ) : (
                part
              ),
            )}
        </p>
      ) : (
        // The same message is shown as an error after a failed save; show it once.
        error !== t("countertopSheetNeedsSize") && (
          <p className="text-xs text-rust">{t("countertopSheetNeedsSize")}</p>
        )
      )}
      {error && <p className="text-rust text-sm">{error}</p>}
      <div className="flex gap-2">
        <button type="button" className="btn-primary" disabled={saving} onClick={handleSave}>
          {t("save")}
        </button>
        <button type="button" className="btn-ghost" onClick={onClose}>
          {t("cancel")}
        </button>
      </div>
    </div>
  );
}

function SettingsBlock({ settings }: { settings: CountertopSettings }) {
  const { t } = useLang();
  const router = useRouter();
  const uid = useId();
  const [v, setV] = useState({
    overhang: String(settings.countertop_overhang_mm),
    depth: String(settings.countertop_depth_mm),
    cladding: String(settings.countertop_cladding_height_mm),
    upstand: String(settings.countertop_upstand_height_mm),
  });
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function handleSave() {
    setError(null);
    const o = Number(v.overhang);
    const d = Number(v.depth);
    const c = Number(v.cladding);
    const u = Number(v.upstand);
    if (
      !(o >= 0 && o <= 500) ||
      !(d >= 100 && d <= 2000) ||
      !(c > 0) ||
      !(u > 0) ||
      v.overhang.trim() === ""
    ) {
      setError(t("countertopSettingsInvalid"));
      return;
    }
    setSaving(true);
    const { error: err } = await createClient()
      .from("pricing_settings")
      .update({
        countertop_overhang_mm: o,
        countertop_depth_mm: d,
        countertop_cladding_height_mm: c,
        countertop_upstand_height_mm: u,
      })
      .eq("id", true);
    setSaving(false);
    if (err) {
      setError(err.message);
      return;
    }
    router.refresh();
  }

  const items: Array<[keyof typeof v, TKey]> = [
    ["overhang", "countertopOverhang"],
    ["depth", "countertopDepth"],
    ["cladding", "countertopCladdingHeight"],
    ["upstand", "countertopUpstandHeight"],
  ];

  return (
    <div className="pt-4 mt-4 border-t border-line space-y-3">
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3">
        {items.map(([key, label]) => (
          <div key={key}>
            <label htmlFor={`${uid}-${key}`} className="block text-sm font-medium mb-1">
              {t(label)}
            </label>
            <input
              id={`${uid}-${key}`}
              className="input"
              type="number"
              min="0"
              step="1"
              dir="ltr"
              value={v[key]}
              onChange={(e) => setV((p) => ({ ...p, [key]: e.target.value }))}
            />
          </div>
        ))}
      </div>
      <p className="text-xs text-slate">{t("countertopSettingsHelp")}</p>
      {error && <p className="text-rust text-sm">{error}</p>}
      <button type="button" className="btn-primary" disabled={saving} onClick={handleSave}>
        {t("save")}
      </button>
    </div>
  );
}

export function CountertopMaterialsCard({
  materials,
  settings,
  settingsLoaded,
  suppliers,
}: {
  materials: CountertopMaterialRow[];
  settings: CountertopSettings;
  settingsLoaded: boolean;
  suppliers: SupplierOption[];
}) {
  const { t } = useLang();
  const [open, setOpen] = useState(false);
  // undefined = form closed, null = adding, row = editing
  const [editing, setEditing] = useState<CountertopMaterialRow | null | undefined>(undefined);

  const depth = Number(settings.countertop_depth_mm);

  return (
    <div className="mb-4">
      <button
        type="button"
        className="btn-ghost flex items-center gap-2"
        onClick={() => setOpen((o) => !o)}
      >
        <LayoutPanelTop size={16} />
        {t("countertopMaterials")}
      </button>
      {open && (
        <div className="card p-4 mt-2 max-w-5xl">
          <div className="overflow-x-auto">
            <table className="w-full text-sm">
              <thead>
                <tr className="border-b border-line bg-mist">
                  <th className="text-start px-3 py-2 font-medium">{t("name")}</th>
                  <th className="text-start px-3 py-2 font-medium">{t("countertopSize")}</th>
                  <th className="text-start px-3 py-2 font-medium">{t("countertopPricedPer")}</th>
                  <th className="text-start px-3 py-2 font-medium">{t("countertopCost")}</th>
                  <th className="text-start px-3 py-2 font-medium">{t("countertopRetail")}</th>
                  <th className="text-start px-3 py-2 font-medium">{t("countertopPerMetre")}</th>
                  <th className="text-start px-3 py-2 font-medium">{t("countertopCutout")}</th>
                  <th className="text-start px-3 py-2 font-medium">{t("active")}</th>
                  <th className="px-3 py-2" />
                </tr>
              </thead>
              <tbody>
                {materials.map((m) => {
                  const perPrice = countertopPerMetre(Number(m.price_jod), m.price_unit, m.length_mm, m.width_mm, depth);
                  const perCost = countertopPerMetre(Number(m.cost_jod), m.price_unit, m.length_mm, m.width_mm, depth);
                  const size = [m.length_mm, m.width_mm, m.thickness_mm];
                  return (
                    <tr
                      key={m.id}
                      className={`border-b border-line last:border-0 ${m.is_active ? "" : "opacity-60"}`}
                    >
                      <td className="px-3 py-2">
                        <div className="font-medium">{m.name_en}</div>
                        {m.name_ar && (
                          <div className="text-slate text-xs" dir="rtl">
                            {m.name_ar}
                          </div>
                        )}
                      </td>
                      <td className="px-3 py-2 tabular-nums text-slate" dir="ltr">
                        {size.every((n) => n == null) ? "—" : size.map((n) => n ?? "—").join(" × ")}
                      </td>
                      <td className="px-3 py-2">{t(UNIT_KEY[m.price_unit])}</td>
                      <td className="px-3 py-2 tabular-nums" dir="ltr">{jod(Number(m.cost_jod))}</td>
                      <td className="px-3 py-2 tabular-nums" dir="ltr">{jod(Number(m.price_jod))}</td>
                      <td className="px-3 py-2 tabular-nums" dir="ltr">
                        {perPrice === null ? "—" : jod(perPrice)}
                        {perCost !== null && (
                          <div className="text-xs text-slate">{jod(perCost)}</div>
                        )}
                      </td>
                      <td className="px-3 py-2 tabular-nums" dir="ltr">
                        {Number(m.cutout_price_jod) === 0 ? "—" : jod(Number(m.cutout_price_jod))}
                      </td>
                      <td className="px-3 py-2">{t(m.is_active ? "active" : "inactive")}</td>
                      <td className="px-3 py-2">
                        <button
                          type="button"
                          className="btn-ghost p-2"
                          aria-label={t("countertopEditMaterial")}
                          onClick={() => setEditing(m)}
                        >
                          <Pencil size={15} />
                        </button>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>

          {editing === undefined && (
            <button
              type="button"
              className="btn-ghost flex items-center gap-2 mt-3"
              onClick={() => setEditing(null)}
            >
              <Plus size={16} />
              {t("countertopAddMaterial")}
            </button>
          )}
          {editing !== undefined && (
            <MaterialForm
              key={editing?.id ?? "new"}
              material={editing}
              suppliers={suppliers}
              settings={settings}
              onClose={() => setEditing(undefined)}
            />
          )}

          {settingsLoaded && (
            <SettingsBlock
              key={JSON.stringify(settings)}
              settings={settings}
            />
          )}
        </div>
      )}
    </div>
  );
}
