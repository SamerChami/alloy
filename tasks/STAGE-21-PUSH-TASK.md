# Stage 21 — push to GitHub

Stage 21 (countertops by the linear metre; upstand or cladding per cabinet) is built and tested: database checks C0–C9 and W0–W5 gave their wanted results on the live database; tester runs on `b0e1d36` (all money figures right) and on `a9a00fe` (3 of 3 fixes pass). This task only pushes. No code changes.

## Before pushing — check, do not fix
1. **Port 3000 must be free**: `Get-NetTCPConnection -LocalPort 3000 -State Listen -ErrorAction SilentlyContinue` must return nothing. Otherwise STOP and ask Samer to stop the dev server.
2. `git status -sb` — branch `main`. The only allowed uncommitted change is this task file (`tasks/STAGE-21-PUSH-TASK.md`, untracked). Any `.pdf` in the repo folder, or anything else: STOP and report.
3. `git fetch origin`, then `git log --oneline origin/main..main` must list exactly these six commits: `a9a00fe`, `b0e1d36`, `7cdcd31`, `4673eb6`, `f7128c0`, `4a204c0`. `git log --oneline main..origin/main` must be empty. If not: STOP and report. Do not pull, merge or rebase.
4. `npm run lint`, `npm run typecheck`, `npm test`, `npm run build`. All must pass (5 existing lint warnings allowed; the known "Compiled with warnings" about `process.version` in `@supabase/supabase-js` is allowed — quote any OTHER warning). If anything fails: STOP and report.

## Push
5. Commit this task file alone: `chore(tasks): Stage 21 push task`
6. `git push origin main`. A plain push only: no `--force`, no tags, no other branches.

## Acceptance
- `git status -sb` shows `## main...origin/main` with nothing ahead or behind and a clean tree.
- Report: the seven pushed commit hashes and the output line of the push.

## Do not
- Change any code, migration or config.
- Run anything against Supabase (both Stage 21 migrations are already applied).
- Force-push, pull, merge or rebase.
