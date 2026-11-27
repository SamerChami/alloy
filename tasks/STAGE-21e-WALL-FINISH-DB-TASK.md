# Stage 21e — Upstand or cladding per cabinet: database half

Design: Project docs `claude/13-design-21-countertops.md` and `claude/14-status-stage-21a.md`. Written by Claude (chat), 27 Nov 2026.

## Samer's rule
Cladding is decided cabinet by cabinet, by the wall behind it: the same base model can stand under full cladding next to the hob and under a 6 cm upstand next to the sink. By default a cabinet has neither. It is always one or the other.

## Files (already in the repo, not committed)
- `supabase/migrations/20261127230000_countertop_wall_finish.sql`
- `supabase/tests/21e_wall_finish_checks.sql` (blocks W0–W5)

## What the migration does
- `quotation_items.wall_finish`: `none` (default) | `upstand` | `cladding`. On the line, not on the model.
- `quotation_countertops.upstand_height_mm` / `.cladding_height_mm`: taken from the settings (60 / 570) for a new countertop, changeable per area.
- `quotation_countertop_parts.auto`: worked-out parts. The work surface, and one upstand and one cladding part per countertop whose length is the total width of the area's cabinets marked with that finish and whose height is the countertop's. They appear with the first marked cabinet and go with the last; the app can rename them, not resize or remove them.
- Parts typed by hand (also upstand or cladding, for a wall with no cabinet under it) stay as before.
- No existing total changes: every existing line starts at `none`.

## Already done
- Trial run on a local PostgreSQL 16 copy with all fourteen earlier migrations: applies cleanly; W0–W5 give the wanted results; the 39 results of the 20a, 20c, 20d and 21a checks are identical with and without this migration; 150 random quotations with random finishes stayed consistent.
- Independent Opus review (as an office API user, on a copy seeded with existing countertops): one low-severity defect, fixed (a fractional quantity could store a rounded length and rewrite the part on every refresh); a settings limit added so a height above 3 m cannot be saved. No way found to forge a worked-out part or change a sent quotation.

## Step 1 — Samer, when nobody is working in the app
1. Supabase SQL editor: run block **W0** of `supabase/tests/21e_wall_finish_checks.sql`. Keep the RESULT line.
2. In the repo folder: `npx supabase db push --remote` (applies `20261127230000_countertop_wall_finish.sql` only).
3. Run **W0** again: identical line. Then **W2 … W5**, one at a time: each must print exactly its "Wanted" line.
4. Send the RESULT lines to Claude (chat). If anything differs: stop.

## Step 2 — Claude Code (Sonnet), after Step 1 is confirmed: the app half
Do `tasks/STAGE-21f-WALL-FINISH-SCREENS-TASK.md` (it commits these files too).

## Accepted as they are
- "Replace this area's lines" in the SketchUp import brings in new lines, all at `none`: the marks of the replaced cabinets are lost (the import cannot know which wall is behind a new cabinet). The screen warns about it (21f).
- A marked cabinet with no width is ignored for the wall finish, as for the work surface.
- A cabinet can be marked without taking a countertop itself (e.g. a tall unit with cladding beside it): its width still counts for the finish.
