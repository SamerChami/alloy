# Stage 20d-5 — "Project discount" as its own line

Written by Claude (chat), 27 Nov 2026. Model: Sonnet. Read `CLAUDE.MD` first. Surgical edits only; no database change.

## Why (Samer's decision, 27 Nov 2026)
Two discounts, two jobs: a discount typed on an AREA is a price adjustment on that room; the discount on the WHOLE quotation is a deal for taking the entire project. When one area is printed alone the paper must show them as two lines (today it merges them into one "Discount" figure nobody can trace), and the whole-quotation discount is called "Project discount" everywhere. The proportional share of the project discount per area stays as the database computes it.

## Step 0
1. **Port 3000 must be free**: `Get-NetTCPConnection -LocalPort 3000 -State Listen -ErrorAction SilentlyContinue` must return nothing. Otherwise STOP and ask Samer to stop the dev server.
2. `git status` must show ONLY: modified `lib/quotationPaper.ts` and `lib/quotationPaper.test.ts` (changed by Claude (chat)), untracked `tasks/STAGE-20d5-PROJECT-DISCOUNT-TASK.md`. Any `.pdf` or anything else: STOP and report.
3. `npm test`: all tests pass (12 in `lib/quotationPaper.test.ts`).

## Already changed by Claude (chat) — do NOT change
`lib/quotationPaper.ts`: `PaperTotals` now has
- `subtotal` — combined paper: the quotation subtotal (after area discounts); one area alone: that area's lines before any discount;
- `areaDiscount`, `areaDiscountPercent` — one area alone: the area's own discount (0 / null on the combined paper);
- `discount`, `discountPercent` — the project discount: all of it on the combined paper, this area's share on a single-area paper;
- `taxPct`, `tax`, `total` as before.
`subtotal − areaDiscount − discount + tax = total` always.

## A. `QuotationPaper.tsx` — totals block
Rows, in this order (each amount with `paperAmount`, discounts shown as `− …`, percent through the existing `percentText` helper):
1. Subtotal — `totals.subtotal`
2. Area discount — only when `totals.areaDiscount > 0`; label `paperAreaDiscount`, with `(N%)` when `areaDiscountPercent` is set
3. Project discount — only when `totals.discount > 0`; label `paperDiscount`, with `(N%)` when `discountPercent` is set
4. Sales tax `taxPct%` — `totals.tax`
5. the gold rule, then Total — `totals.total`
Nothing else in the sheet changes (the area rows inside the table on the combined paper keep their own "Area discount" / "After discount" rows). Fix any type error the new fields cause; do not compute money in the component.

## B. Labels (`lib/i18n.ts`)
- `paperDiscount`: English `Project discount`, Arabic `خصم المشروع`.
- `quoteDiscount` (the whole-quotation discount on the totals card of the quotation screen): English `Project discount`, Arabic `خصم المشروع`.
  First check every use of `quoteDiscount` (`grep`): it is also used as a label in the AREA settings form of the lines table (for the discount kind select). There it must NOT say "Project discount": add a new key `quoteDiscountKind` (English `Discount type`, Arabic `نوع الخصم`) and use it for that select instead (if `quoteDiscountType` already serves exactly this in the totals card, reuse `quoteDiscountType` for the area form too and add no new key).
- `quoteDiscountCapped` and any other text that mentions the whole-quotation discount: keep the wording consistent ("project discount") in both languages; report what you changed.
- Under the project discount inputs on the totals card (draft only) add one line of help, `text-xs text-slate`: key `quoteProjectDiscountHelp`, English `On top of the area discounts. When one area is printed alone it carries its share.`, Arabic `يُضاف إلى خصومات الأقسام. عند طباعة قسم واحد يُحمَّل نصيبه منه.`

## C. Verify, then commit
1. `npm run lint`, `npm run typecheck`, `npm test`, `npm run build`. All pass.
2. Report files changed, the four results, and anything not done exactly as written.
3. Commit everything (the two lib files and this task file included): `feat(quotations): Stage 20d-5 — project discount as its own line on the paper and in the app`. Do not push. Report the hash.
