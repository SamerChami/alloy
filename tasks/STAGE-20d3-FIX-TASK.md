# Stage 20d-3-FIX — tester findings on the printed quotation, and empty areas removed

Written by Claude (chat), 27 Nov 2026. The tester found every number on the paper correct (whole and per area, three language modes). This task fixes one database behaviour and the paper's polish.

## Files (already in the repo, not committed)
- `supabase/migrations/20261127150000_quotation_areas_cleanup.sql`
- `supabase/tests/20d_area_checks.sql` (block A8 changed, block A9 new)

## Part 1 — database (Samer applies it; Claude Code does not)
What it changes: an area (or a category of an area) whose last line is removed loses its row. Before, the empty row stayed with its discount, Arabic name and place in the order, and using the same name again silently brought the old discount back and put the area in its old place on the paper. Kept: "replace this area's lines" in the SketchUp import and a revision keep the area's discount and texts. No total changes.
Already done: trial run on a local PostgreSQL 16 copy — applies cleanly after 20d-1, removes existing empty rows, A0 unchanged, A2–A9 as wanted, the Stage 20a and 20c checks identical, 200 random quotations consistent after random moves and deletions.

### Step 1 — Samer, when nobody is working in the app
1. Supabase SQL editor: run block **A0** of `supabase/tests/20d_area_checks.sql`. Keep the RESULT line.
2. In the repo folder: `npx supabase db push --remote` (applies `20261127150000_quotation_areas_cleanup.sql` only).
3. Run **A0** again: identical line. Then run **A8** and **A9**: each must print exactly its "Wanted" line.
4. Send the three RESULT lines to Claude (chat). If anything differs: stop.

## Part 2 — Claude Code (Sonnet), after Step 1 is confirmed
Read `CLAUDE.MD` first. Surgical edits only.

### Step 0
1. **Port 3000 must be free**: `Get-NetTCPConnection -LocalPort 3000 -State Listen -ErrorAction SilentlyContinue` must return nothing. Otherwise STOP and ask Samer to stop the dev server.
2. `git status` must show only: the migration (new), `supabase/tests/20d_area_checks.sql` (modified) and this task file (new). Anything else: stop and report.

### A. One A4 page whenever the content allows (`app/globals.css`, `QuotationPaper.tsx`)
Measured by the tester on a quotation with 2 areas and 4 rows: English-only 1118 px, Arabic-only 1130 px, both languages 1304 px on screen (the sheet's own 12 mm padding included); one A4 page holds 1123 px. The bilingual sheet must get shorter and nothing may be orphaned on page 2.
- `@page` margin 10mm (was 12mm); screen padding of the sheet 10mm; sheet `min-h` 272mm (so a short quotation still fills one page and the footer sits at its bottom, and never forces a second page).
- `both` mode table rows: put the Arabic category name on the SAME line as the English one (English at the start, Arabic at the end of the cell, `flex justify-between gap-2`), and the Arabic "includes" text on the same line as the English one when both fit (same `flex justify-between gap-3`, each side `basis-1/2`, Arabic `dir="rtl"` and same colour as the English text, not lighter grey — the tester found it small and faint). Row padding 4 px vertical in `both` mode.
- Signature block: 28 px of space above the lines (was more); terms block line-height tight (1.35).
- Wrap Terms + Signatures + Footer in ONE block with `break-inside: avoid`, so if they do not fit under the table they move to the next page together (never the footer alone). Keep `mt-auto` on that wrapper so it sits at the page bottom on a short quotation.

### B. Names and labels on the sheet
- Area row in `both` mode: show the Arabic name at the end ONLY when it differs from the English name (today "Bedroom … Bedroom"). Same rule for the category name and the includes text in `both` mode (show the Arabic side only when it differs from the English).
- Totals block: width 380 px; the Total row must stay on one line in `both` mode — change the Arabic `paperTotal` to `الإجمالي (د.أ)`; `whitespace-nowrap` on labels.
- Amount column header: `both` mode shows the two languages on two short lines on purpose (English, then Arabic), column width 110 px, `whitespace-nowrap`.
- Percent texts — "(10 %)" after "Area discount" / "Discount", and "16 %" after "Sales tax": each inside `<span dir="ltr" className="[unicode-bidi:isolate]">` so they read "(10 %)" and "16 %" in the Arabic sheet too (the tester saw "(% 10)" and "% 16").
- Footer: two fixed lines instead of one wrapping line: line 1 = company name · address; line 2 = phone · email · Tax Reg No. + number. No leading or trailing dots.

### C. Bad links
- `?area=<a name that is not a printable area>`: redirect to the same print page without the `area` parameter (keep `lang`), instead of the "nothing to print" message. Keep that message only for a quotation with no lines at all, and show the toolbar's back link with it.
- The not-found page under `/print`: wrap it in the same centred, padded container as the "nothing to print" message.

### D. Verify, then commit
1. `npm run lint`, `npm run typecheck`, `npm test`, `npm run build`. All pass.
2. Report files changed, the four results, anything not done exactly as written.
3. Commit everything (migration, check file, this task file, the app changes): `fix(quotations): Stage 20d-3-FIX — empty areas removed; printed quotation fits one page, names and labels`. Do not push. Report the hash.

## Not in this task
The discount box on the totals card saves when the field loses focus (typing and leaving the page at once does not save; unchanged since 20b). Page numbers. The rebrand (20d-4).
