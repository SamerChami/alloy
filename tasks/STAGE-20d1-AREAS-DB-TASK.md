# Stage 20d-1 — Quotation areas, categories, area discounts, payment terms: database half

Design: Project doc `claude/10-design-20d-areas-print.md`. Written by Claude (chat), 27 Nov 2026.

## Files (already in the repo, not committed)
- `supabase/migrations/20261127120000_quotation_areas.sql`
- `supabase/tests/20d_area_checks.sql` (blocks A0–A8)

## What the migration does
- `quotation_items.category` (default `Cabinets`); section and category are stored trimmed.
- `quotation_areas`: one row per area (= the line's section; `''` = lines with no section) with Arabic name, order, an area discount (percent or JOD) and the amounts the database works out.
- `quotation_area_categories`: one row per area + category: the texts printed for it (copied from `quote_categories` when a line first needs the row, editable on the quotation) and its amount.
- `quote_categories`: the standard list (Cabinets, Countertop, Accessories). `company_settings`: address, phone, email, tax number (admin edits).
- `quotations.payment_terms_en / _ar` (default from `pricing_settings`, frozen once sent) and `area_discount_jod`.
- Totals: area subtotal → area discount → area net; quotation `subtotal_jod` = sum of the area nets (so it is AFTER area discounts); then discount on the whole, tax and total as in Stage 20a. With no area discount every figure is unchanged.
- `quotation_area_totals(quotation)`: each area's figures when printed alone; the discount on the whole and the tax are shared so the areas add up exactly to the quotation.
- `quotation_rename_area(quotation, old, new)`; `revise_quotation` also copies areas, discounts, texts, payment terms and line categories.
- The header is now worked out once per statement (not once per line); the import and the revision work it out once at the end. `quotation_import_items` "replace" compares the section trimmed.
- Existing lines get their section trimmed; existing quotations get their area rows. No existing total moves.

## Already done
- Trial run on a local PostgreSQL 16 copy built from the eleven earlier migrations: applies cleanly; A0–A8 give the wanted results; the Stage 20a (Q0–Q9) and 20c (I0–I11) check results are identical with and without this migration.
- 300 random quotations: area figures, category amounts and header totals always agree; the per-area print figures always add up to the header and are never negative.
- Independent Opus review (separate agent, tried as an API user and with two sessions at once). Found 6 defects, all fixed: a direct refresh racing a line change could store a stale area amount (the refresh now locks the quotation first); two area edits at once could deadlock (only changed rows are written); large imports and revisions were many times slower (header worked out once per statement; 300-line import and revision now well under a second); "replace" missed lines with an untrimmed section; rounding leftovers could make a fils-sized area negative when printed alone (running-total rounding); an absurd sort order could block a quotation (range check).
- Review found no way for a non-office user to see anything and no way for an API user to forge an amount or change a sent quotation.

## Step 1 — Samer, when nobody is working in the app
1. Supabase SQL editor: run block **A0** of `supabase/tests/20d_area_checks.sql`. Keep the red RESULT line.
2. In the repo folder: `npx supabase db push --remote` (applies `20261127120000_quotation_areas.sql` only).
3. SQL editor: run **A0 again** (it is now "A1"). The line must be identical to step 1, letter for letter.
4. Run **A2 … A8**, one block at a time. Each must print exactly its "Wanted" line.
5. Send the RESULT lines to Claude (chat). If anything differs: stop, change nothing.

## Step 2 — Claude Code (Sonnet), after Step 1 is confirmed
Read `CLAUDE.MD`. Do not edit any file.
1. `git status` must show only: the migration, the check file and this task file as new. Anything else: stop and report.
2. `npm run lint`, `npm run typecheck`, `npm test`, `npm run build` (dev server stopped). All must pass.
3. Commit: `feat(quotations): Stage 20d-1 — areas, categories, area discounts, payment terms (database)`. Do not push.
4. Report the commit hash.

## Accepted as they are (for 20d-2 / 20d-3)
- Until 20d-2 the screens ignore areas and categories: every line is `Cabinets`, no area discount can be typed, and the editor's totals preview (`lib/quotationTotals.ts`) is still right because no area discount exists.
- `subtotal_jod` now means "after area discounts": 20d-2 must update `lib/quotationTotals.ts` and its tests with the area step.
- Area and category rows with no lines are kept (they hold a discount or a text); print and screens must show only rows with `line_count > 0`. An empty area can be removed by the app; one that still has lines cannot.
- Sections that differ only in letter case are different areas. Renaming onto an existing area is refused.
- An area printed alone can differ by one fils from its own rounding so that the parts add up to the whole.
- A line edit and an area-discount change saved at the very same moment by two people can still fail with a deadlock message (retry works).
- Anyone with direct SQL access (not the app) can still switch on the writer settings (true since 20a).
