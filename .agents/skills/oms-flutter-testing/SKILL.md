---
name: oms-flutter-testing
description: >-
  Testing conventions, GetXify/FakeAsync pitfall avoidance, fake helpers, and
  multi-exchange test matrix for packages/shared/oms_shared/test/. Use whenever
  writing, fixing, or running unit or widget tests in oms_trading_workspace.
---

# OMS Flutter Testing Guide

Mirror production paths under `packages/shared/oms_shared/test/` (matching `lib/app/`) and reuse fakes from `test/helpers/`:

- `test/helpers/fake_storage.dart`: `initTestStorage()`, `clearTestStorage()`
- `test/helpers/test_env.dart`: `initTestAppConfig(exchangeMode: ...)`, `setTestNetwork('wifi' | 'none')`, `testLegacyMaterialBuilder`
- `test/helpers/fake_socket.dart`: `FakeChannel` for `WebSocketService`

## 1. Avoiding GetXify & FakeAsync Pitfalls

1. **Avoid real `HomeController.onInit()` when only state is needed**:
   - Real `onInit()` opens all WebSockets and schedules timers. When only state/UI is under test, subclass `HomeController` with empty `onInit()`, `onReady()`, and `onClose()` (e.g., `_QuietHomeController`) and initialize needed `TextEditingController`s manually.
   - When real `HomeController` *is* tested:
     - Pump `GetMaterialApp` **before** `Get.put<HomeController>(HomeController(...))` (because `onInit()` reads `Get.arguments`).
     - In cleanup, delete `HomeController` and `WebSocketService` (`force: true`) and pump past `HomeController.fieldsDisposeDelay` (`>= 6s`).
2. **Isolate `GetMaterialApp` between tests**:
   - Before setting up a new `GetMaterialApp` in consecutive widget tests, unmount the previous tree cleanly:
     ```dart
     await tester.pumpWidget(const SizedBox.shrink());
     await tester.pump(const Duration(milliseconds: 1));
     Get.reset();
     ```
3. **Explicit generics in `async` helpers**:
   - Never write `return Get.put(x);` inside an `async` function (Dart infers `FutureOr<X>`). Always write `Get.put<X>(x)`.
4. **Snackbar deduplication & animation cleanup**:
   - `Helpers.snackbarForErorr2` suppresses identical messages for 3 seconds of wall-clock time. Call `Helpers.resetErrorSnackbar()` in `setUp()`.
   - Pump snackbar animations in `100ms` steps (not one giant `pump(20s)`), then drain with:
     ```dart
     Get.closeAllSnackbars();
     await tester.pumpAndSettle();
     ```
5. **No `Future.delayed` in controller `onClose()`**:
   - Widget tests fail with `!timersPending` if `onClose()` schedules a `Future.delayed` timer when `GetRootState.dispose()` resets GetX. Prefer `WidgetsBinding.instance.addPostFrameCallback` or widget-owned disposal.
6. **Multiple sockets in `dseAndCse` tests**:
   - `CseMarketService` opens `cse_market_socket` alongside `ORDER_CONFIRM_SOCKET`. Locate the order socket with `sockets.singleWhere((s) => s.uri.path.contains('/order/'))` instead of `sockets.single`.
7. **Screen privacy & session timeout**:
   - Reset `ScreenPrivacyService.reset()` with a fake `setSecure` when testing `SecureScreen` widgets. Do not manually call `SessionTimeoutService.onClose()`.

## 2. Multi-Exchange Test Matrix

For any Trade, Order, Quote, Watchlist, or Search change, test all applicable exchange scenarios:

- `ExchangeMode.dseOnly`: DSE behavior unchanged, no Exchange switcher/row, `cse_trader_code: null`.
- `ExchangeMode.dseAndCse` (DSE selected): `exchange: 'DSE'`, `cse_trader_code: null`, DSE session/feed.
- `ExchangeMode.dseAndCse` (CSE selected): `exchange: 'CSE'`, `cse_trader_code` required and sent, CSE session/feed, cross-exchange switch isolation.
- `ExchangeMode.cseOnly`: single-exchange UI (no switcher/Exchange row), `exchange: 'CSE'`, `cse_trader_code` required, uses `HomeController`'s own feed/session.

## 3. Running Tests

```bash
cd packages/shared/oms_shared
fvm flutter analyze
fvm flutter test test/path/to/specific_test.dart
fvm flutter test
```
