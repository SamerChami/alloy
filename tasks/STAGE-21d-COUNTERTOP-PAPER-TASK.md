# Stage 21d — Countertop parts on the paper, and the tester's findings on the countertop screens

Model: Sonnet. Read `CLAUDE.MD` first. Surgical edits only; no database change.
Design: Project docs `claude/13-design-21-countertops.md` and `claude/14-status-stage-21a.md`. Tester run on `4673eb6` (27 Nov 2026): every figure correct, nothing editable that should be locked; the points below are what it found.

## Step 0
1. **Port 3000 must be free**: `Get-NetTCPConnection -LocalPort 3000 -State Listen -ErrorAction SilentlyContinue` must return nothing. Otherwise STOP and ask Samer to stop the dev server.
2. `git status` must show ONLY: modified `lib/quotationPaper.ts` and `lib/quotationPaper.test.ts` (changed by Claude (chat)), untracked `tasks/STAGE-21d-COUNTERTOP-PAPER-TASK.md`. Any `.pdf` or anything else: stop and report.
3. `npm test`: all tests pass (14 in `lib/quotationPaper.test.ts`).

## Already changed by Claude (chat) — do NOT change
`lib/quotationPaper.ts`:
- `buildPaper(q, areas, categoryRows, areaTotals, area, countertops = [])` — new last argument: the quotation's countertops with their parts (`PaperCountertopInput[]` = `QuotationCountertopRow & { parts: QuotationCountertopPartRow[] }`).
- Every `PaperRow` now has `countertop: PaperCountertop | null`. It is set on the row of category `Countertop` (`COUNTERTOP_CATEGORY`) of an area that has a countertop with charged parts: `{ material, materialAr, parts: [{ label, labelAr, metres | null, pieces | null, amount }] }` (`metres` for normal parts, `pieces` for cut-outs).

## A. The paper (`app/(print)/quotations/[id]/print/page.tsx`, `QuotationPaper.tsx`)
1. `page.tsx`: also load the quotation's countertops with their parts — same query as the quotation page: `quotation_countertops` with `QUOTATION_COUNTERTOP_COLUMNS + ", parts:quotation_countertop_parts(" + QUOTATION_COUNTERTOP_PART_COLUMNS + ")"` — and pass them as the sixth argument of `buildPaper`.
2. `QuotationPaper.tsx`, table rows. For a row with `row.countertop`:
   - The category row itself (unchanged cells): Item = the category name; **Includes = the material name instead of the includes text** (`material`; Arabic sheet `materialAr`; both-language sheet: English at the start and the Arabic at the end only when it differs — same rule as the other bilingual cells); Amount = `row.amount`, and on this row only in `font-semibold`.
   - Then one sub-row per `row.countertop.parts` entry, in the same table, no top border between them (a 1 px border only under the last one, like other rows), smaller vertical padding (2 px), text colour `#6b6a6c`:
     - Item cell: empty.
     - Includes cell: the part label, then ` · ` and the quantity: `metres` as `paperAmount`-style number with 2 decimals followed by `m` (English) / `م` (Arabic) — add a helper `paperMetres(v)` in the component file (2 decimals, `en-US`) or format inline; for cut-outs the pieces as a plain number followed by `×` before it is not needed — just `· 2`. The number part wrapped `dir="ltr"` with `[unicode-bidi:isolate]`. Both-language sheet: English label and quantity at the start, Arabic label at the end only when it differs.
     - Amount cell: `paperAmount(part.amount)`, normal weight, same grey.
   - A row whose `countertop` is null prints exactly as today.
3. Nothing else on the sheet changes. No money is computed in the component (the sub-row amounts and the row amount both come from `buildPaper`).
4. Height: the sub-rows add lines. Do not change page margins or fonts; the sheet may flow to a second page.

## B. Fixes on the countertop screens (tester findings)
1. `CountertopsCard.tsx` — **"Cabinets counted" is wrong when a cabinet is ignored.** It must count only the lines that take a top AND have both width and depth (the ones `workSurface(...)` actually uses); the ignored ones are reported separately, as now.
2. `CountertopsCard.tsx` — **material change note.** Under `countertopChangeMaterialConfirm`, when the new material's `cutout_price_jod` is 0 and the countertop has a cut-out part, add a second line `countertopChangeMaterialCutouts` in `text-rust`.
3. `CountertopsCard.tsx` — **work surface at zero.** When the `top` part's metres are 0, show under its label, in `text-xs text-slate`, `countertopNoCabinets`.
4. `CountertopsCard.tsx` — after a part is added, reset the "Add part" select to its placeholder (add a placeholder option `countertopChoosePart` if there is none; the button is disabled until a kind is chosen).
5. `CountertopsCard.tsx` — the two-step confirm of "Remove countertop" uses the wording of the generic `confirm` key (not "Confirm delete").
6. `LinesTable.tsx` — **sideways overflow.** With countertop lines the table is 878 px in an 866 px wrapper at a ~1243 px window (the Total column's "JD" is clipped); before the countertop was added it fitted. Find what widens it (most likely a read-only countertop cell whose text does not shrink like the inputs did: the qty "2.75 m" or the unit price text with `whitespace-nowrap`, or the new third button in the actions cell) and make the countertop rows no wider than the editable rows. Do not change the editable rows' inputs or the 20b-FIX measurements. Report what it was.
7. `LinesTable.tsx` — **line edit form:** add a checkbox `takesCountertop` to the edit form of non-countertop lines (next to the Category field or under the size group), saved with the form (`has_countertop`).
8. `CountertopMaterialsCard.tsx`:
   - a validation message must show once (not as a live hint AND an error), and must clear as soon as the field is corrected;
   - Length / Width / Thickness stay visible for every unit (they describe the slab), but when the unit is "Linear metre" add `text-xs text-slate` under the size fields: `countertopSizeOptional`.
9. Arabic direction: in the materials form's live line (`countertopPerMetrePreview`) and in the card's "Cabinets run: 2750 mm" hint, wrap each number-with-unit in `<span dir="ltr" className="[unicode-bidi:isolate]">` so the Arabic sentence reads in order.

## C. `lib/i18n.ts` — new keys (English / Arabic)
| key | English | Arabic |
|---|---|---|
| countertopChangeMaterialCutouts | This material has no cut-out price: the cut-outs will be charged at 0 until you type a price. | هذه المادة بلا سعر للفتحات: ستُحتسب الفتحات بصفر إلى أن تكتب سعرًا. |
| countertopNoCabinets | No cabinet in this area takes a countertop. | لا توجد خزانة في هذا القسم يُركَّب عليها سطح عمل. |
| countertopChoosePart | Choose a part… | اختر جزءًا… |
| countertopSizeOptional | The slab size is for reference; it is not used when the price is per linear metre. | مقاس اللوح للمرجع فقط، ولا يُستخدم عندما يكون السعر للمتر الطولي. |
| paperMetreUnit | m | م |

## D. Verify, then commit
1. `npm run lint`, `npm run typecheck`, `npm test`, `npm run build`. All pass.
2. Report files changed, the four results, what caused the lines-table overflow, and anything not done exactly as written.
3. Commit (the two lib files and this task file included): `feat(countertops): Stage 21d — countertop parts on the paper; fixes from the tester run`. Do not push. Report the hash.

## Not in this task
Upstand / cladding / plinth lengths following the cabinet run automatically (a database rule; Samer to decide). Reordering parts. The rebrand.
