# Stage 21f-FIX — three findings from the tester run on `b0e1d36`

Model: Sonnet. Read `CLAUDE.MD` first. Surgical edits only; no database change.
Written by Claude (chat), 27 Nov 2026. The tester's money checks all passed; these are screen fixes.

## Step 0
1. **Port 3000 must be free**: `Get-NetTCPConnection -LocalPort 3000 -State Listen -ErrorAction SilentlyContinue` must return nothing. Otherwise STOP and ask Samer to stop the dev server.
2. `git status` must show as new ONLY `tasks/STAGE-21f-FIX-TESTER-TASK.md`. Anything else: stop and report.

## 1. Lines table too wide at ~1243 px (`LinesTable.tsx`)
Measured by the tester with a catalogue line "Coffee_Corner" (size `700 × 2430 × 1482`): the table needs 914 px in an 866 px box (columns 25 / 112 / 176 / 142 / 96 / 128 / 97 / 138), so the Total column slides under the sticky actions column. The guess made in 21d (wrapping the list-price hint) did not address this: the Size column is the wide one.

Fix: remove the Size column and show the size under the code.
- Header: delete the `<th>{t("quoteSizeShort")}</th>` cell. Leave the `code` header as it is.
- Body rows: delete the size `<td>` (the one with `dimsLabel(l.width_mm, l.height_mm, l.depth_mm)`). In the code cell, directly under `<div dir="ltr">{l.code ?? ""}</div>`, add `<div className="text-xs text-slate" dir="ltr">{dimsLabel(...)}</div>` — only when the label is not empty. Do this for countertop lines too if they render through the same row.
- Every row that spans columns (`colSpan`), and the subtotal / area / total rows at the bottom, must lose one column so the Total amounts still sit under the Total header. Check each `colSpan` in the file.
- Change nothing else: not the inputs' widths, not `min-w-[850px]`, not the sticky column.
- If `quoteSizeShort` is now unused anywhere, leave the key in `lib/i18n.ts` (no cleanup).

## 2. A typed upstand / cladding part looks the same as the worked-out one (`CountertopsCard.tsx`)
Today both are labelled "Wall cladding" (or "Upstand"), on the screen and on the paper.
- First read `quotation_countertop_part_labels()` in `supabase/migrations/20261127210000_countertops.sql`: it must fill the labels only when they are empty. If it overwrites labels the app sends, STOP this item and report (do not change the database).
- In `prefill(kind, …)`, for `upstand` and `cladding` also return `label_en` / `label_ar`:
  - upstand: `Extra upstand` / `وزرة إضافية`
  - cladding: `Extra wall cladding` / `تكسية إضافية`
  Take the texts from two new pairs of i18n keys read from BOTH language objects (`wallFinishExtraLabel_upstand`, `wallFinishExtraLabel_cladding`), not hardcoded in the component; follow whatever way this file already gets the other language's text, or import the dictionaries from `lib/i18n.ts`.
- Make sure `onAddPart` passes the two labels through to the insert.
- The labels stay editable as before.

## 3. A refused height says nothing (`CountertopsCard.tsx`)
Typing 0 or 3001 in the upstand / cladding height puts the old value back silently. Show the card's existing error line (the same place and style other save errors of this card use) with a new key `countertopHeightRange`: "Height must be between 1 and 3000 mm." / "يجب أن يكون الارتفاع بين 1 و 3000 ملم." It clears on the next valid save. If the shared number-field helper has no way to report a refusal, add an optional `onInvalid` callback to it; do not change its behaviour for the other fields.

## Verify, then commit
1. `npm run lint`, `npm run typecheck`, `npm test`, `npm run build`. All pass.
2. Report files changed, the four results, each `colSpan` you changed (old → new), and anything not done exactly as written.
3. Commit: `fix(countertops): Stage 21f-FIX — size under the code, extra-part labels, height range message`. Do not push. Report the hash.

## Not in this task
The catalogue picker staying open after "Add" (intended, for adding several). The cut-out warning, the import warning and the frozen view (not reachable by the tester; covered by the database checks).
