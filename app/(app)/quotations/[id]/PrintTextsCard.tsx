"use client";

import { useId, useState } from "react";
import { RotateCcw } from "lucide-react";
import { useLang } from "@/components/lang-provider";
import { jod } from "@/lib/utils";
import type { AreaGroup, QuotationAreaCategoryRow, QuotationAreaRow, QuoteCategoryRow } from "@/lib/quotationAreas";

type Patch = Record<string, string | number | null>;

export function PrintTextsCard({
  groups,
  areas,
  categories,
  draft,
  busy,
  onUpdate,
  onReset,
}: {
  groups: AreaGroup<{ id: string }>[];
  areas: QuotationAreaRow[];
  categories: QuoteCategoryRow[];
  draft: boolean;
  busy: boolean;
  onUpdate: (area: string, category: string, patch: Patch) => Promise<boolean>;
  onReset: (area: string, category: string) => Promise<boolean>;
}) {
  const { t, lang } = useLang();

  return (
    <div className="card p-5">
      <h2 className="text-xs font-semibold text-slate uppercase tracking-wider">{t("quotePrintTexts")}</h2>
      <p className="text-xs text-slate mt-1 mb-4">{t("quotePrintTextsHelp")}</p>
      <div className="space-y-5">
        {groups.map((g) => (
          <div key={g.area || "__none"}>
            <h3 className="text-sm font-semibold mb-2">{(lang === "ar" && areas.find((a) => a.name === g.area)?.name_ar) || g.area || t("quoteNoSection")}</h3>
            <div className="space-y-3">
              {g.categories.map((c) => (
                <CategoryTexts
                  key={c.category}
                  area={g.area}
                  category={c.category}
                  row={c.row}
                  standard={categories.find((s) => same(s.name_en, c.category)) ?? null}
                  amount={c.amount}
                  draft={draft}
                  busy={busy}
                  onUpdate={onUpdate}
                  onReset={onReset}
                />
              ))}
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}

const same = (a: string, b: string) => a.trim().toLowerCase() === b.trim().toLowerCase();
const norm = (v: string | null) => (v ?? "").trim();

function CategoryTexts({
  area,
  category,
  row,
  standard,
  amount,
  draft,
  busy,
  onUpdate,
  onReset,
}: {
  area: string;
  category: string;
  row: QuotationAreaCategoryRow | null;
  standard: QuoteCategoryRow | null;
  amount: number;
  draft: boolean;
  busy: boolean;
  onUpdate: (area: string, category: string, patch: Patch) => Promise<boolean>;
  onReset: (area: string, category: string) => Promise<boolean>;
}) {
  const { t, lang } = useLang();
  const label = lang === "ar" && row?.category_ar ? row.category_ar : category;
  const amountText = (
    <div className="tabular-nums text-end text-sm font-medium" dir="ltr">
      {jod(row ? row.amount_jod : amount)}
    </div>
  );

  // Not made by the database yet (only between a write and its reload).
  if (!row) {
    return (
      <div className="grid grid-cols-1 md:grid-cols-[10rem_1fr_1fr_7rem] gap-3 items-start">
        <div className="text-sm font-medium">{label}</div>
        <div className="hidden md:block md:col-span-2" />
        {amountText}
      </div>
    );
  }

  const differs =
    !!standard &&
    (norm(row.category_ar) !== norm(standard.name_ar) ||
      norm(row.includes_en) !== norm(standard.includes_en) ||
      norm(row.includes_ar) !== norm(standard.includes_ar));

  const save = (column: "category_ar" | "includes_en" | "includes_ar") => (v: string) =>
    onUpdate(area, category, { [column]: v.trim() || null });

  return (
    <div className="grid grid-cols-1 md:grid-cols-[10rem_1fr_1fr_7rem] gap-3 items-start">
      <div className="space-y-1">
        <div className="text-sm font-medium">{label}</div>
        <TextField
          label={t("quoteCategoryAr")}
          value={row.category_ar ?? ""}
          editable={draft}
          dir="rtl"
          onSave={save("category_ar")}
        />
        {draft && differs && (
          <button
            className="btn-ghost inline-flex items-center gap-1 px-1.5 py-1 text-xs"
            disabled={busy}
            onClick={() => onReset(area, category)}
          >
            <RotateCcw size={13} aria-hidden />
            {t("quoteStandardText")}
          </button>
        )}
      </div>
      <TextField
        label={t("quoteIncludesEn")}
        value={row.includes_en ?? ""}
        editable={draft}
        multiline
        dir="ltr"
        onSave={save("includes_en")}
      />
      <TextField
        label={t("quoteIncludesAr")}
        value={row.includes_ar ?? ""}
        editable={draft}
        multiline
        dir="rtl"
        onSave={save("includes_ar")}
      />
      {amountText}
    </div>
  );
}

/** Saved on blur when it changed; plain text (or a dash) when not editable. */
function TextField({
  label,
  value,
  editable,
  multiline,
  dir,
  onSave,
}: {
  label: string;
  value: string;
  editable: boolean;
  multiline?: boolean;
  dir: "ltr" | "rtl";
  onSave: (v: string) => Promise<boolean>;
}) {
  const id = useId();
  const [text, setText] = useState<string | null>(null);
  const shown = text ?? value;

  async function commit() {
    const v = text;
    setText(null);
    if (v === null || v === value) return;
    await onSave(v);
  }

  return (
    <div>
      <label htmlFor={id} className="block text-xs text-slate mb-1">
        {label}
      </label>
      {editable ? (
        multiline ? (
          <textarea
            id={id}
            className="input"
            rows={2}
            dir={dir}
            value={shown}
            onChange={(e) => setText(e.target.value)}
            onBlur={commit}
          />
        ) : (
          <input
            id={id}
            className="input"
            dir={dir}
            value={shown}
            onChange={(e) => setText(e.target.value)}
            onBlur={commit}
          />
        )
      ) : (
        <p id={id} className="text-sm whitespace-pre-wrap" dir={dir}>
          {value || "—"}
        </p>
      )}
    </div>
  );
}
