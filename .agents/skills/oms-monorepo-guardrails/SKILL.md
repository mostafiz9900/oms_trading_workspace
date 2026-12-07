---
name: oms-monorepo-guardrails
description: >-
  Project-specific architecture, live-app safety rules, GetXify conventions, and
  verification commands for oms_trading_workspace (Flutter/Melos white-label
  stock OMS monorepo). Activate before making any code change, refactor, bug
  fix, or release check in packages/ or apps/.
---

# OMS Monorepo Guardrails

This workspace is a **live real-money stock-trading OMS monorepo** (`oms_trading_workspace`) built with Flutter (pinned via `.fvmrc` + FVM), Dart workspace + Melos, `getxify`, `material_ui`, and thin per-broker shells in `apps/<house>/`.

## 1. Monorepo Architecture & Boundaries

- **Layer direction (strict)**: `apps/<house>/` -> `packages/shared/oms_shared` -> `packages/core/{broker_config,trading_core,trading_ui,screen_privacy}`. Never import upward, and never reference broker names (e.g., `benemoy`, `tkshares`) inside `packages/`.
- **GetX CLI module layout** in `packages/shared/oms_shared/lib/app/`:
  - `modules/<name>/{bindings,controllers,views/(local_widgets)}`
  - `data/{api,enums,models/{request,response},providers,repositories,services}`
  - `global_widgets/` for cross-module widgets; `views/local_widgets/` for single-module widgets.
- **No barrel exports**: Import exact files directly (relative inside `oms_shared`, `package:oms_shared/...` from apps/tests).
- **Per-app routing gotcha**: Every new route/screen must be registered in **every** `apps/<house>/lib/src/routing/app_pages.dart`.
- **State management**: Keep GetXify (`GetxController`, `GetBuilder` with IDs, `VisibleGetBuilder`). Do **not** introduce new Riverpod providers unless explicitly requested.

## 2. Live Production App Safety Rules

- **Preserve business logic & gateway contracts**: Never rename `Routes.*`, enum values in `data/enums/app_enum.dart`, or JSON request keys sent to OMS sockets/APIs without explicit approval.
- **Never run `dart format` on whole folders**: Only format brand-new files you create; keep existing formatting in edited files to avoid noisy diffs.
- **Never commit secrets**: Never commit `apps/*/env/{uat,prod}.json`, keystores, `key.properties`, `.p8`/`.p12`, or service-account JSON. Add new env keys to `example.json` + `broker_config` + `tool/validate_apps.dart`.
- **Git hygiene**: Never push directly to `uat`, `prod`, or `main`; promote via PR `dev -> uat -> prod`. Do not revert pre-existing uncommitted work.

## 3. Flutter & GetXify Performance / Safety Patterns

- **Targeted rebuilds**: `HomeView` uses `const` tabs inside an `IndexedStack`. In hot paths (WebSocket ticks, Buy/Sell toggle, price steppers, timers), always use `update(['specific_id'])` and `VisibleGetBuilder` — avoid bare `update()`.
- **Dialog & form isolation**: Modal dialogs (such as Order Modify) must own isolated local `StatefulWidget` controllers/state instead of mutating live `HomeController` Trade fields. Always call `FocusManager.instance.primaryFocus?.unfocus()` before `Get.back()` or switching tabs.
- **No `Get.context!` in widgets**: Prefer `Theme.of(context)` and `MediaQuery.sizeOf(context)` so widgets never crash when `Get.context` is null or stale.
- **Controller disposal**: Avoid `Future.delayed(...)` inside `onClose()` for controllers created during routes/tests; dispose on post-frame (`WidgetsBinding.instance.addPostFrameCallback`) or widget `dispose()`.
- **Logging & errors**: Use `printLog(...)` (never `print`). Catch all errors (`catch (e)`) around network/JSON parsing so buttons never spin forever; parse backend JSON defensively so dirty fields (`""`, `"N/A"`, numeric strings) never drop valid responses.
- **Security & networking**:
  - Pin every new `Dio` instance via `TlsPinning.pin(Dio(...))`; open sockets only via `WebSocketService`.
  - Wrap any new sensitive screen in `SecureScreen`.
  - Use `NetworkUtil.isConnected()` (connectivity_plus); never reintroduce per-tap DNS probes.

## 4. Verification Before Finishing

Run verification with FVM Flutter from the workspace or package root:

1. Static analysis (must be 0 issues):
   ```bash
   cd packages/shared/oms_shared && fvm flutter analyze
   ```
   When touching shared APIs, also verify broker shells (e.g. `apps/tkshares` for `dseAndCse`, `apps/benemoy` for `dseOnly`).
2. Targeted + full tests:
   ```bash
   cd packages/shared/oms_shared && fvm flutter test
   ```
3. Full monorepo check when changing config/routing/tooling:
   ```bash
   make check
   ```
4. Never grep `apps/` or `packages/` wholesale without scoping to `lib/` and `test/` (`apps/*/build/` contains large build artifacts).

For historical decisions and open questions, consult `.claude/memory/gotchas.md` and `.claude/memory/rules.md`.
