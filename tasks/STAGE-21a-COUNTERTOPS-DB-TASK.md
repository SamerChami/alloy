# Stage 21a — Countertops priced by the linear metre: database half

Design: Project doc `claude/13-design-21-countertops.md`. Written by Claude (chat), 27 Nov 2026.

## Files (already in the repo, not committed)
- `supabase/migrations/20261127210000_countertops.sql`
- `supabase/tests/21a_countertop_checks.sql` (blocks C0–C9)

## What the migration does
- `countertop_materials`: the library (name, size, cost, retail price, priced per linear metre / m2 / sheet, price per cut-out). Office only.
- `products.takes_countertop` (off for every existing model) and `quotation_items.has_countertop`; adding from the catalogue and the SketchUp import copy the model's switch onto the line.
- `quotation_countertops` (one per quotation + area): material and prices as quoted, overhang, depth. Made and changed with `quotation_set_countertop(quotation, area, material)`.
- `quotation_countertop_parts`: the work surface (worked out from the area's cabinets that take a top) and typed parts (upstand, wall cladding, waterfall, plinth, table top, other, cut-outs).
- Linear metres = area in m2 / depth setting (0.6 m), each part rounded UP to 0.01 m; amount = metres x the material's price per metre.
- For every part the database keeps one quotation line in category `Countertop` (`price_source = 'countertop'`); the app cannot edit those lines. Area totals, discounts, tax and margin work unchanged.
- A countertop lives only while its area has other lines; a revision copies it as quoted; an area rename carries it.
- Settings in `pricing_settings`: overhang 20 mm, depth 600 mm, cladding height 570 mm, upstand height 60 mm.

## Already done
- Trial run on a local PostgreSQL 16 copy built from the thirteen earlier migrations: applies cleanly; C0–C9 give the wanted results; the Stage 20a, 20c and 20d check results (30 lines) are identical with and without this migration.
- 150 random quotations with countertops stayed consistent after random edits, moves and deletions; a 300-line import into an area with a countertop takes well under a second.
- Independent Opus review (separate agent, as an API user and with two sessions). Three defects found and fixed: office users could not create a countertop or revise a quotation that has one (a missing table right; block C9 now runs as an office user); deleting a draft whose countertop was written in the same transaction failed; a countertop with a cut-out or cladding outlived its cabinets and kept charging. The review found no way for a non-office user to see anything and no way for an API user to forge a countertop line, a part's amount or a price.

## Step 1 — Samer, when nobody is working in the app
1. Supabase SQL editor: run block **C0** of `supabase/tests/21a_countertop_checks.sql`. Keep the red RESULT line.
2. In the repo folder: `npx supabase db push --remote` (applies `20261127210000_countertops.sql` only).
3. Run **C0** again (it is now "C1"): identical line, letter for letter.
4. Run **C2 … C9**, one block at a time. Each must print exactly its "Wanted" line.
5. Send the RESULT lines to Claude (chat). If anything differs: stop, change nothing.

## Step 2 — Claude Code (Sonnet), after Step 1 is confirmed
Read `CLAUDE.MD`. Do not edit any file.
1. **Port 3000 must be free**: `Get-NetTCPConnection -LocalPort 3000 -State Listen -ErrorAction SilentlyContinue` must return nothing. Otherwise STOP and ask Samer to stop the dev server.
2. `git status` must show only: the migration, the check file and this task file as new. Anything else: stop and report.
3. `npm run lint`, `npm run typecheck`, `npm test`, `npm run build`. All must pass.
4. Commit: `feat(quotations): Stage 21a — countertops by the linear metre (database)`. Do not push.
5. Report the commit hash.

## Accepted as they are (for 21b–21d)
- Until the screens are built nothing changes in the app: no model takes a top, no material exists, no countertop can be set.
- The app must leave countertop lines out of any bulk line update (`price_source <> 'countertop'`): an update that touches one is refused as a whole.
- A line that takes a top but has no width or depth is ignored for the work surface, with no warning (the screen should show it).
- A library price change does not reach a quotation's countertop; picking the material again takes the new price.
- An import and an edit of the same quotation's countertop at the very same moment can fail with a deadlock message (retry works), as with area discounts.
- Anyone with direct SQL access (not the app) can still switch on the writer settings (true since 20a).
