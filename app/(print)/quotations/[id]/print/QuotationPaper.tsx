import Image from "next/image";
import { Fragment, type ReactNode } from "react";
import { dict } from "@/lib/i18n";
import { paperArabic, paperLatin } from "../../../paperFonts";
import { paperAmount, paperDate, type PaperArea, type PaperModel } from "@/lib/quotationPaper";

export type PaperMode = "both" | "en" | "ar";
export type PaperClient = { name: string; phone: string | null; location: string | null };
export type PaperCompany = {
  name_en: string | null;
  name_ar: string | null;
  address_en: string | null;
  address_ar: string | null;
  phone: string | null;
  email: string | null;
  tax_reg_no: string | null;
};

type PaperKey = keyof (typeof dict)["en"];
type L = "en" | "ar";

const GREY = "text-[#6b6a6c]";
const ARABIC_DIGITS = ["٠", "١", "٢", "٣", "٤", "٥", "٦", "٧", "٨", "٩"];
const arabicNumber = (n: number) => String(n).replace(/\d/g, (d) => ARABIC_DIGITS[Number(d)]);
const clean = (v: string | null | undefined) => (v ?? "").trim();
/** Linear metres for a part line: two decimals. */
const paperMetres = (v: number) => v.toLocaleString("en-US", { minimumFractionDigits: 2, maximumFractionDigits: 2 });

/** The printed quotation. Plain markup, no hooks: everything it shows was prepared by buildPaper. */
export function QuotationPaper({
  paper,
  mode,
  code,
  title,
  issueDate,
  validUntil,
  paymentTermsEn,
  paymentTermsAr,
  client,
  company,
  preparedBy,
  draft,
}: {
  paper: PaperModel;
  mode: PaperMode;
  code: string;
  title: string | null;
  issueDate: string;
  validUntil: string | null;
  paymentTermsEn: string | null;
  paymentTermsAr: string | null;
  client: PaperClient | null;
  company: PaperCompany | null;
  preparedBy: string | null;
  draft: boolean;
}) {
  const both = mode === "both";
  const langs: L[] = both ? ["en", "ar"] : [mode];
  const tx = (key: PaperKey, lang: L) => dict[lang][key] as string;

  /** A label in the paper's language(s): "Client / العميل" in both mode. */
  const bi = (key: PaperKey): ReactNode =>
    both ? (
      <>
        {tx(key, "en")} / <span dir="rtl">{tx(key, "ar")}</span>
      </>
    ) : (
      tx(key, mode as L)
    );

  /** English at the start, Arabic at the end (both mode); one text otherwise. */
  const split = (en: ReactNode, ar: ReactNode): ReactNode =>
    both ? (
      <span className="flex justify-between gap-4">
        <span>{en}</span>
        <span dir="rtl">{ar}</span>
      </span>
    ) : mode === "ar" ? (
      ar
    ) : (
      en
    );

  const single = paper.single;
  const rowPad = both ? "py-1" : "py-2";
  const percentText = (p: number | null) => (p === null ? null : (
      <>
        {" "}
        <span dir="ltr" className="[unicode-bidi:isolate]">({p}%)</span>
      </>
    ));
  const amount = (v: number, minus = false) => (
    <span dir="ltr" className="tabular-nums">
      {minus ? "− " : ""}
      {paperAmount(v)}
    </span>
  );

  const area = single && paper.areas.length === 1 ? paper.areas[0] : null;
  const project = [clean(title), area && area.name ? (mode === "ar" ? area.nameAr : area.name) : ""]
    .filter(Boolean)
    .join(" · ");

  const infoRows: { key: PaperKey; value: ReactNode }[] = [
    { key: "paperNumber", value: <span dir="ltr" className="font-semibold">{code}</span> },
    { key: "paperDate", value: <span dir="ltr">{paperDate(issueDate)}</span> },
  ];
  if (validUntil) infoRows.push({ key: "paperValidUntil", value: <span dir="ltr">{paperDate(validUntil)}</span> });
  if (clean(preparedBy)) infoRows.push({ key: "paperPreparedBy", value: preparedBy });

  const areaName = (a: PaperArea, lang: L) =>
    lang === "ar" ? a.nameAr || tx("quoteNoSection", "ar") : a.name || tx("quoteNoSection", "en");

  const terms = (lang: L): string[] => {
    const list: string[] = [];
    if (validUntil) list.push(tx("paperTermValidity", lang).replace("{date}", paperDate(validUntil)));
    const en = clean(paymentTermsEn);
    const ar = clean(paymentTermsAr);
    const pay = lang === "ar" ? ar || (mode === "ar" ? en : "") : en;
    if (pay) list.push(`${tx("paperTermPayment", lang)} ${pay}`);
    list.push(tx("paperTermCurrency", lang));
    return list;
  };

  const companyName = clean(company?.name_en) || "ALLOY";
  const footerLang: L = mode === "ar" ? "ar" : "en";
  const footerName = footerLang === "ar" ? clean(company?.name_ar) || companyName : companyName;
  const footerAddress =
    footerLang === "ar" ? clean(company?.address_ar) || clean(company?.address_en) : clean(company?.address_en);

  return (
    <div
      dir={mode === "ar" ? "rtl" : "ltr"}
      style={{ fontFamily: "var(--font-paper-latin), var(--font-paper-arabic), sans-serif" }}
      className={`${paperLatin.variable} ${paperArabic.variable} paper-sheet mx-auto bg-paper shadow-lg w-[210mm] min-h-[272mm] flex flex-col text-graphite ${
        mode === "ar" ? "text-[13px]" : "text-[12px]"
      }`}
    >
      {/* 1. Header */}
      <header className="paper-block flex items-start justify-between gap-6 border-b-[3px] border-gold pb-4">
        <Image
          src="/alloy-logo.png"
          alt={companyName}
          width={743}
          height={336}
          priority
          className="h-16 w-auto"
        />
        <div className="text-end">
          {langs.map((l) => (
            <div key={l} dir={l === "ar" ? "rtl" : "ltr"} className="text-[22px] font-semibold leading-tight">
              {tx("paperQuotation", l)}
            </div>
          ))}
          {draft && (
            <div className="mt-2 inline-block border border-graphite px-2 py-0.5 text-[10px] font-semibold tracking-wider">
              {bi("paperDraft")}
            </div>
          )}
        </div>
      </header>

      {/* 2. Client and reference */}
      <section className="paper-block grid grid-cols-2 gap-8 py-5">
        <div className="space-y-1">
          {client && (
            <>
              <div className={`${GREY} text-[11px]`}>{bi("paperClient")}</div>
              <div className="text-[15px] font-semibold">{client.name}</div>
              {(clean(client.phone) || clean(client.location)) && (
                <div>
                  {clean(client.phone) && <span dir="ltr">{clean(client.phone)}</span>}
                  {clean(client.phone) && clean(client.location) && " · "}
                  {clean(client.location)}
                </div>
              )}
            </>
          )}
          {project && (
            <>
              <div className={`${GREY} text-[11px] pt-2`}>{bi("paperProject")}</div>
              <div className="font-medium">{project}</div>
            </>
          )}
        </div>
        <div className="space-y-1 self-start">
          {infoRows.map((r) => (
            <div key={r.key} className={`flex items-baseline gap-3 ${both ? "" : "justify-between"}`}>
              {both ? (
                <>
                  <span className={`${GREY} w-24 shrink-0`}>{tx(r.key, "en")}</span>
                  <span className="flex-1 text-center">{r.value}</span>
                  <span className={`${GREY} w-24 shrink-0 text-end`} dir="rtl">
                    {tx(r.key, "ar")}
                  </span>
                </>
              ) : (
                <>
                  <span className={GREY}>{tx(r.key, mode as L)}</span>
                  <span>{r.value}</span>
                </>
              )}
            </div>
          ))}
        </div>
      </section>

      {/* 3. Table */}
      <table className="w-full table-fixed border-collapse">
        <colgroup>
          <col style={{ width: "150px" }} />
          <col />
          <col style={{ width: "110px" }} />
        </colgroup>
        <thead>
          <tr className="border-b-[1.5px] border-graphite text-start">
            <th className="py-1.5 pe-2 text-start font-semibold">{bi("paperItem")}</th>
            <th className="py-1.5 pe-2 text-start font-semibold">{bi("paperIncludes")}</th>
            <th className="py-1.5 text-end font-semibold whitespace-nowrap">
              {both ? (
                <>
                  <div>{tx("paperAmount", "en")}</div>
                  <div dir="rtl">{tx("paperAmount", "ar")}</div>
                </>
              ) : (
                tx("paperAmount", mode as L)
              )}
            </th>
          </tr>
        </thead>
        {paper.areas.map((a) => (
          <tbody key={a.name || "__general"} className="paper-block">
            <tr className="bg-[#f3f0e9] border-b-[1.5px] border-gold">
              <td colSpan={3} className="px-2 py-1.5 text-[13px] font-bold">
                {both && areaName(a, "en") === areaName(a, "ar")
                  ? areaName(a, "en")
                  : split(areaName(a, "en"), areaName(a, "ar"))}
              </td>
            </tr>
            {a.rows.map((r) => (
              <Fragment key={r.category}>
              <tr className={`${r.countertop ? "" : "border-b border-[#dcd9d2] "}align-top`}>
                <td className={`${rowPad} pe-2 font-semibold`}>
                  {both && r.categoryAr !== r.category ? (
                    <div className="flex justify-between gap-2">
                      <span>{r.category}</span>
                      <span dir="rtl">{r.categoryAr}</span>
                    </div>
                  ) : (
                    <div>{mode === "ar" ? r.categoryAr : r.category}</div>
                  )}
                </td>
                <td className={`${rowPad} pe-2 whitespace-pre-wrap`}>
                  {r.countertop ? (
                    both && r.countertop.materialAr !== r.countertop.material ? (
                      <div className="flex justify-between gap-3">
                        <span className="basis-1/2">{r.countertop.material}</span>
                        <span dir="rtl" className="basis-1/2">
                          {r.countertop.materialAr}
                        </span>
                      </div>
                    ) : (
                      <div>{mode === "ar" ? r.countertop.materialAr : r.countertop.material}</div>
                    )
                  ) : both && r.includesAr && r.includesAr !== r.includesEn ? (
                    <div className="flex justify-between gap-3">
                      <span className="basis-1/2">{r.includesEn}</span>
                      <span dir="rtl" className="basis-1/2">
                        {r.includesAr}
                      </span>
                    </div>
                  ) : (
                    <div>{mode === "ar" ? r.includesAr : r.includesEn}</div>
                  )}
                </td>
                <td className={`${rowPad} text-end ${r.countertop ? "font-semibold" : ""}`}>{amount(r.amount)}</td>
              </tr>
              {r.countertop?.parts.map((p, i, all) => {
                const last = i === all.length - 1;
                const qty = (l: L) => (
                  <>
                    {" · "}
                    <span dir="ltr" className="[unicode-bidi:isolate]">
                      {p.metres !== null ? `${paperMetres(p.metres)} ${tx("paperMetreUnit", l)}` : p.pieces}
                    </span>
                  </>
                );
                return (
                  <tr
                    key={`${r.category}-part-${i}`}
                    className={`align-top text-[#6b6a6c] ${last ? "border-b border-[#dcd9d2]" : ""}`}
                  >
                    <td className="py-[2px] pe-2" />
                    <td className="py-[2px] pe-2">
                      {both && p.labelAr !== p.label ? (
                        <div className="flex justify-between gap-3">
                          <span className="basis-1/2">
                            {p.label}
                            {qty("en")}
                          </span>
                          <span dir="rtl" className="basis-1/2">
                            {p.labelAr}
                            {qty("ar")}
                          </span>
                        </div>
                      ) : (
                        <div>
                          {mode === "ar" ? p.labelAr : p.label}
                          {qty(mode === "ar" ? "ar" : "en")}
                        </div>
                      )}
                    </td>
                    <td className="py-[2px] text-end">{amount(p.amount)}</td>
                  </tr>
                );
              })}
              </Fragment>
            ))}
            {!single && (
              <>
                <ClosingRow
                  label={split(
                    `${areaName(a, "en")} ${tx("paperAreaTotal", "en")}`,
                    `${tx("paperAreaTotal", "ar")} ${areaName(a, "ar")}`,
                  )}
                  value={amount(a.subtotal)}
                />
                {a.discount > 0 && (
                  <>
                    <ClosingRow
                      label={split(
                        <>
                          {tx("paperAreaDiscount", "en")}
                          {percentText(a.discountPercent)}
                        </>,
                        <>
                          {tx("paperAreaDiscount", "ar")}
                          {percentText(a.discountPercent)}
                        </>,
                      )}
                      value={amount(a.discount, true)}
                    />
                    <ClosingRow
                      label={split(tx("paperAfterDiscount", "en"), tx("paperAfterDiscount", "ar"))}
                      value={amount(a.net)}
                    />
                  </>
                )}
              </>
            )}
          </tbody>
        ))}
      </table>

      {/* 4. Totals */}
      <section className="paper-block mt-5 ms-auto w-[380px] space-y-1.5">
        <TotalsLine both={both} mode={mode} label={tx("paperSubtotal", "en")} labelAr={tx("paperSubtotal", "ar")} value={amount(paper.totals.subtotal)} />
        {paper.totals.areaDiscount > 0 && (
          <TotalsLine
            both={both}
            mode={mode}
            label={tx("paperAreaDiscount", "en")}
            labelAr={tx("paperAreaDiscount", "ar")}
            extra={percentText(paper.totals.areaDiscountPercent)}
            value={amount(paper.totals.areaDiscount, true)}
          />
        )}
        {paper.totals.discount > 0 && (
          <TotalsLine
            both={both}
            mode={mode}
            label={tx("paperDiscount", "en")}
            labelAr={tx("paperDiscount", "ar")}
            extra={percentText(paper.totals.discountPercent)}
            value={amount(paper.totals.discount, true)}
          />
        )}
        <TotalsLine
          both={both}
          mode={mode}
          label={tx("paperTax", "en")}
          labelAr={tx("paperTax", "ar")}
          extra={
            <>
              {" "}
              <span dir="ltr" className="[unicode-bidi:isolate]">{paper.totals.taxPct}%</span>
            </>
          }
          value={amount(paper.totals.tax)}
        />
        <div className="border-t-2 border-gold pt-1.5">
          <TotalsLine
            both={both}
            mode={mode}
            label={tx("paperTotal", "en")}
            labelAr={tx("paperTotal", "ar")}
            value={amount(paper.totals.total)}
            big
          />
        </div>
      </section>

      {/* 5-7. Terms, signatures and footer stay together: on one page, or all on the next */}
      <div className="paper-block mt-auto pt-5">
        <section className="border-t border-[#dcd9d2] pt-3 leading-[1.35]">
          <div className={`grid gap-6 ${both ? "grid-cols-2" : "grid-cols-1"}`}>
            {langs.map((l) => (
              <div key={l} dir={l === "ar" ? "rtl" : "ltr"}>
                <div className="mb-1 font-semibold">{tx("paperTerms", l)}</div>
                <ol className="space-y-0.5">
                  {terms(l).map((text, i) => (
                    <li key={i} className="flex gap-2">
                      <span className="shrink-0">{l === "ar" ? `${arabicNumber(i + 1)}.` : `${i + 1}.`}</span>
                      <span>{text}</span>
                    </li>
                  ))}
                </ol>
              </div>
            ))}
          </div>
        </section>

        <section className="mt-4 grid grid-cols-2 gap-16">
          {(["paperForCompany", "paperClientAcceptance"] as const).map((key) => (
            <div key={key} className="mt-[28px] border-t border-graphite pt-1.5">
              {langs.map((l) => (
                <div key={l} dir={l === "ar" ? "rtl" : "ltr"} className="text-center">
                  {tx(key, l)}
                </div>
              ))}
            </div>
          ))}
        </section>

        <footer className={`mt-4 border-t border-[#dcd9d2] pt-3 text-[12px] ${GREY}`}>
          <Footer parts={[footerName, footerAddress]} />
          <Footer
            parts={[
              clean(company?.phone) && <span dir="ltr">{clean(company?.phone)}</span>,
              clean(company?.email) && <span dir="ltr">{clean(company?.email)}</span>,
              clean(company?.tax_reg_no) && (
                <span>
                  {tx("paperTaxNo", footerLang)} <span dir="ltr">{clean(company?.tax_reg_no)}</span>
                </span>
              ),
            ]}
          />
        </footer>
      </div>
    </div>
  );
}

/** One footer line: the parts that exist, separated by dots (none leading or trailing). */
function Footer({ parts }: { parts: (ReactNode | false | "")[] }) {
  const shown = parts.filter(Boolean);
  if (shown.length === 0) return null;
  return (
    <div>
      {shown.map((p, i) => (
        <span key={i}>
          {i > 0 && <span className="mx-2">·</span>}
          {p}
        </span>
      ))}
    </div>
  );
}

/** A row under an area: label across the first two columns, amount in the third. */
function ClosingRow({ label, value }: { label: ReactNode; value: ReactNode }) {
  return (
    <tr className="font-semibold">
      <td colSpan={2} className="py-1 pe-2 text-end">
        {label}
      </td>
      <td className="py-1 text-end">{value}</td>
    </tr>
  );
}

/** One line of the totals block: label (and its Arabic twin in both mode) and the amount. */
function TotalsLine({
  both,
  mode,
  label,
  labelAr,
  extra,
  value,
  big,
}: {
  both: boolean;
  mode: PaperMode;
  label: string;
  labelAr: string;
  extra?: ReactNode;
  value: ReactNode;
  big?: boolean;
}) {
  const size = big ? "text-[16px] font-bold" : "";
  if (both) {
    return (
      <div className={`grid grid-cols-[1fr_1fr_auto] items-baseline gap-2 ${size}`}>
        <span className="whitespace-nowrap">
          {label}
          {extra}
        </span>
        <span dir="rtl" className="whitespace-nowrap text-end">
          {labelAr}
          {extra}
        </span>
        {value}
      </div>
    );
  }
  return (
    <div className={`flex items-baseline justify-between gap-3 ${size}`}>
      <span className="whitespace-nowrap">
        {mode === "ar" ? labelAr : label}
        {extra}
      </span>
      {value}
    </div>
  );
}
