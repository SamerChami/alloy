# Stage 20d-2 — Areas, categories, area discounts and payment terms on the quotation screen (app half)

Model: Sonnet. Read `CLAUDE.MD` first (ignore the SketchUp parts of `tasks/_PREAMBLE.md`; its "surgical diffs only" and "stop and report if blocked" rules apply). 
Design: Project doc `claude/10-design-20d-areas-print.md`. The database half (20d-1, migration `20261127120000_quotation_areas.sql`) is applied to the live database. Read that migration's header comment before starting.

## Step 0 — check the starting point (no edits)
`git status` must show as new ONLY: `lib/quotationAreas.ts`, `lib/quotationAreas.test.ts`, `tasks/STAGE-20d2-AREAS-SCREENS-TASK.md`
(and, if Stage 20d-1 Step 2 has not been done yet: the migration, `supabase/tests/20d_area_checks.sql`, `tasks/STAGE-20d1-AREAS-DB-TASK.md` — in that case do that task's Step 2 first, as its own commit).
Anything else: stop and report. Run `npm test`: the 8 new tests in `lib/quotationAreas.test.ts` must pass.

## Already written by Claude (chat) — do NOT change
`lib/quotationAreas.ts`: types `QuotationAreaRow`, `QuotationAreaCategoryRow`, `QuoteCategoryRow`; column lists `QUOTATION_AREA_COLUMNS`, `QUOTATION_AREA_CATEGORY_COLUMNS`, `QUOTE_CATEGORY_COLUMNS`; `DEFAULT_CATEGORY`, `areaKey`, `categoryKey`, `discountOn`, `areaTotals` (the preview mirror of the database), `groupByAreaCategory`, `categoryChoices`.

## What the database now does (use it, never recompute or store it)
- Every line has `category` (text, default `Cabinets`). The app may change `section` and `category` on a draft line; both are stored trimmed.
- `quotation_areas` (one row per area = trimmed section; `name = ''` for lines with no section) and `quotation_area_categories` (one row per area + category) are created and filled by the database whenever lines change. Amount columns (`subtotal_jod`, `discount_jod`, `net_jod`, `line_count`, `amount_jod`) are read-only for the app: never send them.
- The app MAY update, on a draft: `quotation_areas.name_ar`, `.sort_order`, `.discount_kind`, `.discount_value`; `quotation_area_categories.category_ar`, `.includes_en`, `.includes_ar`, `.sort_order`. Keys for updates: `.eq("quotation_id", id).eq("name", area)` and `.eq("quotation_id", id).eq("area", area).eq("category", category)`.
- Deleting a `quotation_area_categories` row that still has lines = "back to the standard text" (the database makes it again from `quote_categories`). Deleting a `quotation_areas` row is allowed only when it has no lines.
- Rename an area ONLY with `supabase.rpc("quotation_rename_area", { p_quotation_id, p_old, p_new })` (`''` = the no-section area). It refuses a name that already exists.
- `quotations.subtotal_jod` is now AFTER the area discounts. `quotations.area_discount_jod` = sum of the area discounts. So: lines total = `subtotal_jod + area_discount_jod`.
- `quotations.payment_terms_en`, `.payment_terms_ar`: editable on a draft only.
- `quote_categories`: the standard category list (office read/write).
- `price_display` is no longer used (the paper always shows one amount per category). Stop showing it; leave the column and the type alone.

## Rules (unchanged from 20b / 20c)
- After every write, reload from the database (`reload()` in `QuotationEditor`); show the database's own error message when it refuses.
- Every visible text through `t(...)`; add both English and Arabic to `lib/i18n.ts`. RTL-safe classes only.
- Do not change the lines table's column widths, the sticky actions column or the measurements of the line edit form (20b-FIX3…FIX6).
- Office-only page already; no new non-office path.

## A. `lib/quotations.ts`
- `QuotationRow`: add `area_discount_jod: number; payment_terms_en: string | null; payment_terms_ar: string | null;` and add the three to `QUOTATION_COLUMNS`.
- `QuotationItemRow`: add `category: string;` and add `category` to `QUOTATION_ITEM_COLUMNS`.
- Fix test fixtures that typecheck now complains about. No behaviour change. `groupBySection` stays (other callers may use it).

## B. Loading — `app/(app)/quotations/[id]/page.tsx` and `QuotationEditor.tsx`
- `page.tsx`: also load `quotation_areas` (`QUOTATION_AREA_COLUMNS`, this quotation, order `sort_order`, `name`), `quotation_area_categories` (`QUOTATION_AREA_CATEGORY_COLUMNS`, this quotation) and `quote_categories` (`QUOTE_CATEGORY_COLUMNS`, order `sort_order`). Pass them to `QuotationEditor` as `areas`, `areaCategories`, `categories`.
- `QuotationEditor`: keep `areas` and `areaCategories` in state; `reload()` reads them again together with the quotation and lines (same `Promise.all`). `categories` is a plain prop.
- New write helpers next to `updateLine`, all through `write(...)`:
  `updateArea(name, patch)`, `updateAreaCategory(area, category, patch)`, `resetAreaCategory(area, category)` (delete), `renameArea(oldName, newName)` (the rpc).

## C. `LinesTable.tsx` — group by area, then category
New props: `areas`, `areaCategories`, `categoryNames: string[]` (= `categoryChoices(categories, lines.map(l => l.category))`, computed in the editor), `onUpdateArea`, `onRenameArea`.
Use `groupByAreaCategory(lines, areas, areaCategories)` instead of `groupBySection`.
1. **Area header row** (replaces today's section row, same `bg-mist/60` full-width row): area name (`g.area || t("quoteNoSection")`), then, when `g.row?.name_ar`, the Arabic name in `text-slate` `dir="rtl"`. In a draft, at the end of the row (inside the same cell, `flex justify-between`), a ghost icon button `Settings2` (lucide, size 14) with `aria-label`/`title` = `quoteAreaSettings` that opens the area settings row (C4). Only one settings row or line edit form open at a time.
2. **Category sub-header row** under it for each category: full-width cell, `ps-6`, `text-xs font-medium`: category name, and at the end the category amount `jod(c.amount)` in `tabular-nums` `dir="ltr"`. No controls here.
3. **Lines** exactly as today (same cells). The running `#` keeps counting across the whole table.
4. **Area settings row** (draft only, opened by C1): full-width row using the SAME sticky box pattern as the line edit form (`sticky start-0 w-[calc(100cqw-1.5rem)] max-w-full`, grid `grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3`): 
   - Name (text; empty allowed = the "General" area) · Arabic name (`dir="rtl"`) · Discount kind (select: `quoteDiscountPercent` / `quoteDiscountAmount`) · Discount value (number, min 0, step 0.001, `dir="ltr"`).
   - Buttons Cancel / Save. Save: if the name changed → `onRenameArea(old, new)` first and stop on failure; then `onUpdateArea(newName, { name_ar: … || null, discount_kind, discount_value })` only for the fields that changed. Reject a negative or non-numeric value and a percent above 100 (keep the form open, no write).
   - Enter saves, Escape cancels; focus goes to the name field on open and back to the settings button on close (same `reg`/`focusNext` mechanism as the line edit form). Labels tied with ids.
5. **Area footer** (replaces today's "Section total" row): keep the same row and cells; label `quoteAreaTotal`; value `g.row ? g.row.subtotal_jod : g.subtotal`. When `Number(g.row?.discount_jod) > 0`, add two more rows in the same style: `quoteAreaDiscount` (with ` (N %)` in `dir="ltr"` when the kind is percent) showing `− jod(discount_jod)`, and `quoteAreaNet` showing `jod(net_jod)` in `font-semibold`.
6. **Line edit form**: add a Category field right after Section: `<input list="line-categories">` with a `<datalist id="line-categories">` of `categoryNames`; `Edit` gets `category`; `saveEdit` sends `category: edit.category.trim() || null`. Put it so the grid stays tidy: Description (span 2) · Section (span 1) · Category (span 1) on the first `lg` row; the rest unchanged.

## D. New file `app/(app)/quotations/[id]/PrintTextsCard.tsx` — what the client will read
A `card p-5` placed between the lines card and the totals card. Title `quotePrintTexts`, one line of help `quotePrintTextsHelp` (`text-xs text-slate`).
Props: `groups` (the `groupByAreaCategory` result), `draft`, `busy`, `onUpdate(area, category, patch)`, `onReset(area, category)`.
For each area (heading = area name or `quoteNoSection`), for each category with a `row`:
- a responsive grid row (`grid-cols-1 md:grid-cols-[10rem_1fr_1fr_7rem] gap-3 items-start`):
  category name with, under it, an input for the Arabic category name (`dir="rtl"`, label `quoteCategoryAr`) · textarea `includes_en` (rows 2, label `quoteIncludesEn`, `dir="ltr"`) · textarea `includes_ar` (rows 2, label `quoteIncludesAr`, `dir="rtl"`) · amount `jod(row.amount_jod)` (`tabular-nums text-end`, `dir="ltr"`).
- Each field saves on blur when changed (same pattern as `DetailField` in `QuotationEditor.tsx`: local text state, commit on blur, `null` when empty).
- Draft only: a small ghost button `quoteStandardText` (icon `RotateCcw`, size 13) that calls `onReset`. Not a draft: plain text, no inputs, `—` when empty.
- Every input/textarea has a label tied with `useId()`.
A category that has lines but no `row` yet (only between a write and its reload): show the name and amount only.

## E. `TotalsCard.tsx`
- New props: `areas: QuotationAreaRow[]`.
- When `Number(quotation.area_discount_jod) > 0` (or the preview's `areaDiscount > 0`): first two rows become `quoteLinesTotal` (= subtotal + area discounts) and `quoteAreaDiscounts` (`− …`), then the existing `quoteSubtotal` row. Otherwise unchanged.
- Preview while typing: replace `quotationTotals(...)` with `areaTotals(lines.map(l => ({ section: l.section, qty: Number(l.qty), unitPriceJod: Number(l.unit_price_jod) })), areas.map(a => ({ name: a.name, discountKind: a.discount_kind, discountValue: Number(a.discount_value) })), { … same opts … })`.
- The "discount is more than the subtotal" note keeps working against `subtotal_jod`.
- Remove the "Prices on the printed quotation" select (the `DISPLAYS` constant, its label and its `onUpdate({ price_display })`). Leave the i18n keys in place.

## F. Details card in `QuotationEditor.tsx`
Add two `DetailField`s after Notes, each `multiline`, editable when `draft` only: `quotePaymentTermsEn` (value `payment_terms_en`) and `quotePaymentTermsAr` (value `payment_terms_ar`; add an optional `dir` prop to `DetailField` and pass `"rtl"`). Save `v.trim() || null`.

## G. Adding lines
- `ManualLineForm.tsx`: new prop `categoryNames`; a Category field after Section (`input` + `datalist`, default value `DEFAULT_CATEGORY`); send `category`.
- `CataloguePicker.tsx`: new prop `categoryNames`; a Category field next to Section. Default: `DEFAULT_CATEGORY` when the chosen item's kind is `product`, otherwise `Accessories` when that name is in `categoryNames`; the user can change it. After `quotation_add_product` returns the new line, if the chosen category differs from the line's `category`, update the line (`.update({ category }).eq("id", line.id)`) before calling `onAdded`.
- `SketchUpImportDialog.tsx`: no category choice (imported cabinets are `Cabinets`). Two small fixes while here: compare sections trimmed with `areaKey` when counting the lines a replace will remove, and give the dialog container `role="dialog" aria-modal="true" aria-labelledby=<its title id>`.

## H. Small deferred items to fold in (only these)
- Arabic for `quoteImportParts` and `quoteFromParts`: `من أجزائه`.
- The inline Qty and Unit price inputs in `LinesTable`: add `aria-label={t("qty")}` / `aria-label={t("unitPrice")}`.

## I. `lib/i18n.ts` — new keys (English / Arabic)
| key | English | Arabic |
|---|---|---|
| quoteCategory | Category | الفئة |
| quoteAreaSettings | Area name and discount | اسم القسم والخصم |
| quoteAreaName | Area name | اسم القسم |
| quoteAreaNameAr | Area name in Arabic | اسم القسم بالعربية |
| quoteAreaTotal | Area total | مجموع القسم |
| quoteAreaDiscount | Area discount | خصم القسم |
| quoteAreaNet | Area after discount | القسم بعد الخصم |
| quoteLinesTotal | Lines total | مجموع البنود |
| quoteAreaDiscounts | Area discounts | خصومات الأقسام |
| quotePrintTexts | Printed on the quotation | ما يُطبع في العرض |
| quotePrintTextsHelp | The client sees one amount per category, with this text. The lines above are not printed. | يرى العميل مبلغًا واحدًا لكل فئة مع هذا النص. البنود أعلاه لا تُطبع. |
| quoteCategoryAr | Category name in Arabic | اسم الفئة بالعربية |
| quoteIncludesEn | Includes (English) | يشمل (بالإنجليزية) |
| quoteIncludesAr | Includes (Arabic) | يشمل (بالعربية) |
| quoteStandardText | Back to the standard text | إعادة النص القياسي |
| quotePaymentTermsEn | Payment terms (English) | شروط الدفع (بالإنجليزية) |
| quotePaymentTermsAr | Payment terms (Arabic) | شروط الدفع (بالعربية) |
Change the English of `quoteSection` to `Area` (Arabic stays `القسم`) and of `quoteSectionHint` only if it says "section" (use "area").

## J. Verify, then commit
1. `npm run lint`, `npm run typecheck`, `npm test`, `npm run build` (dev server stopped first). All pass.
2. Report: files changed (short diff summary), the four results, and anything in this task you could not do exactly as written.
3. Commit: `feat(quotations): Stage 20d-2 — areas, categories, area discounts and payment terms on the quotation screen`. Do not push. Report the hash.

## Not in this task
Printing / PDF (20d-3); the gold and grey rebrand (20d-4); a settings screen for `quote_categories` and `company_settings`; reordering areas or categories by drag; the countertop linear-metre calculator; the other deferred notes in docs 07 and 09.
