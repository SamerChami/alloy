"use client";

import { useId, useState } from "react";
import Link from "next/link";
import { Check, Plus, Trash2, X } from "lucide-react";
import { useLang } from "@/components/lang-provider";
import { dict, type TKey } from "@/lib/i18n";
import { jod } from "@/lib/utils";
import {
  COUNTERTOP_TYPED_KINDS,
  countertopPerMetre,
  workSurface,
  type CountertopMaterialRow,
  type CountertopPartKind,
  type CountertopSettings,
  type QuotationCountertopPartRow,
} from "@/lib/countertops";
import type { QuotationItemRow } from "@/lib/quotations";
import type { AreaGroup, QuotationAreaRow } from "@/lib/quotationAreas";
import type { CountertopWithParts, NewCountertopPart } from "./QuotationEditor";

type Patch = Record<string, string | number | null>;

/** A number input that saves on blur, only when it changed and is valid. */
function NumberField({
  label,
  value,
  min = 0,
  max,
  step,
  nullable,
  disabled,
  className = "w-28",
  onSave,
  onInvalid,
}: {
  label: string;
  value: number | null;
  min?: number;
  max?: number;
  step: string;
  /** An empty box means "no value" (saved as null). */
  nullable?: boolean;
  disabled: boolean;
  className?: string;
  onSave: (n: number | null) => void;
  /** Called when the typed number is refused (not a number, or outside min/max). */
  onInvalid?: () => void;
}) {
  const id = useId();
  const [text, setText] = useState<string | null>(null);
  const shown = text ?? (value == null ? "" : String(Number(value)));

  function commit() {
    const raw = text;
    setText(null);
    if (raw === null) return;
    if (raw.trim() === "") {
      if (nullable && value != null) onSave(null);
      return;
    }
    const n = Number(raw);
    if (!Number.isFinite(n) || n < min || (max != null && n > max)) {
      onInvalid?.();
      return;
    }
    if (n === Number(value)) return;
    onSave(n);
  }

  return (
    <input
      id={id}
      className={`input px-2 tabular-nums ${className}`}
      type="number"
      min={min}
      max={max}
      step={step}
      dir="ltr"
      aria-label={label}
      disabled={disabled}
      value={shown}
      onChange={(e) => setText(e.target.value)}
      onBlur={commit}
    />
  );
}

/** A text input that saves on blur when changed. */
function TextField({
  label,
  value,
  dir,
  disabled,
  onSave,
}: {
  label: string;
  value: string | null;
  dir?: "ltr" | "rtl";
  disabled: boolean;
  onSave: (v: string | null) => void;
}) {
  const [text, setText] = useState<string | null>(null);
  const shown = text ?? value ?? "";
  function commit() {
    const raw = text;
    setText(null);
    if (raw === null) return;
    const v = raw.trim() === "" ? null : raw.trim();
    if (v === (value ?? null)) return;
    onSave(v);
  }
  return (
    <input
      className="input px-2 min-w-[8rem]"
      dir={dir}
      aria-label={label}
      disabled={disabled}
      value={shown}
      onChange={(e) => setText(e.target.value)}
      onBlur={commit}
    />
  );
}

export function CountertopsCard({
  groups,
  areas,
  lines,
  countertops,
  materials,
  settings,
  draft,
  busy,
  onSet,
  onUpdate,
  onRemove,
  onAddPart,
  onUpdatePart,
  onRemovePart,
}: {
  groups: AreaGroup<QuotationItemRow>[];
  areas: QuotationAreaRow[];
  lines: QuotationItemRow[];
  countertops: CountertopWithParts[];
  materials: CountertopMaterialRow[];
  settings: CountertopSettings | null;
  draft: boolean;
  busy: boolean;
  onSet: (area: string, materialId: string) => Promise<boolean>;
  onUpdate: (id: string, patch: Patch) => Promise<boolean>;
  onRemove: (id: string) => Promise<boolean>;
  onAddPart: (countertopId: string, row: NewCountertopPart) => Promise<boolean>;
  onUpdatePart: (id: string, patch: Patch) => Promise<boolean>;
  onRemovePart: (id: string) => Promise<boolean>;
}) {
  const { t, lang } = useLang();

  // Areas that have at least one line other than countertop lines, in the areas' order.
  const blocks = groups
    .map((g) => ({
      group: g,
      cabinets: lines.filter(
        (l) => (l.section ?? "") === g.area && l.price_source !== "countertop",
      ),
      countertop: countertops.find((c) => c.area === g.area) ?? null,
      row: areas.find((a) => a.name === g.area) ?? g.row,
    }))
    .filter((b) => b.cabinets.length > 0);

  // Nothing to show when frozen and no area has a countertop.
  if (blocks.length === 0 || (!draft && blocks.every((b) => !b.countertop))) return null;

  return (
    <div className="card p-5 space-y-5">
      <div>
        <h2 className="text-xs font-semibold text-slate uppercase tracking-wider">{t("countertops")}</h2>
        <p className="text-xs text-slate mt-1">{t("countertopsHelp")}</p>
      </div>
      {blocks.map((b) => {
        if (!draft && !b.countertop) return null;
        const name = !b.group.area
          ? t("quoteNoSection")
          : lang === "ar" && b.row?.name_ar
            ? b.row.name_ar
            : b.group.area;
        return (
          <div key={b.group.area || "__none"} className="border-t border-line pt-4 first:border-t-0 first:pt-0 space-y-3">
            <h3 className="text-sm font-semibold" dir={lang === "ar" && b.row?.name_ar ? "rtl" : undefined}>
              {name}
            </h3>
            {b.countertop ? (
              <CountertopBlock
                area={b.group.area}
                ct={b.countertop}
                cabinets={b.cabinets}
                materials={materials}
                settings={settings}
                draft={draft}
                busy={busy}
                onSet={onSet}
                onUpdate={onUpdate}
                onRemove={onRemove}
                onAddPart={onAddPart}
                onUpdatePart={onUpdatePart}
                onRemovePart={onRemovePart}
              />
            ) : (
              <NewCountertop
                area={b.group.area}
                cabinets={b.cabinets}
                materials={materials}
                settings={settings}
                busy={busy}
                onSet={onSet}
              />
            )}
          </div>
        );
      })}
    </div>
  );
}

function NewCountertop({
  area,
  cabinets,
  materials,
  settings,
  busy,
  onSet,
}: {
  area: string;
  cabinets: QuotationItemRow[];
  materials: CountertopMaterialRow[];
  settings: CountertopSettings | null;
  busy: boolean;
  onSet: (area: string, materialId: string) => Promise<boolean>;
}) {
  const { t, lang } = useLang();
  const id = useId();
  const hasMarks = cabinets.some((l) => l.wall_finish !== "none");
  const [materialId, setMaterialId] = useState("");
  const depth = Number(settings?.countertop_depth_mm ?? 600);

  if (materials.length === 0) {
    return (
      <p className="text-sm text-slate">
        {t("countertopNoMaterials")}{" "}
        <Link href="/components" className="text-brassdk hover:underline">
          {t("components")}
        </Link>
      </p>
    );
  }
  return (
    <div className="space-y-2">
    <div className="flex flex-wrap items-center gap-3">
      <label htmlFor={id} className="sr-only">
        {t("countertopMaterial")}
      </label>
      <select
        id={id}
        className="input w-auto min-w-[14rem]"
        value={materialId}
        disabled={busy}
        onChange={(e) => setMaterialId(e.target.value)}
      >
        <option value="">{t("countertopChooseMaterial")}</option>
        {materials.map((m) => {
          const per = countertopPerMetre(Number(m.price_jod), m.price_unit, m.length_mm, m.width_mm, depth);
          const nm = lang === "ar" && m.name_ar ? m.name_ar : m.name_en;
          return (
            <option key={m.id} value={m.id}>
              {nm}
              {per != null ? ` (${jod(per)})` : ""}
            </option>
          );
        })}
      </select>
      <button
        className="btn-primary text-sm"
        disabled={busy || !materialId}
        onClick={async () => {
          if (await onSet(area, materialId)) setMaterialId("");
        }}
      >
        {t("countertopAdd")}
      </button>
    </div>
    {hasMarks && <p className="text-xs text-slate">{t("wallFinishNeedsCountertop")}</p>}
    </div>
  );
}

function prefill(kind: CountertopPartKind, ct: CountertopWithParts, settings: CountertopSettings | null) {
  const run = Number(ct.run_mm);
  switch (kind) {
    case "upstand":
      return {
        length_mm: null,
        width_mm: Number(settings?.countertop_upstand_height_mm ?? 60),
        label_en: dict.en.wallFinishExtraLabel_upstand,
        label_ar: dict.ar.wallFinishExtraLabel_upstand,
      };
    case "cladding":
      return {
        length_mm: null,
        width_mm: Number(settings?.countertop_cladding_height_mm ?? 570),
        label_en: dict.en.wallFinishExtraLabel_cladding,
        label_ar: dict.ar.wallFinishExtraLabel_cladding,
      };
    case "waterfall":
      return { length_mm: null, width_mm: Number(ct.depth_mm), qty: 1 };
    case "plinth":
      return { length_mm: run, width_mm: null };
    case "cutout":
      return { length_mm: null, width_mm: null, qty: 1 };
    default:
      return { length_mm: null, width_mm: null };
  }
}

function CountertopBlock({
  area,
  ct,
  cabinets,
  materials,
  settings,
  draft,
  busy,
  onSet,
  onUpdate,
  onRemove,
  onAddPart,
  onUpdatePart,
  onRemovePart,
}: {
  area: string;
  ct: CountertopWithParts;
  cabinets: QuotationItemRow[];
  materials: CountertopMaterialRow[];
  settings: CountertopSettings | null;
  draft: boolean;
  busy: boolean;
  onSet: (area: string, materialId: string) => Promise<boolean>;
  onUpdate: (id: string, patch: Patch) => Promise<boolean>;
  onRemove: (id: string) => Promise<boolean>;
  onAddPart: (countertopId: string, row: NewCountertopPart) => Promise<boolean>;
  onUpdatePart: (id: string, patch: Patch) => Promise<boolean>;
  onRemovePart: (id: string) => Promise<boolean>;
}) {
  const { t, lang } = useLang();
  const uid = useId();
  const [newMaterial, setNewMaterial] = useState<string | null>(null);
  const [newKind, setNewKind] = useState<CountertopPartKind | "">("");
  const [confirmRemove, setConfirmRemove] = useState(false);
  const [confirmPart, setConfirmPart] = useState<string | null>(null);
  const [heightError, setHeightError] = useState(false);

  const parts = [...ct.parts].sort((a, b) => a.sort_order - b.sort_order || (a.id < b.id ? -1 : a.id > b.id ? 1 : 0));
  const anyMarked = cabinets.some((l) => l.wall_finish !== "none");
  const hasCutout = parts.some((p) => p.kind === "cutout");
  const total = parts.reduce((s, p) => s + Number(p.amount_jod), 0);
  // Only the lines workSurface() really uses: they take a top and have both width and depth.
  const counted = cabinets.filter((l) => l.has_countertop && l.width_mm != null && l.depth_mm != null).length;
  const newMaterialRow = newMaterial ? materials.find((m) => m.id === newMaterial) : undefined;
  const { ignored } = workSurface(
    cabinets.map((l) => ({
      qty: Number(l.qty),
      width_mm: l.width_mm,
      depth_mm: l.depth_mm,
      has_countertop: l.has_countertop,
    })),
    Number(ct.overhang_mm),
  );
  const materialName = lang === "ar" && ct.material_name_ar ? ct.material_name_ar : ct.material_name_en;
  const currentActive = materials.some((m) => m.id === ct.material_id);
  const nextSortOrder = parts.reduce((m, p) => Math.max(m, p.sort_order), 0) + 1;

  function partLabel(p: QuotationCountertopPartRow): string {
    const en = p.label_en ?? "";
    const ar = p.label_ar ?? "";
    return lang === "ar" ? ar || en : en || ar;
  }

  async function savePart(id: string, patch: Patch) {
    await onUpdatePart(id, patch);
  }

  return (
    <div className="space-y-3">
      {/* Top row */}
      <div className="flex flex-wrap items-start gap-x-6 gap-y-3">
        <div>
          <label htmlFor={`${uid}-mat`} className="block text-xs text-slate mb-1">
            {t("countertopMaterial")}
          </label>
          {draft ? (
            <select
              id={`${uid}-mat`}
              className="input w-auto min-w-[14rem]"
              value={newMaterial ?? ct.material_id}
              disabled={busy}
              onChange={(e) => setNewMaterial(e.target.value === ct.material_id ? null : e.target.value)}
            >
              {!currentActive && (
                <option value={ct.material_id} disabled>
                  {materialName}
                </option>
              )}
              {materials.map((m) => (
                <option key={m.id} value={m.id}>
                  {lang === "ar" && m.name_ar ? m.name_ar : m.name_en}
                </option>
              ))}
            </select>
          ) : (
            <p id={`${uid}-mat`} className="text-sm font-medium" dir={lang === "ar" && ct.material_name_ar ? "rtl" : undefined}>
              {materialName}
            </p>
          )}
        </div>
        <div>
          <label htmlFor={`${uid}-ppm`} className="block text-xs text-slate mb-1">
            {t("countertopPricePerMetre")}
          </label>
          {draft ? (
            <NumberField
              label={t("countertopPricePerMetre")}
              value={Number(ct.price_per_m_jod)}
              step="0.001"
              disabled={busy}
              onSave={(n) => onUpdate(ct.id, { price_per_m_jod: n })}
            />
          ) : (
            <p id={`${uid}-ppm`} className="text-sm font-medium tabular-nums" dir="ltr">
              {jod(ct.price_per_m_jod)}
            </p>
          )}
          {Number(ct.price_per_m_jod) !== Number(ct.list_price_per_m_jod) && (
            <div className="text-xs text-slate">
              {t("quoteListPrice")}: <span dir="ltr">{jod(ct.list_price_per_m_jod)}</span>
            </div>
          )}
        </div>
        <div>
          <label htmlFor={`${uid}-ovh`} className="block text-xs text-slate mb-1">
            {t("countertopOverhang")}
          </label>
          {draft ? (
            <NumberField
              label={t("countertopOverhang")}
              value={Number(ct.overhang_mm)}
              max={500}
              step="1"
              className="w-24"
              disabled={busy}
              onSave={(n) => onUpdate(ct.id, { overhang_mm: n })}
            />
          ) : (
            <p id={`${uid}-ovh`} className="text-sm font-medium tabular-nums" dir="ltr">
              {Number(ct.overhang_mm)}
            </p>
          )}
        </div>
        {(["upstand", "cladding"] as const).map((k) => {
          const key = k === "upstand" ? "upstand_height_mm" : "cladding_height_mm";
          const label = t(k === "upstand" ? "countertopUpstandHeight" : "countertopCladdingHeight");
          return (
            <div key={k}>
              <label htmlFor={`${uid}-${k}`} className="block text-xs text-slate mb-1">
                {label}
              </label>
              {draft ? (
                <NumberField
                  label={label}
                  value={Number(ct[key])}
                  min={1}
                  max={3000}
                  step="1"
                  className="w-24"
                  disabled={busy}
                  onSave={(n) => {
                    setHeightError(false);
                    onUpdate(ct.id, { [key]: n });
                  }}
                  onInvalid={() => setHeightError(true)}
                />
              ) : (
                <p id={`${uid}-${k}`} className="text-sm font-medium tabular-nums" dir="ltr">
                  {Number(ct[key])}
                </p>
              )}
            </div>
          );
        })}
        <div className="text-xs text-slate space-y-0.5 self-end">
          <div>
            {t("countertopRun")}:{" "}
            <span className="tabular-nums [unicode-bidi:isolate]" dir="ltr">{Number(ct.run_mm)} mm</span>
          </div>
          <div>
            {t("countertopCabinets")}: <span className="tabular-nums" dir="ltr">{counted}</span>
          </div>
          {ignored > 0 && (
            <div className="text-rust">
              {t("countertopIgnored")}: <span className="tabular-nums" dir="ltr">{ignored}</span>
            </div>
          )}
        </div>
      </div>

      {heightError && (
        <p role="alert" className="text-rust text-sm">
          {t("countertopHeightRange")}
        </p>
      )}

      {draft && newMaterial && (
        <div className="p-3 rounded-xl border border-rust/30 bg-rust/5 flex flex-wrap items-center gap-3">
          <div className="text-sm flex-1 space-y-1">
            <p>{t("countertopChangeMaterialConfirm")}</p>
            {hasCutout && newMaterialRow && Number(newMaterialRow.cutout_price_jod) === 0 && (
              <p className="text-rust">{t("countertopChangeMaterialCutouts")}</p>
            )}
          </div>
          <div className="flex items-center gap-2 shrink-0">
            <button
              className="btn-primary text-sm"
              disabled={busy}
              onClick={async () => {
                const id = newMaterial;
                setNewMaterial(null);
                await onSet(area, id);
              }}
            >
              {t("confirm")}
            </button>
            <button className="btn-ghost text-sm" onClick={() => setNewMaterial(null)}>
              {t("cancel")}
            </button>
          </div>
        </div>
      )}

      {/* Parts */}
      <div className="overflow-x-auto">
        <table className="w-full text-sm">
          <thead>
            <tr className="text-xs text-slate text-start border-b border-line">
              <th className="px-2 py-1.5 text-start font-medium">{t("countertopPart")}</th>
              <th className="px-2 py-1.5 text-start font-medium whitespace-nowrap">{t("countertopPartLength")}</th>
              <th className="px-2 py-1.5 text-start font-medium whitespace-nowrap">{t("countertopPartWidth")}</th>
              <th className="px-2 py-1.5 text-start font-medium">{t("qty")}</th>
              <th className="px-2 py-1.5 text-start font-medium">{t("countertopMetres")}</th>
              <th className="px-2 py-1.5 text-end font-medium">{t("countertopAmount")}</th>
              {draft && (
                <th className="px-2 py-1.5">
                  <span className="sr-only">{t("quoteActions")}</span>
                </th>
              )}
            </tr>
          </thead>
          <tbody>
            {parts.map((p) => {
              const isTop = p.kind === "top";
              const isCut = p.kind === "cutout";
              const isWall = p.auto && (p.kind === "upstand" || p.kind === "cladding");
              const marked = isWall ? cabinets.filter((l) => l.wall_finish === p.kind && l.width_mm != null).length : 0;
              const confirming = confirmPart === p.id;
              const dash = <span className="text-slate">—</span>;
              return (
                <tr key={p.id} className={`border-b border-line align-top ${confirming ? "bg-rust/10" : ""}`}>
                  <td className="px-2 py-2">
                    {draft ? (
                      <div className="flex flex-wrap gap-2">
                        <TextField
                          label={t("countertopLabelEn")}
                          value={p.label_en}
                          dir="ltr"
                          disabled={busy}
                          onSave={(v) => savePart(p.id, { label_en: v })}
                        />
                        <TextField
                          label={t("countertopLabelAr")}
                          value={p.label_ar}
                          dir="rtl"
                          disabled={busy}
                          onSave={(v) => savePart(p.id, { label_ar: v })}
                        />
                      </div>
                    ) : (
                      <span dir={lang === "ar" && p.label_ar ? "rtl" : undefined}>{partLabel(p)}</span>
                    )}
                    {isWall && (
                      <div className="text-xs text-slate mt-1">
                        {t("wallFinishFromCabinets")} <span className="tabular-nums" dir="ltr">{marked}</span>
                      </div>
                    )}
                    {isTop && Number(p.metres ?? 0) === 0 && (
                      <div className="text-xs text-slate mt-1">{t("countertopNoCabinets")}</div>
                    )}
                  </td>
                  <td className="px-2 py-2 tabular-nums whitespace-nowrap" dir="ltr">
                    {isTop ? (
                      `${Number(ct.run_mm)}`
                    ) : isCut ? (
                      dash
                    ) : isWall ? (
                      Number(p.length_mm)
                    ) : draft ? (
                      <NumberField
                        label={t("countertopPartLength")}
                        value={p.length_mm}
                        step="1"
                        nullable
                        className="w-24"
                        disabled={busy}
                        onSave={(n) => savePart(p.id, { length_mm: n })}
                      />
                    ) : p.length_mm != null ? (
                      Number(p.length_mm)
                    ) : (
                      dash
                    )}
                  </td>
                  <td className="px-2 py-2 tabular-nums whitespace-nowrap" dir="ltr">
                    {isTop || isCut ? (
                      dash
                    ) : isWall ? (
                      Number(p.width_mm)
                    ) : draft ? (
                      <NumberField
                        label={t("countertopPartWidth")}
                        value={p.width_mm}
                        step="1"
                        nullable
                        className="w-24"
                        disabled={busy}
                        onSave={(n) => savePart(p.id, { width_mm: n })}
                      />
                    ) : p.width_mm != null ? (
                      Number(p.width_mm)
                    ) : (
                      dash
                    )}
                  </td>
                  <td className="px-2 py-2 tabular-nums whitespace-nowrap" dir="ltr">
                    {isTop || isWall ? (
                      dash
                    ) : draft ? (
                      <NumberField
                        label={t("qty")}
                        value={Number(p.qty)}
                        step="0.01"
                        className="w-20"
                        disabled={busy}
                        onSave={(n) => savePart(p.id, { qty: n })}
                      />
                    ) : (
                      Number(p.qty)
                    )}
                  </td>
                  <td className="px-2 py-2 tabular-nums whitespace-nowrap" dir="ltr">
                    {isCut || p.metres == null ? dash : `${Number(p.metres)} m`}
                  </td>
                  <td className="px-2 py-2 text-end tabular-nums whitespace-nowrap" dir="ltr">
                    {jod(p.amount_jod)}
                  </td>
                  {draft && (
                    <td className="px-2 py-2 whitespace-nowrap">
                      {!isTop &&
                        !isWall &&
                        (confirming ? (
                          <div className="flex items-center gap-0.5">
                            <button
                              className="btn-ghost p-1"
                              disabled={busy}
                              onClick={async () => {
                                await onRemovePart(p.id);
                                setConfirmPart(null);
                              }}
                              aria-label={t("quoteRemoveConfirm")}
                              title={t("quoteRemoveConfirm")}
                            >
                              <Check size={15} className="text-rust" />
                            </button>
                            <button
                              className="btn-ghost p-1"
                              onClick={() => setConfirmPart(null)}
                              aria-label={t("cancel")}
                              title={t("cancel")}
                            >
                              <X size={15} />
                            </button>
                          </div>
                        ) : (
                          <button
                            className="btn-ghost p-1"
                            disabled={busy}
                            onClick={() => setConfirmPart(p.id)}
                            aria-label={t("removeLine")}
                            title={t("removeLine")}
                          >
                            <Trash2 size={15} className="text-rust" />
                          </button>
                        ))}
                    </td>
                  )}
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>

      {!anyMarked && <p className="text-xs text-slate">{t("wallFinishHint")}</p>}

      {hasCutout && (
        <div>
          <span className="block text-xs text-slate mb-1">{t("countertopCutoutPrice")}</span>
          {draft ? (
            <NumberField
              label={t("countertopCutoutPrice")}
              value={Number(ct.cutout_price_jod)}
              step="0.001"
              disabled={busy}
              onSave={(n) => onUpdate(ct.id, { cutout_price_jod: n })}
            />
          ) : (
            <p className="text-sm font-medium tabular-nums" dir="ltr">
              {jod(ct.cutout_price_jod)}
            </p>
          )}
          {Number(ct.cutout_price_jod) !== Number(ct.list_cutout_price_jod) && (
            <div className="text-xs text-slate">
              {t("quoteListPrice")}: <span dir="ltr">{jod(ct.list_cutout_price_jod)}</span>
            </div>
          )}
        </div>
      )}

      {draft && (
        <div className="flex flex-wrap items-center gap-2">
          <label htmlFor={`${uid}-kind`} className="sr-only">
            {t("countertopPart")}
          </label>
          <select
            id={`${uid}-kind`}
            className="input w-auto"
            value={newKind}
            disabled={busy}
            onChange={(e) => setNewKind(e.target.value as CountertopPartKind | "")}
          >
            <option value="">{t("countertopChoosePart")}</option>
            {COUNTERTOP_TYPED_KINDS.map((k) => (
              <option key={k} value={k}>
                {k === "upstand" || k === "cladding"
                  ? t(`wallFinishExtra_${k}` as TKey)
                  : t(`countertopKind_${k}` as TKey)}
              </option>
            ))}
          </select>
          <button
            className="btn-ghost flex items-center gap-2 text-sm"
            disabled={busy || !newKind}
            onClick={async () => {
              if (!newKind) return;
              if (await onAddPart(ct.id, { kind: newKind, ...prefill(newKind, ct, settings), sort_order: nextSortOrder })) {
                setNewKind("");
              }
            }}
          >
            <Plus size={15} />
            {t("countertopAddPart")}
          </button>
        </div>
      )}

      {/* Footer */}
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="text-sm">
          {t("countertopTotal")}:{" "}
          <span className="font-semibold tabular-nums" dir="ltr">
            {jod(total)}
          </span>
        </div>
        {draft &&
          (confirmRemove ? (
            <div className="flex items-center gap-2 text-sm">
              <span className="text-rust">{t("countertopRemoveConfirm")}</span>
              <button
                className="bg-rust text-mist px-3 py-1.5 rounded-lg text-sm font-medium hover:bg-rust/90 disabled:opacity-50 transition"
                disabled={busy}
                onClick={async () => {
                  await onRemove(ct.id);
                  setConfirmRemove(false);
                }}
              >
                {t("confirm")}
              </button>
              <button className="btn-ghost text-sm" onClick={() => setConfirmRemove(false)}>
                {t("cancel")}
              </button>
            </div>
          ) : (
            <button className="btn-ghost text-sm text-rust" disabled={busy} onClick={() => setConfirmRemove(true)}>
              {t("countertopRemove")}
            </button>
          ))}
      </div>
    </div>
  );
}
