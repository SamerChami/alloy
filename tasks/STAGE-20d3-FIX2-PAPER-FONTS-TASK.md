# Stage 20d-3-FIX2 — the printed quotation uses fixed-weight font files

Written by Claude (chat), 27 Nov 2026. Model: Sonnet. Read `CLAUDE.MD` first. Surgical edits only; no database change.

## Why
Samer saw uneven letters in the saved PDF (the "l", "I" and the Arabic "ل" / "ا" look thinner than their neighbours). Cause, reproduced by Claude with headless Chrome: the app's fonts (Inter and Cairo through `next/font/google`) are VARIABLE fonts, and Chrome's "Save as PDF" cannot embed a variable font — it writes each glyph as a drawn shape ("Type 3"), which PDF viewers render without the sharpening real fonts get. With fixed-weight ("static") files of the same two fonts the PDF embeds real TrueType fonts (checked: Inter and Cairo at 400 / 500 / 600 / 700 all come out as `CID TrueType`).
Only the printed sheet changes. The rest of the app keeps its fonts.

## Step 0 — before anything else
1. **Port 3000 must be free**: `Get-NetTCPConnection -LocalPort 3000 -State Listen -ErrorAction SilentlyContinue` must return nothing. Otherwise STOP and ask Samer to stop the dev server.
2. `git status` must show ONLY:
   - modified: `app/(print)/quotations/[id]/print/QuotationPaper.tsx` and `app/(app)/quotations/[id]/QuotationEditor.tsx` (two small edits made by Claude (chat), described in step 3)
   - untracked: `tasks/STAGE-20d-PUSH-TASK.md`, `tasks/STAGE-20d3-FIX2-PAPER-FONTS-TASK.md`
   Any `.pdf` file in the repo folder, or anything else: STOP and report (Samer moves his test PDFs out first).
3. Check the two edits with `git diff`, then commit them together BEFORE doing anything else:
   - `QuotationPaper.tsx`: exactly two small hunks — the percent after "Area discount / Discount" is `{" "}` followed by `<span dir="ltr" className="[unicode-bidi:isolate]">({p}%)</span>`; the percent after "Sales tax" is `{" "}` followed by `<span dir="ltr" className="[unicode-bidi:isolate]">{paper.totals.taxPct}%</span>`.
   - `QuotationEditor.tsx`: exactly one removed line, `target="_blank"` on the Print link.
   Anything else in those diffs: STOP and report.
   Commit: `fix(quotations): Print opens in the same tab; printed percent reads "16%" with a space before it in Arabic`

## A. Fonts for the sheet
1. `npm install @fontsource/inter @fontsource/cairo` (both OFL-licensed; they only supply the font files). They go in `dependencies`.
2. New file `app/(print)/paperFonts.ts` using `next/font/local` (NOT `next/font/google`), two fonts with distinct CSS variables:
   - `paperLatin`: `variable: "--font-paper-latin"`, `display: "swap"`, `src` = the four files `inter-latin-400-normal.woff2`, `inter-latin-500-normal.woff2`, `inter-latin-600-normal.woff2`, `inter-latin-700-normal.woff2` from `node_modules/@fontsource/inter/files/`, each with its `weight` ("400" … "700") and `style: "normal"`.
   - `paperArabic`: `variable: "--font-paper-arabic"`, `display: "swap"`, `src` = `cairo-arabic-400-normal.woff2`, `-500-`, `-600-`, `-700-` from `node_modules/@fontsource/cairo/files/`, same weights.
   - Paths are relative to `paperFonts.ts` (e.g. `"../../node_modules/@fontsource/inter/files/inter-latin-400-normal.woff2"`). Confirm each of the eight files exists before writing the path; if a file name differs in the installed version, use the real name and say so in the report.
3. `QuotationPaper.tsx`: import the two fonts; add both `.variable` class names to the sheet's root element, and give that root `style={{ fontFamily: "var(--font-paper-latin), var(--font-paper-arabic), sans-serif" }}`. Every text on the sheet must inherit it: remove any `font-sans` class inside the sheet, and check no element inside it sets another family.
   The Latin file has no Arabic letters and the Arabic file has no Latin letters, so each script falls to its own font in this order, in all three language modes.
4. Use only the weights 400, 500, 600 and 700 on the sheet (`font-normal`, `font-medium`, `font-semibold`, `font-bold`). If any element uses another weight, change it to the nearest of these (a weight with no file would be faked by the browser and drawn as shapes again).
5. Do not touch `app/layout.tsx`, `app/globals.css` font variables or `tailwind.config.ts`: the app screens keep their fonts. The print toolbar (outside the sheet) keeps the app font.

## B. Verify, then commit
1. `npm run lint`, `npm run typecheck`, `npm test`, `npm run build`. All pass.
2. In the build output, confirm the eight `.woff2` files were picked up (they appear under `.next/static/media/`); report the count of new media files.
3. Report files changed, the four results, and anything not done exactly as written.
4. Commit (including `package.json`, `package-lock.json` and this task file): `fix(quotations): Stage 20d-3-FIX2 — printed quotation uses fixed-weight Inter and Cairo so the PDF embeds real fonts`. Do not push. Report both commit hashes.

## Not in this task
Pushing (the push task is updated by Claude (chat) after Samer checks a new PDF). Changing the app's own fonts. The rebrand (20d-4).
