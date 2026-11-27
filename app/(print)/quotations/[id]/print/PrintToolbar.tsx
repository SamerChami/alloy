"use client";

import { useId } from "react";
import Link from "next/link";
import { usePathname, useRouter, useSearchParams } from "next/navigation";
import { ArrowLeft, Printer } from "lucide-react";
import { useLang } from "@/components/lang-provider";
import { areaToParam } from "@/lib/quotationPaper";

export function PrintToolbar({
  quotationId,
  mode,
  area,
  areaNames,
}: {
  quotationId: string;
  mode: "both" | "en" | "ar";
  /** The `area` query value as given ("" = the whole quotation). */
  area: string;
  /** Names of the printable areas ("" = the area with no name). */
  areaNames: string[];
}) {
  const { t } = useLang();
  const router = useRouter();
  const pathname = usePathname();
  const search = useSearchParams();
  const langId = useId();
  const areaId = useId();

  function setParam(key: "lang" | "area", value: string) {
    const next = new URLSearchParams(search.toString());
    if (value) next.set(key, value);
    else next.delete(key);
    const qs = next.toString();
    router.replace(qs ? `${pathname}?${qs}` : pathname);
  }

  return (
    <div className="print:hidden sticky top-0 z-10 -mt-6 mb-6 bg-paper border-b border-line px-4 py-3 flex flex-wrap items-center gap-4">
      <Link
        href={`/quotations/${quotationId}`}
        className="inline-flex items-center gap-1.5 text-sm text-slate hover:text-ink transition-colors"
      >
        <ArrowLeft size={15} className="rtl:rotate-180" aria-hidden />
        {t("paperBack")}
      </Link>

      <div className="flex items-center gap-2 ms-auto">
        <label htmlFor={langId} className="text-xs text-slate">
          {t("paperLanguage")}
        </label>
        <select id={langId} className="input w-auto py-1" value={mode} onChange={(e) => setParam("lang", e.target.value)}>
          <option value="both">{t("paperLangBoth")}</option>
          <option value="en">{t("paperLangEn")}</option>
          <option value="ar">{t("paperLangAr")}</option>
        </select>
      </div>

      {areaNames.length > 1 && (
        <div className="flex items-center gap-2">
          <label htmlFor={areaId} className="text-xs text-slate">
            {t("paperWhat")}
          </label>
          <select id={areaId} className="input w-auto py-1" value={area} onChange={(e) => setParam("area", e.target.value)}>
            <option value="">{t("paperAllAreas")}</option>
            {areaNames.map((name) => (
              <option key={name || "__general"} value={areaToParam(name)}>
                {name || t("quoteNoSection")}
              </option>
            ))}
          </select>
        </div>
      )}

      <button type="button" className="btn-primary inline-flex items-center gap-2 text-sm" onClick={() => window.print()}>
        <Printer size={15} aria-hidden />
        {t("paperPrint")}
      </button>
    </div>
  );
}
