# Stage 21f — Upstand or cladding per cabinet: app half

Model: Sonnet. Read `CLAUDE.MD` first. Surgical edits only; no database change by you.
The database half (21e, migration `20261127230000_countertop_wall_finish.sql`) must already be applied by Samer (task `STAGE-21e-WALL-FINISH-DB-TASK.md`, Step 1). Read that migration's header comment before starting.

## Step 0
1. **Port 3000 must be free**: `Get-NetTCPConnection -LocalPort 3000 -State Listen -ErrorAction SilentlyContinue` must return nothing. Otherwise STOP and ask Samer to stop the dev server.
2. `git status` must show as new ONLY: `supabase/migrations/20261127230000_countertop_wall_finish.sql`, `supabase/tests/21e_wall_finish_checks.sql`, `tasks/STAGE-21e-WALL-FINISH-DB-TASK.md`, `tasks/STAGE-21f-WALL-FINISH-SCREENS-TASK.md`. Anything else (also any `.pdf`): stop and report.
3. Ask Samer (one line) to confirm the 21e migration is applied and W2–W5 gave their wanted lines, unless his prompt already says so. If it is not applied: STOP.

## What the database does now (use it; compute nothing)
- `quotation_items.wall_finish`: `"none" | "upstand" | "cladding"` (default `none`). The app may change it on a DRAFT line that is not a countertop line. Remember: never include countertop lines (`price_source = 'countertop'`) in an update.
- `quotation_countertops.upstand_height_mm`, `.cladding_height_mm`: the app may update them on a draft (1–3000).
- `quotation_countertop_parts.auto` (boolean, read-only for the app): the worked-out parts — the work surface, and at most one `upstand` and one `cladding` per countertop. For the two wall parts the database fills `length_mm` (total width of the marked cabinets) and `width_mm` (the height); the app can change only their labels and order, and cannot remove them (the database refuses). Typed parts (`auto = false`) work as before.

## A. Types and loading
- `lib/quotations.ts`: `QuotationItemRow` gets `wall_finish: "none" | "upstand" | "cladding"`; add it to `QUOTATION_ITEM_COLUMNS`. Export `export type WallFinish = "none" | "upstand" | "cladding";`. Fix fixtures.
- `lib/countertops.ts` (this once you MAY edit it, only as follows): add `upstand_height_mm: number; cladding_height_mm: number;` to `QuotationCountertopRow` and to `QUOTATION_COUNTERTOP_COLUMNS`; add `auto: boolean;` to `QuotationCountertopPartRow` and to `QUOTATION_COUNTERTOP_PART_COLUMNS`. Change nothing else there. Fix the fixture in `lib/quotationPaper.test.ts` that typecheck then complains about (add the three fields; no expectation changes).

## B. `LinesTable.tsx` — the wall behind each cabinet
- For every line that is not a countertop line, in a draft: a small `<select>` (`aria-label` = `wallFinish`, class `input py-0.5 px-1 text-xs w-auto`) with the options `wallFinish_none`, `wallFinish_upstand`, `wallFinish_cladding`, placed UNDER the description (after the item number / notes line, before any warning), saved at once on change: `onUpdate(l.id, { wall_finish: value })`. Do not put it in the actions column (it is full).
- Not a draft: when the finish is not `none`, a small `text-xs text-slate` tag under the code with the finish's name (next to the "Countertop" tag when both apply).
- A line marked upstand or cladding with no width: the same red warning style as the no-size countertop warning, text `wallFinishNoWidth`.
- The line edit form (pencil) also gets the select (next to the "takes a countertop" checkbox), saved with the form.
- `ManualLineForm.tsx`: the same select (default `none`); send `wall_finish`.

## C. `CountertopsCard.tsx`
1. In an area's countertop block, next to the front overhang: two number inputs `countertopUpstandHeight` and `countertopCladdingHeight` (mm, `min 1`, `max 3000`, `step 1`, `dir="ltr"`), saved on blur when changed (`updateCountertop(id, { upstand_height_mm })` / `{ cladding_height_mm }`). Not a draft: text. (Both keys exist from 21b.)
2. Parts table: a part with `auto === true` and kind `upstand` or `cladding` is a worked-out row like the work surface: Length and Width / height shown as TEXT (`Number(length_mm)` and `Number(width_mm)`), Qty `—`, labels still editable, NO remove button; under its label a `text-xs text-slate` line `wallFinishFromCabinets` with the number of the area's non-countertop lines marked with that finish (width known). The work surface (`kind === "top"`) is unchanged. Typed parts (`auto === false`) are unchanged — including typed upstand / cladding ones.
3. "Add part" select: keep `upstand` and `cladding` in it (a typed stretch with no cabinet under it), but show them as `wallFinishExtra_upstand` / `wallFinishExtra_cladding`, and keep their prefills as they are EXCEPT the length: prefill length = `null` (not the run any more — the cabinets' run is now covered by the worked-out part).
4. When the area has a countertop but no line is marked with a finish, show one `text-xs text-slate` hint under the parts table: `wallFinishHint`.
5. When an area has lines marked with a finish but NO countertop yet: in that area's "choose a material" row add a `text-xs text-slate` note `wallFinishNeedsCountertop` (the marks are only charged once the area has a countertop).

## D. `SketchUpImportDialog.tsx`
The "replace this area's lines" note: when at least one line that will be removed has `has_countertop` or a `wall_finish` other than `none`, add a second `text-rust text-xs` line `quoteImportReplaceMarks`.

## E. `lib/i18n.ts` — new keys (English / Arabic)
| key | English | Arabic |
|---|---|---|
| wallFinish | Wall behind it | الجدار خلفها |
| wallFinish_none | No wall finish | بلا تكسية |
| wallFinish_upstand | Upstand | وزرة جدارية |
| wallFinish_cladding | Full cladding | تكسية كاملة |
| wallFinishNoWidth | Marked for a wall finish but has no width: not counted. | مُعلَّمة لتكسية الجدار لكن بلا عرض: غير محتسبة. |
| wallFinishFromCabinets | From the cabinets marked for it: | من الخزائن المُعلَّمة لها: |
| wallFinishExtra_upstand | Extra upstand (no cabinet under it) | وزرة إضافية (بلا خزانة تحتها) |
| wallFinishExtra_cladding | Extra cladding (no cabinet under it) | تكسية إضافية (بلا خزانة تحتها) |
| wallFinishHint | To add an upstand or full cladding, choose it on each cabinet in the lines table: its length follows the cabinets. | لإضافة وزرة أو تكسية كاملة اخترها على كل خزانة في جدول البنود: طولها يتبع الخزائن. |
| wallFinishNeedsCountertop | Some cabinets here are marked for an upstand or cladding. They are charged once the area has a countertop. | بعض الخزائن هنا مُعلَّمة لوزرة أو تكسية. تُحتسب عند إضافة سطح عمل للقسم. |
| quoteImportReplaceMarks | The replaced cabinets' countertop and wall-finish marks are lost; mark the new ones again. | ستُفقد علامات سطح العمل وتكسية الجدار للخزائن المستبدلة؛ علِّم الخزائن الجديدة من جديد. |

## F. Verify, then commit
1. `npm run lint`, `npm run typecheck`, `npm test`, `npm run build`. All pass.
2. Report files changed, the four results, and anything not done exactly as written.
3. Commit everything (the migration, the check file, both task files and the app changes): `feat(countertops): Stage 21e/21f — upstand or cladding per cabinet`. Do not push. Report the hash.

## Not in this task
Carrying wall-finish marks through an import. A default wall finish on a model. Reordering parts.
