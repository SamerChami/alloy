"use client";

import { Fragment, useEffect, useId, useRef, useState } from "react";
import { AlertTriangle, Check, LayoutPanelTop, Pencil, Settings2, Trash2, X } from "lucide-react";
import { useLang } from "@/components/lang-provider";
import { jod } from "@/lib/utils";
import { dimsLabel, priceChanged, sectionNames, type QuotationItemRow, type WallFinish } from "@/lib/quotations";
import { groupByAreaCategory, type QuotationAreaCategoryRow, type QuotationAreaRow } from "@/lib/quotationAreas";
import type { DiscountKind } from "@/lib/quotationTotals";

/** Light rust over white, painted as an image so the sticky cell stays opaque. */
const RUST_TINT_OPAQUE = "[background-image:linear-gradient(rgb(166_73_46/0.1),rgb(166_73_46/0.1))]";

type Typed = { qty?: string; price?: string };

type AreaEdit = { area: string; name: string; nameAr: string; kind: DiscountKind; value: string };

type Edit = {
  id: string;
  description: string;
  section: string;
  category: string;
  hasCountertop: boolean;
  wallFinish: WallFinish;
  notes: string;
  code: string;
  w: string;
  h: string;
  d: string;
};

function whole(s: string): number | null {
  if (s.trim() === "") return null;
  const n = Number(s);
  return Number.isFinite(n) && n > 0 ? Math.round(n) : null;
}

export function LinesTable({
  lines,
  areas,
  areaCategories,
  categoryNames,
  draft,
  busy,
  cutoutItemIds,
  onUpdate,
  onRemove,
  onUpdateArea,
  onRenameArea,
  error,
  onClearError,
}: {
  lines: QuotationItemRow[];
  areas: QuotationAreaRow[];
  areaCategories: QuotationAreaCategoryRow[];
  categoryNames: string[];
  draft: boolean;
  busy: boolean;
  /** Ids of countertop lines that are cut-outs (shown in pieces). */
  cutoutItemIds: Set<string>;
  /** One update of the named columns on one line; the database does the rest. */
  onUpdate: (id: string, patch: Record<string, string | number | boolean | null>) => Promise<boolean>;
  onRemove: (id: string) => Promise<boolean>;
  onUpdateArea: (name: string, patch: Record<string, string | number | null>) => Promise<boolean>;
  onRenameArea: (oldName: string, newName: string) => Promise<boolean>;
  /** The page's current error text, shown inside an open area form. */
  error: string | null;
  onClearError: () => void;
}) {
  const { t, lang } = useLang();
  const [typed, setTyped] = useState<Record<string, Typed>>({});
  const [edit, setEdit] = useState<Edit | null>(null);
  const [areaEdit, setAreaEdit] = useState<AreaEdit | null>(null);
  const [areaError, setAreaError] = useState(false);
  const [confirmId, setConfirmId] = useState<string | null>(null);
  const uid = useId();
  const els = useRef<Record<string, HTMLElement | null>>({});
  const focusNext = useRef<string | null>(null);

  // Move focus after the render that makes the target exist.
  useEffect(() => {
    const key = focusNext.current;
    if (!key) return;
    focusNext.current = null;
    els.current[key]?.focus({ preventScroll: true });
  });

  const groups = groupByAreaCategory(lines, areas, areaCategories);
  const names = sectionNames(lines);
  let running = 0;

  function setTypedField(id: string, field: keyof Typed, value: string | undefined) {
    setTyped((prev) => {
      const next = { ...prev, [id]: { ...prev[id], [field]: value } };
      if (next[id].qty === undefined && next[id].price === undefined) delete next[id];
      return next;
    });
  }

  async function commit(l: QuotationItemRow, field: "qty" | "price") {
    const raw = typed[l.id]?.[field];
    setTypedField(l.id, field, undefined);
    if (raw === undefined || raw.trim() === "") return;
    const n = Number(raw);
    const saved = field === "qty" ? Number(l.qty) : Number(l.unit_price_jod);
    const valid = Number.isFinite(n) && (field === "qty" ? n > 0 : n >= 0);
    if (!valid || n === saved) return;
    await onUpdate(l.id, field === "qty" ? { qty: n } : { unit_price_jod: n });
  }

  function startEdit(l: QuotationItemRow) {
    focusNext.current = `desc:${l.id}`;
    setAreaEdit(null);
    setEdit({
      id: l.id,
      description: l.description,
      section: l.section ?? "",
      category: l.category,
      hasCountertop: l.has_countertop,
      wallFinish: l.wall_finish,
      notes: l.notes ?? "",
      code: l.code ?? "",
      w: l.width_mm != null ? String(l.width_mm) : "",
      h: l.height_mm != null ? String(l.height_mm) : "",
      d: l.depth_mm != null ? String(l.depth_mm) : "",
    });
  }

  async function saveEdit(l: QuotationItemRow) {
    if (!edit || !edit.description.trim()) return;
    const patch: Record<string, string | number | boolean | null> = {
      description: edit.description.trim(),
      section: edit.section.trim() || null,
      category: edit.category.trim() || null,
      notes: edit.notes.trim() || null,
    };
    if (edit.hasCountertop !== l.has_countertop) patch.has_countertop = edit.hasCountertop;
    if (edit.wallFinish !== l.wall_finish) patch.wall_finish = edit.wallFinish;
    if (l.price_source === "manual") {
      patch.code = edit.code.trim() || null;
      patch.width_mm = whole(edit.w);
      patch.height_mm = whole(edit.h);
      patch.depth_mm = whole(edit.d);
    }
    if (await onUpdate(l.id, patch)) {
      focusNext.current = `pencil:${l.id}`;
      setEdit(null);
    }
  }

  function cancelEdit(id: string) {
    focusNext.current = `pencil:${id}`;
    setEdit(null);
  }

  function startAreaEdit(g: (typeof groups)[number]) {
    focusNext.current = `areaName:${g.area}`;
    setEdit(null);
    setAreaError(false);
    onClearError();
    setAreaEdit({
      area: g.area,
      name: g.area,
      nameAr: g.row?.name_ar ?? "",
      kind: g.row?.discount_kind ?? "percent",
      value: String(Number(g.row?.discount_value ?? 0)),
    });
  }

  function cancelAreaEdit(area: string) {
    onClearError();
    setAreaError(false);
    focusNext.current = `areaBtn:${area}`;
    setAreaEdit(null);
  }

  async function saveAreaEdit(g: (typeof groups)[number]) {
    if (!areaEdit) return;
    const n = Number(areaEdit.value);
    if (areaEdit.value.trim() === "" || !Number.isFinite(n) || n < 0 || (areaEdit.kind === "percent" && n > 100)) {
      setAreaError(true);
      return;
    }
    setAreaError(false);
    onClearError();
    const newName = areaEdit.name.trim();
    let name = g.area;
    if (newName !== g.area) {
      if (!(await onRenameArea(g.area, newName))) return;
      name = newName;
    }
    const patch: Record<string, string | number | null> = {};
    const ar = areaEdit.nameAr.trim() || null;
    if (ar !== (g.row?.name_ar ?? null)) patch.name_ar = ar;
    if (areaEdit.kind !== (g.row?.discount_kind ?? "percent")) patch.discount_kind = areaEdit.kind;
    if (n !== Number(g.row?.discount_value ?? 0)) patch.discount_value = n;
    if (Object.keys(patch).length > 0 && !(await onUpdateArea(name, patch))) return;
    focusNext.current = `areaBtn:${name}`;
    setAreaEdit(null);
  }

  /** Ref callback that records a focus target by key (e.g. "pencil:<line id>"). */
  const reg = (key: string) => (el: HTMLElement | null) => {
    els.current[key] = el;
  };
  const fid = (rowId: string, part: string) => `${uid}-${rowId}-${part}`;

  const finishOptions = (
    <>
      <option value="none">{t("wallFinish_none")}</option>
      <option value="upstand">{t("wallFinish_upstand")}</option>
      <option value="cladding">{t("wallFinish_cladding")}</option>
    </>
  );

  const th = "text-start px-2 py-2 font-medium whitespace-nowrap";

  return (
    <div className="overflow-x-auto [container-type:inline-size]">
      <datalist id="line-sections">
        {names.map((s) => (
          <option key={s} value={s} />
        ))}
      </datalist>
      <datalist id="line-categories">
        {categoryNames.map((c) => (
          <option key={c} value={c} />
        ))}
      </datalist>
      <table className="w-full min-w-[850px] text-sm">
        <thead>
          <tr className="border-b border-line bg-mist">
            <th className={th}>#</th>
            <th className={th}>{t("code")}</th>
            <th className={th}>{t("quoteDescription")}</th>
            <th className={th}>{t("qty")}</th>
            <th className={th}>{t("unitPrice")}</th>
            <th className={`${th} text-end`}>{t("quoteLineTotal")}</th>
            {draft && (
              <th className="px-2 py-2 w-28 min-w-[7rem] sticky end-0 bg-mist border-s border-line">
                <span className="sr-only">{t("quoteActions")}</span>
              </th>
            )}
          </tr>
        </thead>
        <tbody>
          {groups.map((g) => (
            <GroupRows key={g.area || "__none"}>
              <tr className="bg-mist/60">
                <td colSpan={draft ? 7 : 6} className="px-2 py-2 text-xs font-semibold text-slate uppercase tracking-wider">
                  <div className="flex items-center justify-between gap-2">
                    <span className="flex items-baseline gap-2">
                      {!g.area ? (
                        t("quoteNoSection")
                      ) : lang === "ar" && g.row?.name_ar ? (
                        <>
                          <span dir="rtl">{g.row.name_ar}</span>
                          <span className="normal-case font-normal text-slate">{g.area}</span>
                        </>
                      ) : (
                        <>
                          <span>{g.area}</span>
                          {g.row?.name_ar && (
                            <span className="normal-case font-normal text-slate" dir="rtl">
                              {g.row.name_ar}
                            </span>
                          )}
                        </>
                      )}
                    </span>
                    {draft && (
                      <button
                        ref={reg(`areaBtn:${g.area}`)}
                        className="btn-ghost p-1.5"
                        onClick={() => startAreaEdit(g)}
                        aria-label={t("quoteAreaSettings")}
                        title={t("quoteAreaSettings")}
                      >
                        <Settings2 size={14} />
                      </button>
                    )}
                  </div>
                </td>
              </tr>
              {draft && areaEdit?.area === g.area && (
                <tr className="border-b border-line">
                  <td colSpan={7} className="bg-mist/60 px-3 py-3">
                    <div className="sticky start-0 w-[calc(100cqw-1.5rem)] max-w-full">
                      <div
                        className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3"
                        onKeyDown={(e) => {
                          if (e.key === "Enter" && e.target instanceof HTMLInputElement) {
                            e.preventDefault();
                            saveAreaEdit(g);
                          } else if (e.key === "Escape") cancelAreaEdit(g.area);
                        }}
                      >
                        <div>
                          <label htmlFor={fid(g.area, "aname")} className="block text-xs text-slate mb-1">{t("quoteAreaName")}</label>
                          <input
                            id={fid(g.area, "aname")}
                            ref={reg(`areaName:${g.area}`)}
                            className="input"
                            placeholder={t("quoteSectionHint")}
                            value={areaEdit.name}
                            onChange={(e) => setAreaEdit({ ...areaEdit, name: e.target.value })}
                          />
                        </div>
                        <div>
                          <label htmlFor={fid(g.area, "anamear")} className="block text-xs text-slate mb-1">{t("quoteAreaNameAr")}</label>
                          <input
                            id={fid(g.area, "anamear")}
                            className="input"
                            dir="rtl"
                            value={areaEdit.nameAr}
                            onChange={(e) => setAreaEdit({ ...areaEdit, nameAr: e.target.value })}
                          />
                        </div>
                        <div>
                          <label htmlFor={fid(g.area, "akind")} className="block text-xs text-slate mb-1">{t("quoteDiscountType")}</label>
                          <select
                            id={fid(g.area, "akind")}
                            className="input"
                            value={areaEdit.kind}
                            onChange={(e) => setAreaEdit({ ...areaEdit, kind: e.target.value as DiscountKind })}
                          >
                            <option value="percent">{t("quoteDiscountPercent")}</option>
                            <option value="amount">{t("quoteDiscountAmount")}</option>
                          </select>
                        </div>
                        <div>
                          <label htmlFor={fid(g.area, "aval")} className="block text-xs text-slate mb-1">{t("quoteAreaDiscount")}</label>
                          <input
                            id={fid(g.area, "aval")}
                            className="input"
                            type="number"
                            min="0"
                            max={areaEdit.kind === "percent" ? 100 : undefined}
                            step="0.001"
                            dir="ltr"
                            aria-invalid={areaError}
                            value={areaEdit.value}
                            onChange={(e) => setAreaEdit({ ...areaEdit, value: e.target.value })}
                          />
                        </div>
                        {(areaError || error) && (
                          <p role="alert" className="text-rust text-sm sm:col-span-2 lg:col-span-4">
                            {areaError ? t("quoteAreaDiscountInvalid") : error}
                          </p>
                        )}
                        <div className="flex justify-end gap-2 sm:col-span-2 lg:col-span-4">
                          <button className="btn-ghost" onClick={() => cancelAreaEdit(g.area)}>
                            {t("cancel")}
                          </button>
                          <button className="btn-primary" disabled={busy} onClick={() => saveAreaEdit(g)}>
                            {t("save")}
                          </button>
                        </div>
                      </div>
                    </div>
                  </td>
                </tr>
              )}
              {g.categories.map((c) => (
                <GroupRows key={c.category}>
                  <tr className="bg-mist/30">
                    <td colSpan={draft ? 7 : 6} className="ps-6 pe-2 py-1.5 text-xs font-medium">
                      <div className="flex items-center justify-between gap-2">
                        <span>{lang === "ar" && c.row?.category_ar ? c.row.category_ar : c.category}</span>
                        <span className="tabular-nums" dir="ltr">{jod(c.amount)}</span>
                      </div>
                    </td>
                  </tr>
              {c.lines.map((l) => {
                running += 1;
                const editing = draft && edit?.id === l.id;
                const confirming = confirmId === l.id;
                const manual = l.price_source === "manual";
                const isTop = l.price_source === "countertop";
                const noSize = l.has_countertop && !isTop && (l.width_mm == null || l.depth_mm == null);
                const noWidth = !isTop && l.wall_finish !== "none" && l.width_mm == null;
                const desc = lang === "ar" && l.description_ar ? l.description_ar : l.description;
                const qtyText = typed[l.id]?.qty ?? String(Number(l.qty));
                const priceText = typed[l.id]?.price ?? String(Number(l.unit_price_jod));
                return (
                  <Fragment key={l.id}>
                  <tr className={`border-b border-line align-top ${confirming ? "bg-rust/10" : ""}`}>
                    <td className="px-2 py-2 text-slate tabular-nums" dir="ltr">{running}</td>
                    <td className="px-2 py-2 whitespace-nowrap">
                      <div dir="ltr">{l.code ?? ""}</div>
                      {dimsLabel(l.width_mm, l.height_mm, l.depth_mm) !== "" && (
                        <div className="text-xs text-slate" dir="ltr">
                          {dimsLabel(l.width_mm, l.height_mm, l.depth_mm)}
                        </div>
                      )}
                      {l.price_source === "parts" && <div className="text-xs text-slate">{t("quoteFromParts")}</div>}
                      {!draft && !isTop && l.has_countertop && (
                        <div className="text-xs text-slate">{t("takesCountertopTag")}</div>
                      )}
                      {!draft && !isTop && l.wall_finish !== "none" && (
                        <div className="text-xs text-slate">{t(l.wall_finish === "upstand" ? "wallFinish_upstand" : "wallFinish_cladding")}</div>
                      )}
                    </td>
                    <td className="px-2 py-2 min-w-[11rem]">
                      <div>{desc}</div>
                      {isTop && <div className="text-xs text-slate">{t("countertopFromBlock")}</div>}
                      {noSize && (
                        <div className="text-xs text-rust flex items-start gap-1">
                          <AlertTriangle size={13} aria-hidden className="mt-0.5 shrink-0" />
                          <span>{t("countertopNoSize")}</span>
                        </div>
                      )}
                      {draft && !isTop && (
                        <select
                          className="input py-0.5 px-1 text-xs w-auto mt-1"
                          aria-label={t("wallFinish")}
                          disabled={busy}
                          value={l.wall_finish}
                          onChange={(e) => onUpdate(l.id, { wall_finish: e.target.value })}
                        >
                          {finishOptions}
                        </select>
                      )}
                      {noWidth && (
                        <div className="text-xs text-rust flex items-start gap-1">
                          <AlertTriangle size={13} aria-hidden className="mt-0.5 shrink-0" />
                          <span>{t("wallFinishNoWidth")}</span>
                        </div>
                      )}
                      {l.price_warning && (
                        <div className="text-xs text-rust flex items-start gap-1">
                          <AlertTriangle size={13} aria-hidden className="mt-0.5 shrink-0" />
                          <span dir="ltr">{l.price_warning}</span>
                          {draft && (
                            <button
                              className="btn-ghost p-0.5"
                              disabled={busy}
                              onClick={() => onUpdate(l.id, { price_warning: null })}
                              aria-label={t("quoteWarningDismiss")}
                              title={t("quoteWarningDismiss")}
                            >
                              <X size={12} />
                            </button>
                          )}
                        </div>
                      )}
                      {(l.item_no || l.notes) && (
                        <div className="text-xs text-slate">
                          {l.item_no && <span dir="ltr">{l.item_no}</span>}
                          {l.item_no && l.notes && " · "}
                          {l.notes}
                        </div>
                      )}
                    </td>
                    <td className="px-2 py-2 tabular-nums whitespace-nowrap" dir="ltr">
                      {isTop ? (
                        <>
                          {Number(l.qty)}
                          {cutoutItemIds.has(l.id) ? "" : " m"}
                        </>
                      ) : draft ? (
                        <input
                          className="input w-20 min-w-[5rem] px-2 tabular-nums"
                          type="number"
                          min="0.01"
                          step="0.01"
                          dir="ltr"
                          aria-label={t("qty")}
                          disabled={busy}
                          value={qtyText}
                          onChange={(e) => setTypedField(l.id, "qty", e.target.value)}
                          onBlur={() => commit(l, "qty")}
                        />
                      ) : (
                        Number(l.qty)
                      )}
                    </td>
                    <td className="px-2 py-2 tabular-nums whitespace-nowrap" dir="ltr">
                      {isTop ? (
                        jod(l.unit_price_jod)
                      ) : draft ? (
                        <input
                          className="input w-28 min-w-[7rem] px-2 tabular-nums"
                          type="number"
                          min="0"
                          step="0.001"
                          dir="ltr"
                          aria-label={t("unitPrice")}
                          disabled={busy}
                          value={priceText}
                          onChange={(e) => setTypedField(l.id, "price", e.target.value)}
                          onBlur={() => commit(l, "price")}
                        />
                      ) : (
                        jod(l.unit_price_jod)
                      )}
                      {!manual && priceChanged(l) && (
                        <div className={`text-xs text-slate ${isTop ? "whitespace-normal" : ""}`}>
                          {t("quoteListPrice")}: {jod(l.list_price_jod)}
                        </div>
                      )}
                    </td>
                    <td className="px-2 py-2 text-end tabular-nums whitespace-nowrap" dir="ltr">
                      {jod(l.line_total_jod)}
                    </td>
                    {draft && (
                      <td className={`px-2 py-2 w-28 min-w-[7rem] whitespace-nowrap sticky end-0 bg-paper border-s border-line ${confirming ? RUST_TINT_OPAQUE : ""}`}>
                        {!editing && !isTop && (
                          <div className="flex gap-0.5">
                            {confirming ? (
                              <div className="flex items-center gap-0.5 text-rust text-xs whitespace-nowrap">
                                <button
                                  className="btn-ghost p-1"
                                  disabled={busy}
                                  onClick={async () => {
                                    await onRemove(l.id);
                                    setConfirmId(null);
                                  }}
                                  aria-label={t("quoteRemoveConfirm")}
                                  title={t("quoteRemoveConfirm")}
                                >
                                  <Check size={15} className="text-rust" />
                                </button>
                                <button
                                  ref={reg(`cancel:${l.id}`)}
                                  className="btn-ghost p-1"
                                  onClick={() => {
                                    focusNext.current = `trash:${l.id}`;
                                    setConfirmId(null);
                                  }}
                                  aria-label={t("cancel")}
                                  title={t("cancel")}
                                >
                                  <X size={15} />
                                </button>
                              </div>
                            ) : (
                              <>
                                <button
                                  className="btn-ghost p-1"
                                  disabled={busy}
                                  aria-pressed={l.has_countertop}
                                  onClick={() => onUpdate(l.id, { has_countertop: !l.has_countertop })}
                                  aria-label={t("takesCountertop")}
                                  title={t("takesCountertop")}
                                >
                                  <LayoutPanelTop size={15} className={l.has_countertop ? "text-brassdk" : "text-slate/50"} />
                                </button>
                                <button
                                  ref={reg(`pencil:${l.id}`)}
                                  className="btn-ghost p-1"
                                  onClick={() => startEdit(l)}
                                  aria-label={t("quoteEditLine")}
                                  title={t("quoteEditLine")}
                                >
                                  <Pencil size={15} />
                                </button>
                                <button
                                  ref={reg(`trash:${l.id}`)}
                                  className="btn-ghost p-1"
                                  disabled={busy}
                                  onClick={() => {
                                    focusNext.current = `cancel:${l.id}`;
                                    setConfirmId(l.id);
                                  }}
                                  aria-label={t("removeLine")}
                                  title={t("removeLine")}
                                >
                                  <Trash2 size={15} className="text-rust" />
                                </button>
                              </>
                            )}
                          </div>
                        )}
                      </td>
                    )}
                  </tr>
                  {editing && edit && (
                    <tr className="border-b border-line">
                      <td colSpan={7} className="bg-mist/60 px-3 py-3">
                        <div className="sticky start-0 w-[calc(100cqw-1.5rem)] max-w-full">
                        <div
                          className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3"
                          onKeyDown={(e) => {
                            if (e.key === "Enter" && e.target instanceof HTMLInputElement) {
                              e.preventDefault();
                              saveEdit(l);
                            } else if (e.key === "Escape") cancelEdit(l.id);
                          }}
                        >
                          <div className="lg:col-span-2">
                            <label htmlFor={fid(l.id, "desc")} className="block text-xs text-slate mb-1">{t("quoteDescription")}</label>
                            <input
                              id={fid(l.id, "desc")}
                              ref={reg(`desc:${l.id}`)}
                              className="input"
                              value={edit.description}
                              onChange={(e) => setEdit({ ...edit, description: e.target.value })}
                            />
                          </div>
                          <div>
                            <label htmlFor={fid(l.id, "section")} className="block text-xs text-slate mb-1">{t("quoteSection")}</label>
                            <input
                              id={fid(l.id, "section")}
                              className="input"
                              list="line-sections"
                              placeholder={t("quoteSectionHint")}
                              value={edit.section}
                              onChange={(e) => setEdit({ ...edit, section: e.target.value })}
                            />
                          </div>
                          <div>
                            <label htmlFor={fid(l.id, "category")} className="block text-xs text-slate mb-1">{t("quoteCategory")}</label>
                            <input
                              id={fid(l.id, "category")}
                              className="input"
                              list="line-categories"
                              value={edit.category}
                              onChange={(e) => setEdit({ ...edit, category: e.target.value })}
                            />
                          </div>
                          <label className="flex items-center gap-2 cursor-pointer select-none self-end pb-2">
                            <input
                              type="checkbox"
                              className="w-4 h-4 accent-brass"
                              checked={edit.hasCountertop}
                              onChange={(e) => setEdit({ ...edit, hasCountertop: e.target.checked })}
                            />
                            <span className="text-sm font-medium">{t("takesCountertop")}</span>
                          </label>
                          <div className="self-end">
                            <label htmlFor={fid(l.id, "wall")} className="block text-xs text-slate mb-1">{t("wallFinish")}</label>
                            <select
                              id={fid(l.id, "wall")}
                              className="input"
                              value={edit.wallFinish}
                              onChange={(e) => setEdit({ ...edit, wallFinish: e.target.value as WallFinish })}
                            >
                              {finishOptions}
                            </select>
                          </div>
                          {manual && (
                            <>
                              <div>
                                <label htmlFor={fid(l.id, "code")} className="block text-xs text-slate mb-1">{t("code")}</label>
                                <input
                                  id={fid(l.id, "code")}
                                  className="input"
                                  dir="ltr"
                                  value={edit.code}
                                  onChange={(e) => setEdit({ ...edit, code: e.target.value })}
                                />
                              </div>
                              <div className="lg:col-span-2" role="group" aria-labelledby={fid(l.id, "size")}>
                                <span id={fid(l.id, "size")} className="block text-xs text-slate mb-1 whitespace-nowrap">
                                  {t("quoteSizeShort")}
                                </span>
                                <div className="grid grid-cols-3 gap-2">
                                  {(
                                    [
                                      ["w", edit.w, t("quoteWidthShort")],
                                      ["h", edit.h, t("quoteHeightShort")],
                                      ["d", edit.d, t("quoteDepthShort")],
                                    ] as const
                                  ).map(([k, v, label]) => (
                                    <div key={k} className="min-w-0">
                                      <label htmlFor={fid(l.id, k)} className="block text-xs text-slate mb-1 whitespace-nowrap">
                                        {label}
                                      </label>
                                      <input
                                        id={fid(l.id, k)}
                                        className="input"
                                        type="number"
                                        min="0"
                                        step="1"
                                        dir="ltr"
                                        value={v}
                                        onChange={(e) => setEdit({ ...edit, [k]: e.target.value })}
                                      />
                                    </div>
                                  ))}
                                </div>
                              </div>
                            </>
                          )}
                          <div className="lg:col-span-2 lg:col-start-1">
                            <label htmlFor={fid(l.id, "notes")} className="block text-xs text-slate mb-1">{t("notes")}</label>
                            <input
                              id={fid(l.id, "notes")}
                              className="input"
                              value={edit.notes}
                              onChange={(e) => setEdit({ ...edit, notes: e.target.value })}
                            />
                          </div>
                          <div className="flex justify-end gap-2 sm:col-span-2 lg:col-span-4">
                            <button className="btn-ghost" onClick={() => cancelEdit(l.id)}>
                              {t("cancel")}
                            </button>
                            <button className="btn-primary" disabled={busy} onClick={() => saveEdit(l)}>
                              {t("save")}
                            </button>
                          </div>
                        </div>
                        </div>
                      </td>
                    </tr>
                  )}
                  </Fragment>
                );
              })}
                </GroupRows>
              ))}
              <tr className={Number(g.row?.discount_jod) > 0 ? "" : "border-b border-line"}>
                <td colSpan={5} className="px-2 py-2 text-end text-xs text-slate">
                  {t("quoteAreaTotal")}
                </td>
                <td className="px-2 py-2 text-end tabular-nums font-medium whitespace-nowrap" dir="ltr">
                  {jod(g.row ? g.row.subtotal_jod : g.subtotal)}
                </td>
                {draft && <td className="sticky end-0 bg-paper border-s border-line" />}
              </tr>
              {g.row && Number(g.row.discount_jod) > 0 && (
                <>
                  <tr>
                    <td colSpan={5} className="px-2 py-2 text-end text-xs text-slate">
                      {t("quoteAreaDiscount")}
                      {g.row.discount_kind === "percent" && (
                        <>
                          {" "}
                          <span dir="ltr">({Number(g.row.discount_value)} %)</span>
                        </>
                      )}
                    </td>
                    <td className="px-2 py-2 text-end tabular-nums font-medium whitespace-nowrap" dir="ltr">
                      − {jod(g.row.discount_jod)}
                    </td>
                    {draft && <td className="sticky end-0 bg-paper border-s border-line" />}
                  </tr>
                  <tr className="border-b border-line">
                    <td colSpan={5} className="px-2 py-2 text-end text-xs text-slate">
                      {t("quoteAreaNet")}
                    </td>
                    <td className="px-2 py-2 text-end tabular-nums font-semibold whitespace-nowrap" dir="ltr">
                      {jod(g.row.net_jod)}
                    </td>
                    {draft && <td className="sticky end-0 bg-paper border-s border-line" />}
                  </tr>
                </>
              )}
            </GroupRows>
          ))}
        </tbody>
      </table>
    </div>
  );
}

/** A keyed fragment so each section's rows stay together. */
function GroupRows({ children }: { children: React.ReactNode }) {
  return <>{children}</>;
}
