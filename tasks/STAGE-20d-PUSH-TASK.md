# Stage 20d — commit the last font fix and push to GitHub

Stage 20d (areas, categories, area discounts, payment terms, printed quotation) is built and tested: database checks A0–A9 as wanted on the live database; tester runs pass; Samer's saved PDFs embed real Inter and Cairo fonts. One small fix made by Claude (chat) is not committed yet. This task commits it and pushes. No other code changes.

## Before anything — check, do not fix
1. **Port 3000 must be free**: `Get-NetTCPConnection -LocalPort 3000 -State Listen -ErrorAction SilentlyContinue` must return nothing. Otherwise STOP and ask Samer to stop the dev server.
2. `git status -sb` — branch `main`. The ONLY allowed changes are:
   - modified: `app/(print)/paperFonts.ts`
   - untracked: `tasks/STAGE-20d-PUSH-TASK.md`
   Any `.pdf` in the repo folder, or anything else: STOP and report (Samer moves his test PDFs out first).
3. `git diff` on `paperFonts.ts` must show exactly this, twice (once in each of the two `localFont({...})` calls, right after `display: "swap",`): two comment lines and `adjustFontFallback: false,`. (Without it next/font puts a local Arial before the Arabic font, and the Arabic text printed in Arial.) Anything else: STOP and report.
4. `git fetch origin`, then `git log --oneline origin/main..main` must list exactly these seven, newest first: `fe5c673`, `815db27`, `3fca4a1`, `1bc9e7e`, `d1179fc`, `ba66313`, `f4d4bb3`. `git log --oneline main..origin/main` must be empty. If not: STOP and report. Do not pull, merge or rebase.
5. `npm run lint`, `npm run typecheck`, `npm test`, `npm run build`. All must pass (5 existing lint warnings allowed; the known "Compiled with warnings" about `process.version` in `@supabase/supabase-js` is allowed — quote any OTHER warning). If anything fails: STOP and report.

## Commit and push
6. Commit `paperFonts.ts`: `fix(quotations): printed Arabic uses Cairo (no automatic Arial fallback before it)`
7. Commit this task file alone: `chore(tasks): Stage 20d push task`
8. `git push origin main`. A plain push only: no `--force`, no tags, no other branches.

## Acceptance
- `git status -sb` shows `## main...origin/main` with nothing ahead or behind and a clean tree.
- Report: the nine pushed commit hashes and the output line of the push.

## Do not
- Change any code, migration or config beyond committing the diff described in step 3.
- Run anything against Supabase (both migrations are already applied).
- Force-push, pull, merge or rebase.
