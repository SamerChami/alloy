# Stage 20d-3 — Print the quotation (A4, English / Arabic / both, whole or one area)

Model: Sonnet. Read `CLAUDE.MD` first. Surgical edits only; no database change.
Design: Project docs `claude/10-design-20d-areas-print.md` and `claude/11-status-stage-20d.md`. Layout reference: the two sheets described in section D below (they follow the mock-up Samer approved).

## Step 0 — before anything else
1. **Port 3000 must be free.** Run `Get-NetTCPConnection -LocalPort 3000 -State Listen -ErrorAction SilentlyContinue`. If it returns anything, a dev server is running: STOP and tell Samer to stop it (a build while it runs breaks it). Do not continue until the port is free.
2. `git status` must show as new ONLY: `lib/quotationPaper.ts`, `lib/quotationPaper.test.ts`, `public/alloy-logo.png`, `tasks/STAGE-20d3-PRINT-TASK.md`, `tasks/STAGE-20d2-FIX-TASK.md`. Anything else: stop and report.
3. `npm test`: the 12 new tests in `lib/quotationPaper.test.ts` must pass.

## Already written by Claude (chat) — do NOT change
`lib/quotationPaper.ts`: `buildPaper(q, areas, categoryRows, areaTotals, area)` → `PaperModel | null`; `printableAreas`, `areaToParam`, `paramToArea`, `GENERAL_AREA_PARAM`, `paperDate`, `paperAmount`, `marginAfterDiscounts`; types `PaperModel`, `PaperArea`, `PaperRow`, `PaperTotals`, `AreaTotalsRow`, `PaperQuotation`.
`public/alloy-logo.png` (743 × 336).

## Rules
- EVERY amount on the paper comes from `buildPaper` (which only reads what the database stored). Never add, subtract or round money in a component.
- The paper's language is chosen on the print page, independent of the app's language. Texts come from `lib/i18n.ts` through `dict.en[key]` / `dict.ar[key]` (not `t()`), so both languages can be on one sheet. All new keys go in BOTH lists.
- Amounts with `paperAmount` (no currency suffix; the column header names the currency), always `dir="ltr"` and `tabular-nums`. Dates with `paperDate`.
- Office roles only. Nothing internal on the paper: no cost, margin, list price, price warning, item code or line.

## A. Colours
`tailwind.config.ts`: add `gold: "#89764B"` and `graphite: "#414042"` to the colours (ALLOY's logo colours; the rest of the palette is remapped in the next stage). The paper uses `text-graphite` for text and `gold` for rules only (gold is too light for small text).

## B. Route — outside the app's sidebar
- New route group: `app/(print)/layout.tsx` and `app/(print)/quotations/[id]/print/page.tsx` (URL `/quotations/<id>/print`).
- `app/(print)/layout.tsx`: same sign-in and active-profile check as `app/(app)/layout.tsx`, but renders only `{children}` (no sidebar, no padding).
- `page.tsx` (server component): office-role check exactly like `app/(app)/quotations/[id]/page.tsx` (redirect others to `/dashboard`). `searchParams`: `lang` = `both` (default) | `en` | `ar`; `area` (optional; parse with `paramToArea`).
  Load: the quotation (`QUOTATION_COLUMNS` plus `created_by`, with `client:clients(id, full_name, phone, location)`), `quotation_areas`, `quotation_area_categories` (both with their column lists, this quotation), `company_settings` (single row: `name_en, name_ar, address_en, address_ar, phone, email, tax_reg_no`), the preparer's name (`profiles.full_name` where `id = created_by`; skip when null), and `supabase.rpc("quotation_area_totals", { p_quotation_id: id })` (rows of `AreaTotalsRow`).
  `const paper = buildPaper(quotation, areas, areaCategories, areaTotals, paramToArea(area))`.
  Not found quotation → the existing `QuotationNotFound`. `paper === null` → a short message (`paperNothing`) with a link back to the quotation.
  `export async function generateMetadata`: title = the quotation code, plus ` — <area name>` when one area is printed (this becomes the PDF file name).

## C. Toolbar (client component `PrintToolbar.tsx`, class `print:hidden`)
A bar above the sheet (`sticky top-0`, white, bottom border), using the APP language (`useLang` / `t()`): 
- link back to the quotation (`paperBack`), 
- select "Paper language" (`paperLangBoth` / `paperLangEn` / `paperLangAr`),
- select "Print" (`paperAllAreas` + one option per `printableAreas(areas)`; the no-name area shows `t("quoteNoSection")`; values through `areaToParam`). Hide this select when there is only one printable area,
- primary button with the `Printer` icon (`paperPrint`) → `window.print()`.
Changing a select does `router.replace` with the new query (keep the other parameter). Both selects have labels tied with `useId()`.

## D. The sheet (`QuotationPaper.tsx`, no hooks, no client code)
Props: `paper`, `mode` (`both` | `en` | `ar`), the quotation fields it prints, client, company, preparer name, `draft: boolean`.
Sheet: a white box `w-[210mm] min-h-[270mm]` centred on a `bg-mist` page with a shadow on screen; `text-graphite`, 12 px base (13 px in `ar` mode), flex column so the footer block sits at the bottom of the first page. Mode `ar`: `dir="rtl"` on the sheet; modes `en` and `both`: `dir="ltr"`. Arabic text in `both` mode gets `dir="rtl"` on its own element.
Print CSS in `app/globals.css`: `@page { size: A4; margin: 12mm; }` and, under `@media print`, the page background white, the sheet with no shadow, no margin and `width: auto`; `break-inside: avoid` on each area block, the totals block, the terms block and the signature block. Screen: sheet padding `12mm`; print: padding 0 (the page margin does it).
A two-language helper inside the file: `mode === "both"` shows English and Arabic (side by side or stacked as described per block); `en` / `ar` show one.

Blocks, top to bottom:
1. **Header**, bottom border 3 px gold: the logo (`next/image`, `src="/alloy-logo.png"`, width 743, height 336, `priority`, shown 64 px high, width auto, `alt` = company name) on the start side; on the end side the word "Quotation" / "عرض سعر" (22 px semibold; both lines in `both` mode). When `draft`: under it a small `paperDraft` tag ("DRAFT" / "مسودة") in `text-graphite` with a 1 px border — so an unsent paper is not mistaken for an issued one.
2. **Client and reference**, two columns:
   - Client label; client name (15 px semibold); phone and location on one line (skip the missing ones); Project label; project = the quotation `title`, and when one area is printed, ` · ` + the area name (Arabic name in `ar` mode; the no-name area adds nothing). No title and no area → skip the Project lines.
   - A small grid: Number (the code, `dir="ltr"`, semibold) · Date (`issue_date`) · Valid until (`valid_until`; skip when null) · Prepared by (skip when unknown). In `both` mode each row has the English label at the start and the Arabic label at the end.
3. **Table**, three columns: Item (150 px) · Includes · Amount JD (about 96 px, end-aligned). Header row with a 1.5 px graphite bottom border.
   For each `paper.areas` entry:
   - an area row across the table, background `#f3f0e9`, bold 13 px, 1.5 px gold bottom border: the area name (`both`: English at the start, Arabic at the end; the no-name area uses `quoteNoSection` from each language). **When `paper.single` is true and there is only this area, still show the row.**
   - one row per `rows` entry: category (semibold; `both`: Arabic name under the English) · includes text (`both`: Arabic under the English in a lighter grey `#6b6a6c`) · `paperAmount(amount)`.
   - closing rows, end-aligned, semibold, only on the COMBINED paper (`!paper.single`): "<Area> total" = `subtotal`; and when `discount > 0`: "Area discount" with ` (N %)` when `discountPercent` is set (wrapped `dir="ltr"`) showing `− paperAmount(discount)`, then "After discount" = `net`. On a single-area paper skip these rows (the totals block says it).
4. **Totals**, a block 330 px wide at the end side: Subtotal · Discount (only when `totals.discount > 0`; ` (N %)` when `discountPercent` is set; shown as `− …`) · Sales tax `taxPct %` · a 2 px gold rule · **Total JD** (16 px bold). `both` mode: English label, Arabic label, amount in three columns.
5. **Terms**, top border 1 px `#dcd9d2`; `both` mode: English column and Arabic column side by side; numbered `1.` `2.` `3.` in English and `١.` `٢.` `٣.` in Arabic:
   1. `paperTermValidity` with the date: "This quotation is valid until 27 / 12 / 2026." (skip the term and renumber when `valid_until` is null).
   2. `paperTermPayment` + the quotation's `payment_terms_en` / `payment_terms_ar` (skip the term when that language's text is empty; in `ar` mode fall back to the English text only if the Arabic is empty).
   3. `paperTermCurrency`.
6. **Signatures**: two lines side by side with space above them to sign: `paperForCompany` and `paperClientAcceptance`.
7. **Footer**, top border, 12 px grey `#6b6a6c`, pushed to the bottom (`mt-auto`): company name · address · phone (`dir="ltr"`) · email (`dir="ltr"`) · `paperTaxNo` + number (`dir="ltr"`), from `company_settings`; Arabic address in `ar` mode; in `both` mode the English line only (as in the mock-up). No page number.

## E. Entry point and three small fixes on the quotation screen
- `QuotationEditor.tsx`: in the actions row (all statuses), a ghost link-button with the `Printer` icon and `paperPrint` text: `<Link href={"/quotations/" + id + "/print"} target="_blank">`. Disabled look and no navigation when there are no lines.
- `TotalsCard.tsx`, internal box: under the Margin line add `quoteMarginAfterDiscounts` using `marginAfterDiscounts(cost.revenue, cost.cost, subtotal_jod + area_discount_jod, area_discount_jod + discount_jod)` (database figures, not the typing preview), shown as `jod(margin)` and ` (x.x %)` of its `revenue`; only when the total discount is above 0 and a cost is known. Red (`text-rust`) when negative.
- `TotalsCard.tsx`: the discount kind select gets its own `aria-label` (`quoteDiscountType`); the value input keeps `quoteDiscount`.
- `PrintTextsCard.tsx`: in the Arabic app language, the area heading shows the area's Arabic name when it has one (same rule as the lines table header). Pass what it needs.

## F. `lib/i18n.ts` — new keys
| key | English | Arabic |
|---|---|---|
| paperQuotation | Quotation | عرض سعر |
| paperDraft | DRAFT | مسودة |
| paperClient | Client | العميل |
| paperProject | Project | المشروع |
| paperNumber | Number | الرقم |
| paperDate | Date | التاريخ |
| paperValidUntil | Valid until | صالح لغاية |
| paperPreparedBy | Prepared by | أعدّه |
| paperItem | Item | البند |
| paperIncludes | Includes | يشمل |
| paperAmount | Amount JD | المبلغ (د.أ) |
| paperAreaTotal | total | مجموع |
| paperAreaDiscount | Area discount | خصم القسم |
| paperAfterDiscount | After discount | بعد الخصم |
| paperSubtotal | Subtotal | المجموع الفرعي |
| paperDiscount | Discount | الخصم |
| paperTax | Sales tax | ضريبة المبيعات |
| paperTotal | Total JD | الإجمالي بالدينار الأردني |
| paperTerms | Terms | الشروط |
| paperTermValidity | This quotation is valid until {date}. | هذا العرض صالح لغاية {date}. |
| paperTermPayment | Payment: | الدفع: |
| paperTermCurrency | Prices are in Jordanian dinars. | الأسعار بالدينار الأردني. |
| paperForCompany | For ALLOY | عن ALLOY |
| paperClientAcceptance | Client acceptance | موافقة العميل |
| paperTaxNo | Tax Reg No. | الرقم الضريبي |
| paperBack | Back to the quotation | العودة إلى العرض |
| paperLanguage | Paper language | لغة الورقة |
| paperLangBoth | English and Arabic | العربية والإنجليزية |
| paperLangEn | English only | الإنجليزية فقط |
| paperLangAr | Arabic only | العربية فقط |
| paperWhat | Print | الطباعة |
| paperAllAreas | The whole quotation | العرض كاملًا |
| paperPrint | Print | طباعة |
| paperNothing | This quotation has nothing to print yet. | لا يوجد في هذا العرض ما يُطبع بعد. |
| quoteMarginAfterDiscounts | Margin after discounts | الهامش بعد الخصومات |
| quoteDiscountType | Discount type | نوع الخصم |
Area total label: English `"<Area> total"` (name then the word), Arabic `"مجموع <Area>"` (the word then the name). `{date}`: plain `.replace("{date}", …)`.

## G. Verify, then commit
1. `npm run lint`, `npm run typecheck`, `npm test`, `npm run build`. All pass (port 3000 still free).
2. Report files changed, the four results, and anything you could not do exactly as written.
3. Commit everything, including the two task files: `feat(quotations): Stage 20d-3 — print the quotation: A4, English / Arabic / both, whole or one area`. Do not push. Report the hash.

## Not in this task
The gold and grey rebrand of the app (20d-4); a settings screen for the company block and the standard categories; e-mailing the PDF; page numbers; a second sheet layout for very long quotations (the table simply flows onto the next page).
