# Stage 21b — Countertop materials library and the "takes a countertop" switch (app)

Model: Sonnet. Read `CLAUDE.MD` first. Surgical edits only; no database change.
Design: Project doc `claude/13-design-21-countertops.md`. The database half (21a, migration `20261127210000_countertops.sql`) is applied to the live database; read that migration's header comment before starting.

## Step 0
1. **Port 3000 must be free**: `Get-NetTCPConnection -LocalPort 3000 -State Listen -ErrorAction SilentlyContinue` must return nothing. Otherwise STOP and ask Samer to stop the dev server.
2. `git status` must show as new ONLY: `lib/countertops.ts`, `lib/countertops.test.ts`, `tasks/STAGE-21b-COUNTERTOP-LIBRARY-TASK.md` (and, if Stage 21a Step 2 has not been done yet: the 21a migration, `supabase/tests/21a_countertop_checks.sql`, `tasks/STAGE-21a-COUNTERTOPS-DB-TASK.md` — then do that task's Step 2 first, as its own commit). Anything else: stop and report.
3. `npm test`: the 7 new tests in `lib/countertops.test.ts` must pass.

## Already written by Claude (chat) — do NOT change
`lib/countertops.ts`: types `CountertopMaterialRow`, `CountertopSettings`, `CountertopPriceUnit` (and the quotation types used in the next stage); column lists `COUNTERTOP_MATERIAL_COLUMNS`, `COUNTERTOP_SETTINGS_COLUMNS`; `countertopPerMetre(amount, unit, lengthMm, widthMm, depthMm)` (preview mirror of the database function `countertop_per_metre`).

## What the database has (use it; never compute or store money in the app beyond the preview)
- Table `countertop_materials` (office only): `name_en`, `name_ar`, `supplier_id`, `length_mm`, `width_mm`, `thickness_mm`, `price_unit` (`lm` | `m2` | `sheet`), `cost_jod` and `price_jod` (both per `price_unit`), `cutout_cost_jod`, `cutout_price_jod`, `notes`, `is_active`. A `sheet`-priced material needs length and width (the database refuses otherwise). A material used on a quotation cannot be deleted (the database refuses): deactivate it instead.
- `pricing_settings` (single row, `id = true`): `countertop_overhang_mm`, `countertop_depth_mm`, `countertop_cladding_height_mm`, `countertop_upstand_height_mm`.
- `products.takes_countertop` (boolean, default false): the model takes a countertop when quoted. Read it only on office paths (the `products` table); do NOT add it to `products_basic` queries.

## A. Countertop materials on the Components page
New file `app/(app)/components/CountertopMaterialsCard.tsx`, shown on the Components page right under the banding-types card, same collapsible pattern (`btn-ghost` button with an icon — use `Square` or `LayoutPanelTop` from lucide — and the key `countertopMaterials`; the card opens below it, `card p-4 mt-2`, max width `max-w-5xl`).
`page.tsx` of Components: also load `countertop_materials` (`COUNTERTOP_MATERIAL_COLUMNS`, order `name_en`; ALL of them, active or not), the four settings (`COUNTERTOP_SETTINGS_COLUMNS` from `pricing_settings`, `.single()`), and suppliers (`id, name` — check the real column name in the suppliers table/page first) for the picker. Pass them through `ComponentsShell` to the card.

Inside the card:
1. **A table of materials** (wrap it in `overflow-x-auto`): Name (Arabic name under it in `text-slate`, `dir="rtl"`) · Size `L × W × Th` in mm (`dir="ltr"`, `—` when unknown) · Priced per (`countertopUnitLm` / `countertopUnitM2` / `countertopUnitSheet`) · Cost · Retail price (both `jod()`) · **Per metre** = `countertopPerMetre(price_jod, …, settings depth)` shown with `jod()` (or `—` when null) and, under it in `text-xs text-slate`, the cost per metre · Cut-out (`jod(cutout_price_jod)`, `—` when 0) · Active (yes / no) · an Edit button (`Pencil` icon, `aria-label`). Inactive rows at 60 % opacity.
2. **An edit / add form** (one at a time: opened by a row's Edit button or by an "Add a material" button; a sub-card below the table, grid `grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3`):
   Name (English, required) · Name (Arabic, `dir="rtl"`) · Supplier (select, optional) · Priced per (select of the three units) · Length mm · Width mm · Thickness mm · Cost (per the chosen unit) · Retail price (per the chosen unit) · Cut-out cost · Cut-out price · Notes (span 2) · Active (checkbox; only when editing).
   - Under the price fields, a live line `countertopPerMetrePreview`: "= {price} per linear metre (cost {cost})" from `countertopPerMetre`, in `text-xs text-slate`; when it is null (sheet with no size) show `countertopSheetNeedsSize` in `text-rust`.
   - Validation before saving: name not empty; numbers ≥ 0; sizes > 0 when typed; a sheet-priced material needs length and width. Empty size fields are saved as `null`.
   - Save: `insert` or `update` on `countertop_materials` (send only the columns above), show the database's message on error, then `router.refresh()` and close the form. Cancel closes it. Labels tied to inputs with `useId()`. Number inputs `dir="ltr"`, money `step="0.001"`, sizes `step="1"`.
   - No delete button (deactivate with the Active checkbox).
3. **Countertop settings** at the bottom of the card, above a help line: four number inputs with labels — `countertopOverhang` (mm), `countertopDepth` (mm), `countertopCladdingHeight` (mm), `countertopUpstandHeight` (mm) — and a Save button that updates `pricing_settings` (`.eq("id", true)`) with only those four columns. Validation: overhang 0–500, depth 100–2000, heights > 0. Help text `countertopSettingsHelp`. Only the admin role may change `pricing_settings`? Check the existing `PricingSettingsCard` and the policy: follow whatever it does (if the database refuses, show its message).

## B. "Takes a countertop" on models and components
- `ProductForm.tsx` (models) and `ComponentForm.tsx` (components — fillers and appliance gaps are drawn as items): add a checkbox `takesCountertop` with a one-line help `takesCountertopHelp` (`text-xs text-slate`), near the size fields. Add `takes_countertop` to the form state, the insert / update payloads, the TypeScript types (`Product` in `products/types.ts`, `Component` in `components/types.ts`) and the `select(...)` column lists of the OFFICE queries that feed these forms (Products page office branch, Components page). Do not touch the `products_basic` branch.
- `ProductsShell.tsx` and `ComponentsShell.tsx` lists (office view only): show a small tag `takesCountertopTag` (`text-xs`, the same style as other small tags in those lists) on items that take a top.
- Quick switch in the Products list (office view): a filter chip or checkbox "takes a countertop" is NOT needed; but each office row gets a small toggle button (icon `LayoutPanelTop`, `aria-pressed`, `aria-label`/`title` = `takesCountertop`) that updates `takes_countertop` for that model at once (`update({ takes_countertop: !current }).eq("id", id)`, then `router.refresh()`), so Samer can switch many models on without opening each form. If the list's row layout makes this awkward, put the toggle in the row's actions area; report where it went.

## C. `lib/i18n.ts` — new keys (English / Arabic)
| key | English | Arabic |
|---|---|---|
| countertopMaterials | Countertop materials | مواد أسطح العمل |
| countertopAddMaterial | Add a material | إضافة مادة |
| countertopEditMaterial | Edit material | تعديل المادة |
| countertopNameEn | Name (English) | الاسم (بالإنجليزية) |
| countertopNameAr | Name (Arabic) | الاسم (بالعربية) |
| countertopSize | Size L × W × Th (mm) | المقاس طول × عرض × سماكة (ملم) |
| countertopLength | Length (mm) | الطول (ملم) |
| countertopWidth | Width (mm) | العرض (ملم) |
| countertopThickness | Thickness (mm) | السماكة (ملم) |
| countertopPricedPer | Priced per | التسعير حسب |
| countertopUnitLm | Linear metre | المتر الطولي |
| countertopUnitM2 | Square metre | المتر المربع |
| countertopUnitSheet | Sheet | اللوح |
| countertopCost | Cost | التكلفة |
| countertopRetail | Retail price | سعر البيع |
| countertopPerMetre | Per linear metre | للمتر الطولي |
| countertopPerMetrePreview | = {price} per linear metre (cost {cost}) | = {price} للمتر الطولي (التكلفة {cost}) |
| countertopSheetNeedsSize | A sheet-priced material needs its length and width. | المادة المسعّرة باللوح تحتاج إلى الطول والعرض. |
| countertopCutoutCost | Cut-out cost | تكلفة الفتحة |
| countertopCutoutPrice | Cut-out price | سعر الفتحة |
| countertopCutout | Cut-out | الفتحة |
| countertopOverhang | Front overhang (mm) | بروز الواجهة (ملم) |
| countertopDepth | Depth of one linear metre (mm) | عمق المتر الطولي (ملم) |
| countertopCladdingHeight | Wall cladding height (mm) | ارتفاع تكسية الجدار (ملم) |
| countertopUpstandHeight | Upstand height (mm) | ارتفاع الوزرة الجدارية (ملم) |
| countertopSettingsHelp | A linear metre is the area divided by this depth. New countertops start with this overhang; existing quotations keep theirs. | المتر الطولي هو المساحة مقسومة على هذا العمق. تبدأ الأسطح الجديدة بهذا البروز، وتحتفظ العروض الحالية بقيمها. |
| takesCountertop | Takes a countertop | يُركَّب عليه سطح عمل |
| takesCountertopHelp | When quoted, its width counts toward the area's work surface. Can be changed on each quotation. | عند التسعير يُحتسب عرضه ضمن سطح العمل للقسم. يمكن تغييره في كل عرض. |
| takesCountertopTag | Countertop | سطح عمل |
Reuse existing keys where one already says the same thing (`name`, `supplier`, `notes`, `active`, `save`, `cancel`, `add`): check before adding duplicates. `{price}` / `{cost}`: plain `.replace(...)`.

## D. Verify, then commit
1. `npm run lint`, `npm run typecheck`, `npm test`, `npm run build`. All pass.
2. Report files changed, the four results, where the list toggle went, and anything not done exactly as written.
3. Commit (lib files and this task file included): `feat(countertops): Stage 21b — materials library and the "takes a countertop" switch`. Do not push. Report the hash.

## Not in this task
The countertop block on the quotation screen (21c); the paper (21d); asking "takes a countertop?" during a SketchUp model import (new models start switched off).
