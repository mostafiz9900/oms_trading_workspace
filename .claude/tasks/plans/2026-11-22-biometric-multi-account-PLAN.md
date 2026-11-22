# Plan: biometric login when one person has two (or more) accounts
**Date**: 2026-11-22 · **Branch**: `feature/flutter-3.50-migration` · **Status**: implemented 2026-11-22 behind `BiometricConfig.secureMultiAccount` (steps 0–6); step 7 (UAT on real phones) open

## Today (code as of 2026-11-22)
| Part | What it does |
|---|---|
| Device key | ONE key per phone (`deviceSecIdKey`, plain GetStorage), made once by `Helpers.getSecureDeviceId()` and reused for every account |
| Enable / disable | `POST api/users/biometric-key/` `{key, is_active}`; the user comes from the JWT. Disable sends `key: null` |
| Login | `POST` `{b: key}`. No username, so the server finds the user from the key alone |
| Local state | `biometric_enabled` (one flag) + `biometric_owner_id` (one owner, added 2026-11-22) |
| Password login, other user | `forgetIfOtherUser` turns biometric off and drops the key (fix of 2026-11-22) |
| Drawer label | server flag `userInfo.b`; login button reads the local flag |

### What goes wrong with two accounts (A and B, same person, same phone)
1. Enabling on A and then on B sends **the same key** for both. What the server does is unknown: it may reject it, move the key to B, or keep it on both. If it keeps both, `{b: key}` is ambiguous and could open the wrong account.
2. Changing account with a password turns fingerprint login off for the other account every time (2026-11-22 fix). The fingerprint only ever works for the last account, and only after enabling it again (which also logs the user out).
3. The phone can't tell "the same person with two accounts" from "two people sharing a phone". It only knows a different user id signed in.

## Target behaviour (recommended)
- Each account on the phone has **its own key**. Fingerprint login can be on for up to **N accounts** (proposed N = 3).
- Login screen:
  - 0 accounts enabled → fingerprint button hidden.
  - 1 → the fingerprint logs straight into that account (as today).
  - 2+ → a bottom sheet "Log in as" with masked labels (e.g. `mostafiz…` / BO `…4321`), last used first. Pick one, then the fingerprint prompt, then login.
- Drawer, signed in as A: "Fingerprint login: On/Off" **for A only**. Turning A off never touches B.
- A password login by an account that is not enabled leaves the others alone (replaces `forgetIfOtherUser`; see decision 3).
- If the server rejects an account's key (turned off on another phone, revoked, password changed), remove only that entry and say "Fingerprint login is off for this account. Log in with your password."
- Logout keeps the entries, because they are for logging in again. Add a "Remove from this device" action in the chooser to delete one.

## Backend answers (user, 2026-11-22)
1. **Yes**: one phone can register different keys for different users.
2. **The last registered user**: a key registered for A and then for B logs into **B**. ⚠️ Live risk today. The app reuses one key per phone, so a person who enabled fingerprint on two accounts always lands in the last one: wrong portfolio, and orders can go to the wrong account.
3. **No**: disable with `key: null` does not turn off the user's other phones.
4. Username is unique and **is the BO id**. Use it, masked, as the chooser label. Using it as a login hint needs a backend change (not agreed yet).
5. **No**: a password change or reset does **not** stop old keys. Security gap, backend task (revoke keys on password change). The app cannot fix this.

Consequence: a **key per account** (allowed by answer 1) alone removes the wrong-account login (answer 2). That makes it the first step, before the chooser UI.

## Backend questions (asked, answered above)
1. Can one physical phone register **different keys for different users**? Can one user have keys on several phones?
2. Today, when the same key is registered for two users, what does `{b: key}` return? (This decides whether two accounts are already at risk in production.)
3. Disable with `key: null`: does it turn off **all** of that user's phones? We need "turn off this key" (send the key).
4. Optional but better: the login body carries a user hint (`{b: key, username}`) so the server can reject a mismatch, and the server rotates the key on each login.
5. Do keys stop working after a password change or reset? (They should.)

## User decisions (2026-11-22)
- Step 0 (new key per enable) **now**, before the full feature.
- Shared phone: **keep** other accounts' fingerprint login when another account signs in with a password (option a). `forgetIfOtherUser` is removed.
- Max **3** accounts per phone.
- Chooser label: masked BO id (username), per backend answer 4.
- **Secure storage together** with the multi-account work (Keychain/Keystore, no Android backup).
- Logout after toggling: unchanged for now (not asked again).

## Decisions for the user (asked, answered above)
1. Max accounts per phone (proposed 3).
2. Chooser label: username, BO id, or name. Masked how?
3. Shared-phone policy when an account that is not enabled signs in with a password:
   - **a) Keep the others (recommended for multi-account).** Each account turned fingerprint on itself. Note: `forgetIfOtherUser` never protected much anyway. Anyone whose finger is enrolled on the phone can open every enabled account, whoever signed in last.
   - b) Ask: "Fingerprint login is on for another account on this phone. Keep it?"
   - c) Strict, as today: turn the others off.
4. Keep "logout after toggling"? Only needed if the backend requires a fresh token after enabling.
5. Do this together with the secure-storage move (Keychain/Keystore, no Android backup)? Recommended, because the storage format changes anyway.

## Files (planned)
| File | Change |
|---|---|
| `lib/app/modules/auth/controllers/biometric_controller.dart` | account list instead of one flag + owner: `accounts`, `enableFor(user)`, `disableFor(userId)`, `keyFor(userId)`, migration |
| new `lib/app/data/models/biometric_account.dart` | `{userId, key, label, lastUsed}` (+ JSON) |
| `lib/app/core/utils/helpers/app_helper.dart` | key per account (new key per enable); old `getSecureDeviceId*` only for migration |
| `lib/app/modules/home/controllers/home/account_mixin.dart` | toggle for the signed-in account only; label from the local list; send the key on disable |
| `lib/app/modules/auth/controllers/auth_controller.dart` | biometric login with the chosen account's key; on success update `lastUsed`; on a rejected key remove that entry; password login applies decision 3 |
| `lib/app/modules/auth/views/login_view.dart` + new `views/local_widgets/biometric_account_sheet.dart` | hide button / direct / chooser |
| `lib/app/global_widgets/custom_drawer.dart` | label from the local list; fix "seccess" typo |
| `lib/app/data/providers/home_provider.dart`, `auth_provider.dart`, `home_repository.dart` | disable with key; optional username hint (only if the backend agrees, no renamed JSON keys) |
| (if decision 5) `pubspec.yaml` + `flutter_secure_storage`, Android `allowBackup`/backup rules | secure store for keys |
| tests: `test/modules/auth/controllers/biometric_controller_test.dart`, `biometric_toggle_test.dart`, new chooser widget test | see below |

## Migration (live users)
Old install: `biometric_enabled == 'true'` + `deviceSecIdKey` (+ maybe `biometric_owner_id`).
- Owner known → one entry `{owner, oldKey}`.
- Owner unknown → keep a "legacy" entry. The first biometric login with it returns the user, so fill in `userId` and label then.
- Never lose an enabled login during migration. Old keys keep working until the user turns them off.

## Rules that apply
- Live app: no visible change before the user approves (this plan). DSE trading is untouched.
- Don't rename request JSON keys (`b`, `key`, `is_active`). New fields only after the backend agrees.
- GetX CLI layout, one widget per file, `printLog`, 0 analyzer issues.
- After the work: gotchas (biometric entry), task log, module notes.

## Blast radius
Auth (login screen, biometric login), drawer, logout. Not orders, sockets or market data. Risk: a migration bug signs users out of fingerprint login. That is recoverable (password login), but annoying for live users.

## Steps
0. **Urgent, small (if the user approves): new key on every enable**, never the phone's old shared key. A key then belongs to exactly one account on the server, so a fingerprint login can't open the other account. Keys already registered stay valid; the next enable replaces them.
1. ~~Backend answers~~ done. User decisions 1–5. **Stop here until answered.**
2. Model + storage + migration in `BiometricController` (tests: migration with and without an owner, add/remove per account, max N).
3. Enable/disable per account in the drawer (tests: A off leaves B; server refuses → nothing changes, already covered).
4. Login: hidden / direct / chooser, rejected key removes only that entry (widget tests).
5. Password-login policy per decision 3 (tests for the chosen option).
6. (decision 5) secure storage + backup exclusion + migration from GetStorage.
7. UAT on Android + iPhone with two real accounts: enable both, log in to each by fingerprint, turn one off, change password on one, reinstall.
