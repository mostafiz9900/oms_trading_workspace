# Rules — Non Negotiable
> ⚠️ PROJECT SCOPED: This file lives in .claude/memory/ only.
> Run /r-memory-scan to auto-fill from codebase.

## Live App
✅ DO: refactor only (structure, performance, safety); prove equivalence (verbatim moves, tests, mutation checks)
❌ DON'T: change UI or business logic without the user's explicit OK; list the change and ask first

## Two PCs (user, 2026-12-05)
The user works on this repo from two computers. Only git carries memory between them.
✅ DO at session start: `git fetch` and `git status -sb`; if the branch is behind, `git pull` (then `make setup`) before any work; read the newest file in `.claude/tasks/logs/`
✅ DO at the end of every piece of work: write/update the task log in `.claude/tasks/logs/`, commit the `.claude/` changes and push the branch — say which branch it is on, so the other PC checks it out
❌ DON'T: rely on `.claude/tasks/eod/` (gitignored), Claude's global memory, or files outside the repo — the other PC never sees them
- Not in git, copy by hand to each PC: `apps/*/env/uat.json`, `prod.json`, keystores, `key.properties`, `.claude/settings.local.json`

## DSE/CSE Work (user, 2026-10-24)
✅ DO: keep DSE exactly as it is — DSE is live with real money; CSE code runs only after the user taps the DSE/CSE switch (or for houses set to cseOnly)
✅ DO: prove it per change: a test that the no-switch / DSE path is unchanged, plus mutation checks
❌ DON'T: make DSE screens "better" while adding CSE (e.g. live favourites or live sector details) without asking

## Naming Conventions
✅ DO: snake_case file names; one public widget per file; GetX CLI module names (`modules/<name>/{bindings,controllers,views}`)
✅ DO: widgets used by one module → `views/local_widgets/`; by several modules → `global_widgets/`
❌ DON'T: PascalCase or dotted file names (`auth.repo.dart`); broker names (e.g. `benemoy`) in shared code
❌ DON'T: rename `Routes.*` SCREAMING_CASE (GetX CLI style) or enum values sent to the server

## Import Rules
✅ DO: import the exact file you use (relative inside oms_shared, `package:oms_shared/...` from apps/tests)
❌ DON'T: create `export` barrels (app_pkg.dart was removed on purpose)

## Function Rules
✅ DO: keep controllers registered in bindings; keep HomeBinding registration order
❌ DON'T: add new Riverpod providers; start the Riverpod → GetX migration without the user

## Error Handling
✅ DO: tell the user why an order was not sent (network, socket, timeout) and never re-send automatically
✅ DO: catch around async gaps; check `context.mounted` only where it cannot skip intended work
❌ DON'T: swallow errors silently in new code; use `print` (use `printLog`, debug builds only)

## Testing Rules
✅ DO: put tests in `oms_shared/test/` mirroring `lib/app/`; use `test/helpers/` fakes
✅ DO: mutation-check new tests (inject a bug, confirm a test fails)
✅ DO: keep `make check` green (analyze --fatal-infos, all tests, validate)
❌ DON'T: call `onInit` of HomeController in tests (opens every socket); build it directly

## Forbidden Patterns
❌ NEVER: commit env JSON, keystores, key.properties, service-account JSON, .p8/.p12
❌ NEVER: push uat/prod/main directly; promote by PR dev → uat → prod
❌ NEVER: change gateway JSON keys in request models without the backend

## Environment Variables
✅ DO: add new config as a key in `env/*.json` + `example.json`, read through `broker_config` / `AppConfig`, and validate in `tool/validate_apps.dart`
❌ DON'T: hard-code URLs or reintroduce dotenv files
