# Architecture Decisions
> ⚠️ PROJECT SCOPED: This file lives in .claude/memory/ only.

[Decisions will be logged here as they are made]

## Template
#### [date] — [Title]
- **Problem**:
- **Options Considered**:
- **Decision**:
- **Reason**:
- **Tradeoffs**:
- **Revisit If**:

---

#### 2026-10-12 — Initial Setup
- **Problem**: Need a structured AI-assisted development system
- **Decision**: Claude Code with .claude/ memory system
- **Reason**: Project-scoped, team-shared, native Claude Code support
- **Tradeoffs**: Requires Claude Code installation
- **Revisit If**: Team grows beyond 10 developers

#### 2026-10-11 — GetX CLI layout only, no feature packages
- **Problem**: Code was split between `oms_shared/lib/app/modules` and `packages/features/*`; developers did not know where code goes.
- **Options Considered**: keep feature packages; clean-architecture packages per feature; GetX CLI layout in one package
- **Decision**: fold `packages/features/*` into `oms_shared/lib/app/data`; split `home` into GetX modules; one widget per file
- **Reason**: matches `get create page`, the team already uses GetX CLI
- **Tradeoffs**: one big package; boundaries enforced by convention and review
- **Revisit If**: several teams need independent release cycles per feature

#### 2026-10-11 — No barrels, strict analysis
- **Problem**: `app_pkg.dart` + 17 barrels hid dependencies and caused cycles; 315 analyzer issues
- **Decision**: direct imports only; every package at 0 issues with `dart analyze --fatal-infos` in CI and melos
- **Revisit If**: never lower the bar; fix issues instead

#### 2026-10-11 — Riverpod stays for now
- **Problem**: GetX and Riverpod both used
- **Decision**: user deferred the migration; no new Riverpod providers
- **Revisit If**: the user schedules the Riverpod → GetX work (needs QA: OTP countdown, token refresh UI)

#### 2026-10-11 — CI/CD and branch flow
- **Decision**: CI (analyze, test, Android/iOS debug build) on every branch and PR except `prod`; push to `prod` runs CI then fastlane → Play (draft) + TestFlight. Flow dev → uat → prod. `production` environment limited to `prod`.
- **Reason**: nothing reaches the store without passing checks; going live stays a manual click
- **Revisit If**: more broker apps need releases (add per-house release workflows/matrix)

#### 2026-10-11 — Characterisation tests for live behaviour
- **Problem**: no tests on trading flows; some current behaviour looks wrong
- **Decision**: tests lock CURRENT behaviour (incl. 3 questionable ones, see gotchas); behaviour changes only with user approval
- **Tradeoffs**: tests must be updated when a questionable behaviour is fixed

#### 2026-10-18 — Exchanges per house (DSE / CSE)
- **Problem**: CSE support is coming; some houses will trade on CSE, most stay on DSE
- **Options Considered**: `Set<StockExchange>` (allows an empty, invalid set → runtime check); CSE on/off bool (can't express CSE-only); 3-value enum · in `house_profile.dart` vs env JSON
- **Decision**: `HouseProfile.exchangeMode` = `ExchangeMode.dseOnly` (default) | `cseOnly` | `dseAndCse`, set in each app's `house_profile.dart` (same for UAT and prod) and by `make new-app EXCHANGE=dse|cse|both`. Code reads `AppConfig.hasDse / hasCse / hasBothExchanges / defaultExchange`, never the house id. Flag only for now: no UI uses it. UI design in `.claude/tasks/plans/2026-10-18-exchange-ui-architecture.md`.
- **Reason**: user's rule — every house DSE by default, DSE+CSE or CSE-only per house; an enum makes the invalid "no exchange" state impossible; committed code is reviewed, unlike git-ignored env files
- **Revisit If**: a house needs different exchanges in UAT and prod

#### 2026-10-19 — DSE/CSE: one switcher, identical UI, step by step
- **Decision**: Trade Fast-style `DSE | CSE` toggle switch (not a dropdown) in the Market tab app bar (only for houses on both); UI identical for both exchanges; CSE sockets separate but fall back to the DSE URLs until provided; order book ids may collide → clear data on switch; Benemoy is `dseAndCse`.
- **Reason**: user decision; matches how Bangladesh multi-exchange apps present one app / one login / one portfolio.
- **Revisit If**: CSE URLs and CSE index/board names arrive (then fill an ExchangeProfile for CSE).

#### 2026-11-22 — Secure multi-account biometric login (no backend change)
- **Problem**: one shared plain-storage key per phone (wrong account for 2+ accounts; key copyable via backup; check only in the app)
- **Decision**: behind `BiometricConfig.secureMultiAccount` (true; false = previous flow untouched): a key per account (BO id), max 3, kept in Android Keystore (`setUserAuthenticationRequired`, `setInvalidatedByBiometricEnrollment`, strong biometrics only) / iOS Keychain (`WhenPasscodeSetThisDeviceOnly` + `biometryCurrentSet`) via `flutter_secure_storage` 10.3.4; login chooser with masked BO id; old key moved on first use; Android backup + device transfer off; entries dropped on password change/reset.
- **Tradeoffs**: Turning the flag off after release: moved users must enable again (plain key deleted on move).
- **Update (same day)**: `new_version_plus` removed (force update now from flutter_in_store_app_version_checker only, same rule) → flutter_secure_storage **11.2** with `requireBiometricsPerOperation` (Android prompts on every read/write, no key cached in memory); `share_plus` pinned **13.0.0** (13.1+ fails to compile here, Built-in Kotlin detection; 13.x needed for win32 6). Rooted/jailbroken phones (safe_device, on-device only): fingerprint off + one warning. Withdrawal request asks for a fingerprint (not again within 5 min). All behind the same flag.
- **Revisit If**: the backend adds challenge-response / key revocation; share_plus fixes Built-in Kotlin.

#### 2026-12-06 — TLS pinning: CA roots per house, in Dart, opt-in
- **Problem**: OWASP H-1, no pinning. Flutter's dart:io ignores Android `network_security_config` pin-sets and iOS `NSPinnedDomains`, so the native fix in the 12-05 recheck would protect nothing.
- **Options Considered**: leaf SPKI pinning (breaks every user on each server key change); CA root pinning; none.
- **Decision** (user, 2026-12-06): CA root pinning in Dart (`SecurityContext(withTrustedRoots: false)` + roots in `broker_config/lib/src/tls_pinning.dart`) for every Dio client and WebSocket (`TlsPinning` in `oms_shared/lib/app/data/api/`). Per house + env via `OMS_TLS_PINNING` (off default / enforce) and `OMS_TLS_PINNED_CAS` (default `isrg,gts`). Off = byte-for-byte old path (Dio adapter untouched, `WebSocketChannel.connect`).
- **Reason**: survives the 90-day renewals; pins are Dart, so a Shorebird patch can change them; UAT first, prod after `make check-pins` + a device test.
- **Tradeoffs**: trusts any certificate from Let's Encrypt / Google Trust Services (not only ours); a server moved to another CA goes dark for that house until a patch → server team must warn first.

## Trade order price & open items (2026-12-15, user)
- Market / Market At Based (final, 2026-12-15): no price input and no price shown on the Trade
  page; BUY sends the best buy price (lowest ask), SELL the best sell price (highest bid) from the
  depth, 0 when none; reference-price code kept commented. Limit unchanged.
- Trade tab entry resets the price to the live price: keep as is (intended).
- Order alert opens the stock on its own exchange (DSE/CSE): fixed.
- On hold: Validity/Type not sent (`timeInForce: "0"` hard-coded); session right after a
  DSE→CSE switch; CSE trader code on cseOnly; TradeWidget `getUserOrder` loading flag.
- DSE depth showing the previous stock: proven by test, fix proposed, waiting for OK.
- `bestBuyPrice`/`bestSellPrice` are printed in `orderConfirmSubmitted`.
