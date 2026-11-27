# Stage 20d-2-FIX — tester findings on the areas screen (polish only)

Model: Sonnet. Read `CLAUDE.MD` first. Surgical edits only; no database change. The tester (27 Nov 2026, commit `ba66313`) found every number and every action correct; these are the usability points worth fixing now.

## 1. Area settings form: errors where the user is looking (`LinesTable.tsx`, `QuotationEditor.tsx`)
- Today a refusal from the database (e.g. "This quotation already has an area with that name.") is shown only at the top of the page, and a percent above 100 is rejected silently.
- `QuotationEditor`: pass the current `error` text to `LinesTable` as `error`, and a `onClearError` callback (`() => setError(null)`).
- `LinesTable`, area settings form: while the form is open, show `error` inside the form, above the buttons, as `text-rust text-sm` with `role="alert"`. Opening the form, Cancel and Escape call `onClearError`.
- Local validation message in the same place (a local state, shown instead of the database error): when the value is not a number, is negative, or the kind is percent and the value is above 100 → `quoteAreaDiscountInvalid`. Give the value input `max={100}` when the kind is percent.
- The top-of-page error stays as it is for everything else.

## 2. Arabic screen shows the Arabic names (`LinesTable.tsx`, `PrintTextsCard.tsx`)
- Category label: when `lang === "ar"` and the category row has `category_ar`, show `category_ar`; otherwise the category name. Apply to the category sub-header in the lines table and the category name in the printed-texts card (the "Category name in Arabic" input stays).
- Area header: when `lang === "ar"` and the area row has `name_ar`, show `name_ar` first and the English name after it in `text-slate`; in English keep today's order. Put the two names in a `flex items-baseline gap-2` wrapper (today they touch). The no-name area keeps `t("quoteNoSection")`.

## 3. Direction of the English fields in the Arabic screen
- Payment terms (English) in the details card: pass `dir="ltr"` (the `DetailField` `dir` prop added in 20d-2); also apply it to the read-only text when not a draft.
- Printed-texts card: confirm the English "includes" textarea and its read-only text have `dir="ltr"` and the Arabic ones `dir="rtl"`; add where missing.
- Area footer: the percent in "Area discount (10 %)" must be wrapped so it reads `(10 %)` in Arabic too: `<span dir="ltr">(10 %)</span>` with a normal space before it.

## 4. "Back to the standard text" only when it does something (`PrintTextsCard.tsx`, `QuotationEditor.tsx`)
- Pass the standard `categories` (`QuoteCategoryRow[]`) to `PrintTextsCard`.
- Show the button only when a standard category with the same name exists (compare trimmed, case-insensitive) AND at least one of `category_ar`, `includes_en`, `includes_ar` differs from the standard's `name_ar`, `includes_en`, `includes_ar` (treat `null` and `""` as equal).

## 5. Labels (accessibility) — details card and totals card
- `DetailField` in `QuotationEditor.tsx`: tie each label to its input/textarea with `useId()` (`htmlFor` / `id`).
- `TotalsCard.tsx`: `aria-label` on the discount kind select (`quoteDiscount`), the discount value input (`quoteDiscount`) and the tax input (`quoteTax`).
- Line edit form in `LinesTable.tsx`: the Area input has a label tied by id like its neighbours (it has only a placeholder today).

## 6. `lib/i18n.ts` — new key
| key | English | Arabic |
|---|---|---|
| quoteAreaDiscountInvalid | Type a discount of 0 or more (a percent cannot be above 100). | اكتب خصمًا يساوي 0 أو أكثر (النسبة لا تتجاوز 100). |

## 7. Verify, then commit
1. `npm run lint`, `npm run typecheck`, `npm test`, `npm run build` (dev server stopped first). All pass.
2. Report files changed and the four results.
3. Commit: `fix(quotations): Stage 20d-2-FIX — area form errors in place, Arabic names, text direction, labels`. Do not push. Report the hash.

## Not in this task (noted, left as they are)
The catalogue dialog staying open after Add and not closing on Escape; Valid until and Notes editable on a sent quotation; the lines table scrolling sideways inside its card below about 1100 px; the standard Countertop sentence being just "Countertop" (Samer types the material per quotation); help text for the Arabic area name.
