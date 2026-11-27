# Stage 21c — The countertop on the quotation screen (app)

Model: Sonnet. Read `CLAUDE.MD` first. Surgical edits only; no database change.
Design: Project docs `claude/13-design-21-countertops.md` and `claude/14-status-stage-21a.md`. The database (21a) is live; the library screens (21b) are committed as `f7128c0`. Read the header comment of `supabase/migrations/20261127210000_countertops.sql` before starting.

## Step 0
1. **Port 3000 must be free**: `Get-NetTCPConnection -LocalPort 3000 -State Listen -ErrorAction SilentlyContinue` must return nothing. Otherwise STOP and ask Samer to stop the dev server.
2. `git status` must show as new ONLY `tasks/STAGE-21c-COUNTERTOP-QUOTATION-TASK.md`. Anything else: stop and report.

## Fix first (from 21b)
`app/(app)/components/page.tsx`: the fallback used when the settings row cannot be read is overhang 50 / depth 600 / cladding 600 / upstand 100. Those are not ALLOY's values, and saving the card would write them. Change the fallback to the database defaults — overhang 20, depth 600, cladding 570, upstand 60 — and, when the row could not be read, do not render the settings inputs at all (show nothing for that section).

## What the database does (use it; never compute or store countertop money in the app)
- `quotation_items.has_countertop` (boolean): the cabinet counts toward its area's work surface. The app may change it on a DRAFT line. Lines with `price_source = 'countertop'` are written by the database: the app must NEVER update them (the database refuses, and refuses the WHOLE statement if a bulk update touches one). Deleting one is pointless (it is made again).
- `quotation_countertops` (one per quotation + area): `material_id`, `material_name_en/_ar`, `list_price_per_m_jod`, `price_per_m_jod` (charged), `cost_per_m_jod`, `list_cutout_price_jod`, `cutout_price_jod` (charged), `cutout_cost_jod`, `overhang_mm`, `depth_mm`, `run_mm` (total width of the cabinets that take a top). The app may UPDATE only `overhang_mm`, `price_per_m_jod`, `cutout_price_jod`, and may DELETE the row (removes the countertop and its lines). It cannot INSERT.
- Create a countertop, or change its material (prices are taken again from the library): `supabase.rpc("quotation_set_countertop", { p_quotation_id, p_area, p_material_id })` (`p_area: ""` for the area with no name). Refused when the area has no lines other than countertop lines, when the material is deactivated, or when the quotation is not a draft.
- `quotation_countertop_parts`: `kind` (`top` | `upstand` | `cladding` | `waterfall` | `plinth` | `table` | `other` | `cutout`), `label_en`, `label_ar` (the database fills standard names when blank), `length_mm`, `width_mm`, `qty`, `sort_order`; read-only for the app: `metres`, `amount_jod`, `item_id`. The app may INSERT (any kind except `top`), UPDATE (`label_en`, `label_ar`, `length_mm`, `width_mm`, `qty`, `sort_order`) and DELETE (any kind except `top`). A `cutout` part uses only `qty` (pieces).
- Everything is recalculated by the database on every such write; a countertop disappears with its area when the area's last other line goes. Draft only; a sent quotation is frozen.
- Types and column lists are in `lib/countertops.ts` (`QuotationCountertopRow`, `QuotationCountertopPartRow`, `CountertopMaterialRow`, `CountertopSettings`, `COUNTERTOP_TYPED_KINDS`, the `*_COLUMNS` constants, `workSurface`). Do not change that file.

## Rules (unchanged)
- After every write reload from the database (`reload()` in `QuotationEditor`); show the database's own message when it refuses.
- Every visible text through `t(...)`, English and Arabic in `lib/i18n.ts`. RTL-safe classes.
- Do not change the lines table's column widths, sticky actions column or edit-form measurements.

## A. `lib/quotations.ts`
- `PriceSource`: add `"countertop"`. `QuotationItemRow`: add `has_countertop: boolean`; add it to `QUOTATION_ITEM_COLUMNS`. Fix test fixtures. 

## B. Loading (`[id]/page.tsx`, `QuotationEditor.tsx`)
- Load for this quotation: `quotation_countertops` with its parts in one query — `.select(QUOTATION_COUNTERTOP_COLUMNS + ", parts:quotation_countertop_parts(" + QUOTATION_COUNTERTOP_PART_COLUMNS + ")")` — plus, only for a draft, the ACTIVE `countertop_materials` (`COUNTERTOP_MATERIAL_COLUMNS`, order `name_en`) and the four countertop settings from `pricing_settings`.
- `QuotationEditor`: keep the countertops (with parts) in state; `reload()` reads them again in the same `Promise.all`. Write helpers through `write(...)`: `setCountertop(area, materialId)` (rpc), `updateCountertop(id, patch)`, `removeCountertop(id)`, `addCountertopPart(countertopId, row)`, `updateCountertopPart(id, patch)`, `removeCountertopPart(id)`, and for lines `updateLine` already exists.
- `nextSort` (used for a new typed line) must ignore lines with `price_source === "countertop"`.

## C. `LinesTable.tsx`
1. **Countertop lines** (`price_source === "countertop"`) are read-only rows, in a draft too: no Qty / Unit price inputs (show `Number(l.qty)` followed by ` m` — except when the line's part is a cut-out: plain number — and `jod(l.unit_price_jod)` as text), no pencil, no trash; under the description a small `text-xs text-slate` tag `countertopFromBlock`. To know a cut-out line: its id equals the `item_id` of a part with `kind === "cutout"` (pass a `Set<string>` of those ids, or a map, from the editor).
2. **Every other line**, in a draft: in the actions cell, before the pencil, a small toggle button (icon `LayoutPanelTop`, size 15, `aria-pressed={l.has_countertop}`, `aria-label` / `title` = `takesCountertop`; when on, the icon is `text-brassdk`, when off `text-slate/50`) that calls `onUpdate(l.id, { has_countertop: !l.has_countertop })`. The actions column is 112 px wide and now holds three buttons: use `p-1` on the three and `gap-0.5`, and confirm they fit without wrapping (if they cannot, put the toggle under the description instead, as a small labelled checkbox, and say so in the report).
   Not a draft: when `has_countertop`, a small `text-xs text-slate` tag `takesCountertopTag` under the code.
3. A line with `has_countertop` but no width or no depth: under the description, `text-xs text-rust` with an `AlertTriangle` icon and `countertopNoSize` (it is ignored by the work surface).

## D. New file `app/(app)/quotations/[id]/CountertopsCard.tsx`
A `card p-5` between the lines card and the "Printed on the quotation" card. Title `countertops` (section-title style of the other cards), one help line `countertopsHelp`.
Props: `groups` (the `groupByAreaCategory` result, for the area order and names), `areas`, `lines`, `countertops` (with `parts`), `materials`, `settings` (may be null), `draft`, `busy`, and the write helpers from B.
One block per area that has at least one line with `price_source !== "countertop"`, in the areas' order. Block heading: the area name (`quoteNoSection` for the no-name area; in the Arabic app language the area's Arabic name when it has one, like the lines table).

**Area without a countertop** (draft only; nothing shown when not a draft): one row — a material `<select>` (placeholder option `countertopChooseMaterial`; each option shows the name and, in brackets, its price per metre from `countertopPerMetre(m.price_jod, m.price_unit, m.length_mm, m.width_mm, settings depth)` with `jod()`), and a primary button `countertopAdd` (disabled until a material is chosen) → `setCountertop(area, materialId)`. When there are no active materials: the text `countertopNoMaterials` with a link to `/components`.

**Area with a countertop:**
1. Top row (wraps): 
   - Material: in a draft a `<select>` of the active materials, current one selected (if the current material is no longer active, add it as a disabled-looking extra option so the select still shows it); changing it calls `setCountertop(area, newId)` after a confirm step in the page (not `window.confirm`): show an inline note `countertopChangeMaterialConfirm` with Confirm / Cancel buttons, because the prices are taken again from the library. Not a draft: the material name as text (Arabic name in the Arabic app language when present).
   - Price per metre: in a draft a number input (`step="0.001"`, `min="0"`, `dir="ltr"`), saved on blur when changed (`updateCountertop(id, { price_per_m_jod })`); when it differs from `list_price_per_m_jod` show `quoteListPrice: jod(list)` under it in `text-xs text-slate`. Not a draft: `jod(...)` text.
   - Front overhang (mm): number input (`min 0`, `max 500`, `step 1`), saved on blur. Not a draft: text.
   - Read-only facts in `text-xs text-slate`: `countertopRun` = `Number(run_mm)` mm, and `countertopCabinets` = how many of the area's lines have `has_countertop` (non-countertop lines); when `workSurface(...)` reports `ignored > 0`, a `text-rust` line `countertopIgnored` with that number.
2. Parts table (`overflow-x-auto`, `text-sm`): columns Part · Length (mm) · Width / height (mm) · Qty · Metres · Amount · (actions). Rows in `sort_order`, then id.
   - The `top` part: label editable (EN and AR inputs, see below), Length shows `run_mm` as text, Width shows `depth + overhang` as text is NOT right for mixed depths — show `—`; Qty `—`; Metres `Number(metres)` + ` m`; Amount `jod(amount_jod)`; no remove button.
   - Typed parts: in a draft, inputs for English label, Arabic label (`dir="rtl"`), Length, Width, Qty (`step="0.01"`, `min="0"`), each saved on blur when changed (one `updateCountertopPart(id, patch)` per field; empty size → `null`; reject negatives without writing). Metres and Amount as text. A trash button with the same two-step confirm pattern as the lines table (check / X).
   - `cutout` parts: Length and Width show `—` (not inputs); Qty = pieces; Metres `—`; Amount text. When at least one cut-out part exists, show under the table (draft: number input saved on blur → `updateCountertop(id, { cutout_price_jod })`; else text) the field `countertopCutoutPrice`, with the list price hint when it differs from `list_cutout_price_jod`.
   - Not a draft: every field as plain text.
3. Add a part (draft): a `<select>` of `COUNTERTOP_TYPED_KINDS` (labels `countertopKind_upstand`, `_cladding`, `_waterfall`, `_plinth`, `_table`, `_other`, `_cutout`) and a button `countertopAddPart`. The new row is inserted with these prefills, `sort_order` = highest existing + 1:
   - `upstand`: length = `run_mm`, width = settings upstand height (60 when settings are null)
   - `cladding`: length = `run_mm`, width = settings cladding height (570 when null)
   - `waterfall`: length = `null`, width = the countertop's `depth_mm`, qty 1
   - `plinth`: length = `run_mm`, width = `null`
   - `table`, `other`: length and width `null`
   - `cutout`: qty 1
   Leave `label_en` / `label_ar` out of the insert (the database fills the standard names).
4. Footer of the block: `countertopTotal` = the sum of the parts' `amount_jod` as the database gave them (display only), in `font-semibold tabular-nums`; and, in a draft, a ghost button `countertopRemove` (text-rust) with an inline two-step confirm → `removeCountertop(id)`.
Every input has a label (visible, or `aria-label`), money and numbers `dir="ltr"` and `tabular-nums`. In the Arabic app language show the Arabic part label first in read-only text.

## E. Adding lines
- `ManualLineForm.tsx`: a checkbox `takesCountertop` (default off) under the size fields; send `has_countertop`. 
- `CataloguePicker.tsx` and `SketchUpImportDialog.tsx`: no change (the database copies the model's switch).

## F. `lib/i18n.ts` — new keys (English / Arabic)
| key | English | Arabic |
|---|---|---|
| countertops | Countertops | أسطح العمل |
| countertopsHelp | Pick a material per area. The work surface is worked out from the cabinets switched to "takes a countertop"; add the other parts yourself. | اختر مادة لكل قسم. يُحتسب سطح العمل من الخزائن المفعّل عليها «يُركَّب عليه سطح عمل»، وأضف الأجزاء الأخرى بنفسك. |
| countertopChooseMaterial | Choose a material… | اختر مادة… |
| countertopAdd | Add countertop | إضافة سطح عمل |
| countertopNoMaterials | No countertop materials yet. Add them on the Components page. | لا توجد مواد لأسطح العمل بعد. أضفها من صفحة المكوّنات. |
| countertopMaterial | Material | المادة |
| countertopChangeMaterialConfirm | Changing the material takes its prices again from the library. | تغيير المادة يأخذ أسعارها من جديد من المكتبة. |
| countertopPricePerMetre | Price per metre | سعر المتر |
| countertopRun | Cabinets run | طول الخزائن |
| countertopCabinets | Cabinets counted | الخزائن المحتسبة |
| countertopIgnored | Cabinets ignored (no width or depth) | خزائن غير محتسبة (بلا عرض أو عمق) |
| countertopNoSize | Takes a countertop but has no width or depth: not counted. | يُركَّب عليه سطح عمل لكن بلا عرض أو عمق: غير محتسب. |
| countertopFromBlock | From the area's countertop | من سطح العمل للقسم |
| countertopPart | Part | الجزء |
| countertopPartLength | Length (mm) | الطول (ملم) |
| countertopPartWidth | Width / height (mm) | العرض / الارتفاع (ملم) |
| countertopMetres | Metres | الأمتار |
| countertopAmount | Amount | المبلغ |
| countertopAddPart | Add part | إضافة جزء |
| countertopKind_upstand | Upstand | وزرة جدارية |
| countertopKind_cladding | Wall cladding | تكسية الجدار |
| countertopKind_waterfall | Waterfall side | جانب شلالي |
| countertopKind_plinth | Plinth | وزرة سفلية |
| countertopKind_table | Table top | سطح طاولة |
| countertopKind_other | Other | أخرى |
| countertopKind_cutout | Cut-outs | فتحات |
| countertopTotal | Countertop total | مجموع سطح العمل |
| countertopRemove | Remove countertop | إزالة سطح العمل |
| countertopRemoveConfirm | Remove this area's countertop and all its parts? | إزالة سطح العمل لهذا القسم وجميع أجزائه؟ |
Reuse existing keys where they already say the same thing (`takesCountertop`, `takesCountertopTag`, `countertopCutoutPrice`, `countertopOverhang`, `quoteListPrice`, `qty`, `cancel`, `save`).

## G. Verify, then commit
1. `npm run lint`, `npm run typecheck`, `npm test`, `npm run build`. All pass.
2. Report files changed, the four results, where the line toggle ended up, and anything not done exactly as written.
3. Commit (this task file included): `feat(countertops): Stage 21c — countertop per area on the quotation screen`. Do not push. Report the hash.

## Not in this task
The paper (21d: the parts as sub-rows under Countertop). Reordering parts by drag. A preview of metres while typing (the database answers after each save).
