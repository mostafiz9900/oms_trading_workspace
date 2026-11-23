# OMS Trading Flutter workspace

White-label monorepo for OMS broker-house trading apps. Each broker house is a
small app in `apps/`; every screen and all logic live in `packages/` and are
shared. Dart workspace + Melos 8, Flutter 3.50.0 pinned through FVM (`.fvmrc`). State,
routing and storage stay on GetX/GetStorage exactly as in the live app.

## Daily workflow

Everything runs from the workspace root with `make`. You never need to `cd`
into an app.

```sh
make setup              # first time, and after every git pull
make run                # develop: Benemoy on UAT
```

| I want to... | Command |
|---|---|
| Work on a feature / fix a bug | `make run` (always UAT while developing) |
| Check a production-only issue | `make run ENV=prod` |
| Test another broker house | `make run APP=fakhrul` |
| Release to Play Store / App Store | `make appbundle` / `make ipa` (production automatically) |
| Release that can receive code-push patches | `make sb-release-android` / `make sb-release-ios` |
| Fix a Dart bug in the live app without a store review | `make sb-patch-android` / `make sb-patch-ios` |
| Before pushing | `make check` |
| iOS build complains about pods | `make pods` |
| Strange build errors | `make clean`, then `make run` |
| See every command | `make` |
cd apps/benemoy
fvm flutter build appbundle --analyze-size --target-platform android-arm64 \
  -t lib/main_prod.dart --dart-define-from-file=env/prod.json
Rules of thumb:

- **UAT vs prod:** develop and test on UAT. Production is only for release
  builds (which pick it automatically) or reproducing a live issue.
- **Benemoy vs other houses:** shared code is the same for every house, so
  develop on Benemoy (the default). Switch `APP=` only for house-specific work.
- **`fvm flutter ...`:** only for commands `make` does not cover, e.g.
  `fvm flutter pub add <package>` inside a package. Always prefix with `fvm`
  so the pinned Flutter 3.50.0 is used. VS Code uses the same SDK after
  `make setup`.
- **Pods:** `make run`/`make ipa` run `pod install` themselves; use
  `make pods` only when iOS reports a pods error.
- **Melos** runs inside `make` (multi-package analyze, `melos version`);
  you do not call it directly.

In VS Code you can also pick **Benemoy UAT** / **Benemoy Prod** in Run and
Debug and press F5.

A run needs `apps/<app>/env/<env>.json`. These files hold server URLs and are
git-ignored; copy `env/example.json` to create them. Never put passwords or
signing keys in them, since their values are compiled into the app.

## Command reference

Run every command from the workspace root. Two options work on most of them:

- `APP=<house>` picks the broker house (default `benemoy`). `make apps` lists them.
- `ENV=uat|prod` picks the servers. `make run` defaults to **UAT**; every
  build, release, deploy and patch command defaults to **production**.

### Setup and environment

| Command | What it does |
|---|---|
| `make` / `make help` | Lists every command with a one-line description |
| `make setup` | Points VS Code at the pinned Flutter, installs Melos, fetches the dependencies of every package. Run it the first time and after every `git pull` |
| `make apps` | Lists the broker-house apps in `apps/` |
| `make devices` | Lists connected phones, emulators and simulators |
| `make doctor` | `flutter doctor`: checks Flutter, Xcode and Android Studio |

### Run and build

| Command | What it does |
|---|---|
| `make run` | Runs Benemoy on UAT on a connected device, with hot reload |
| `make run ENV=prod` | Same, against production servers (reproduce live issues only) |
| `make run APP=arena` | Runs another house |
| `make apk` | Release APK for direct install/testing. Output: `apps/<house>/build/app/outputs/flutter-apk/` |
| `make appbundle` | Play Store bundle (`.aab`). Output: `apps/<house>/build/app/outputs/bundle/release/` |
| `make ipa` | App Store archive. Output: `apps/<house>/build/ios/ipa/` |

Each one stops early with a clear message when `apps/<house>/env/<env>.json`
is missing.

### Quality checks

| Command | What it does |
|---|---|
| `make analyze` | Strict analysis of every package; any warning or info fails |
| `make test` | All unit and widget tests (`broker_config`, `oms_shared`) |
| `make validate` | Checks every app's env files, brand assets and app ids |
| `make check` | `analyze` + `test` + `validate`. Run before every push |

### Store deploy (fastlane)

| Command | What it does |
|---|---|
| `make deploy-android` | Builds and uploads to Google Play (production track, as a draft) from your Mac |
| `make deploy-ios` | Builds and uploads to TestFlight from your Mac |

CI does the same automatically when `prod` is pushed (see [CI/CD](#cicd)).
Needs the signing keys and store credentials described in
[docs/release.md](docs/release.md).

### Shorebird code push

| Command | What it does |
|---|---|
| `make sb-doctor` | Checks the app's Shorebird setup (`shorebird doctor` inside the app folder) |
| `make sb-release-android` | Builds a Play Store `.aab` **and** registers it as a release on Shorebird |
| `make sb-release-ios` | Builds an `.ipa` **and** registers it as a release on Shorebird |
| `make sb-patch-android` | Builds the current Dart code and publishes it as a patch to the matching Android release |
| `make sb-patch-ios` | Same for iOS |

See [Shorebird code push](#shorebird-code-push-1) for when and how to use them.

### Troubleshooting

| Command | What it does |
|---|---|
| `make pods` | Reinstalls iOS CocoaPods. Use only when an iOS build reports a pods error |
| `make clean` | Deletes the app's build output and pods, then fetches packages again. Use for strange build errors, then `make run` |

### Broker houses

| Command | What it does |
|---|---|
| `make new-app ID=x NAME="X Ltd" ANDROID_ID=com.x.app IOS_ID=com.x.app [EXCHANGE=dse\|cse\|both]` | Creates a new house app from Benemoy (see [Adding a broker house](#adding-a-broker-house)) |

## Shorebird code push

Shorebird replaces the Dart code of an installed app over the air, without
a store review. It works **only** on builds made with `make sb-release-*`. A
build made with `make appbundle`/`make ipa` or by CI never receives a patch.

What a patch can and cannot change:

- ✅ Dart code: screens, controllers, logic, models, `packages/` code
- ❌ Native code (`android/`, `ios/`), Firebase config, new plugins, app
  icon or name, `pubspec.yaml` version. These need a new store release.
- ❌ Assets such as images (`assets/brand/`). These also need a new store release.

### Release, then patch

```sh
# 1. Release: build, register on Shorebird, then upload to the store as usual
make sb-release-android APP=benemoy
make sb-release-ios     APP=benemoy
#    upload: apps/benemoy/build/app/outputs/bundle/release/app-release.aab
#            apps/benemoy/build/ios/ipa/*.ipa

# 2. Later, a Dart-only fix on top of that release:
make sb-patch-android APP=benemoy
make sb-patch-ios     APP=benemoy
```

A patch goes to every user of the release whose version **and build number**
match (`version: 1.2.3+45` in `apps/<house>/pubspec.yaml`). Keep that line
unchanged when patching. A new version or build number always needs a new
`sb-release`. Upload the exact file `sb-release` built; `make deploy-*`
rebuilds with a new build number, so it does not count as that release. Shorebird shows what
it will publish and asks for confirmation before a patch goes live.

Before patching production:

1. Test the fix with `make run ENV=prod` (or patch UAT first with `ENV=uat`).
2. Make sure your checkout is the code of that release **plus the fix only**.
   Every Dart change in the working tree ships to users.
3. Run `make check`.

### Safety checks built into the make targets

Every `sb-*` command:

- runs inside `apps/<house>/`, so the right `shorebird.yaml` is used;
- builds with the Flutter version in `.fvmrc`, the same one as `make run`;
- passes the entry point and `env/<env>.json`, like `make appbundle`;
- refuses to run when the app has no `shorebird.yaml`;
- refuses to run when another app uses the same `app_id`. A shared id would
  send one house's patch to another house's users.

### One-time setup

```sh
curl --proto '=https' --tlsv1.2 https://raw.githubusercontent.com/shorebirdtech/install/main/install.sh -sSf | bash
shorebird login
shorebird upgrade                      # keep the CLI current
shorebird flutter versions list        # must list the version in .fvmrc
```

`shorebird login`, `upgrade` and `flutter versions list` work from any folder.
To use raw `shorebird` commands, always `cd apps/<house>` first, never the workspace root.
At the root, `shorebird doctor` reports a missing `shorebird.yaml`: do **not**
run `shorebird doctor --fix` there.

To give a new house Shorebird (once per app, from your Shorebird account):

```sh
cd apps/<house> && shorebird init --force
```

This creates the app on the Shorebird console and writes its own `app_id`
into `apps/<house>/shorebird.yaml`. Commit that file. `make new-app` copies
Benemoy's `shorebird.yaml`, so run `init` on every new house before its
first `sb-release`; the make targets refuse to run until you do.

Current Shorebird apps: benemoy, arena, cssl, tkshares (each with its own
`app_id`). fakhrul is not set up yet.

## Layout

```text
oms_trading_workspace/
├── apps/                        One folder per broker house
│   └── benemoy/
│       ├── env/                 uat.json, prod.json (git-ignored), example.json
│       ├── assets/brand/        Logo, splash, onboarding images
│       ├── lib/
│       │   ├── main_uat.dart    Entry points
│       │   ├── main_prod.dart
│       │   └── src/
│       │       ├── house_profile.dart   Contact page, share text, store ids
│       │       ├── app.dart             GetMaterialApp
│       │       └── routing/             Route table
│       └── android/ ios/        Native projects (copied from the live app)
├── packages/
│   ├── core/                    trading_core, trading_ui, broker_config
│   ├── shared/
│   │   ├── localization/        Translations
│   │   └── oms_shared/          The app itself, in GetX CLI layout (below)
├── tool/                        new_app.dart, validate_apps.dart
├── Makefile                     Day-to-day commands
└── pubspec.yaml                 Workspace root + Melos config
```

Dependencies only point downward: `apps` → `shared` → `core`.
Nothing in `packages/` may import an app.

## Where code goes (GetX CLI layout)

All screens and logic live in `packages/shared/oms_shared/lib/app/`, in the
same layout `get create page` produces. There is no separate `features/`
folder: a new screen is a new module.

```text
lib/app/
├── modules/<name>/        bindings/, controllers/, views/ (+ views/local_widgets/)
│                          home = shell (HomeController + tab mixins); one module per
│                          tab/screen: market, quote, watchlist, portfolio, orders,
│                          trade, notifications, global_search, auth, top_share, ...
├── data/
│   ├── models/            request/ and response/ DTOs
│   ├── providers/         API calls
│   ├── repositories/      Repositories and repository contracts
│   └── services/          Sockets, storage, market tick store, aggregators
├── routes/                app_routes.dart (route names; pages are in the app)
├── global_widgets/        Widgets used by several modules (loaders/ = shimmer loaders)
└── core/                  theme, utils (extensions, helpers), values
```

Rules:

- **Import what you use, no barrels.** Import the exact file
  (`import '../../data/models/response/market_model.dart';`). There is no
  `app_pkg.dart`; do not add `export` barrels back.
- **File names are `snake_case`**, one public widget per file. A widget only
  one screen uses goes in that module's `views/local_widgets/`; a widget two or
  more modules use goes in `global_widgets/`.
- **State: GetX.** New controllers are `GetxController`s registered in the
  module's binding. Riverpod remains only where the live app already uses it
  (OTP countdown, token refresh, password visibility, clock, order-type lists);
  do not add new providers. `flutter_hooks` is fine for widget-local state.
- **Logging:** use `printLog(...)` (debug builds only), never `print`.

To add a screen, run `get create page:<name>` inside
`packages/shared/oms_shared` (or copy an existing module), then register the
route in `apps/<house>/lib/src/routing/`.

## Tests

`make test` runs every suite. `oms_shared/test/` mirrors `lib/app/` (a test
for `lib/app/data/services/x.dart` lives in `test/data/services/x_test.dart`).

Covered trading flows: the order wire format and gateway codes, placing an
order end to end over a fake order socket (exact JSON, double-tap guard, slow
socket, offline, 15 s no-answer timeout, server success/error), token refresh
and forced logout, market quote maths and sector aggregation, websocket
reconnects.

Shared fakes in `test/helpers/`: `initTestStorage()` (real GetStorage in a temp
folder), `initTestAppConfig()` (house config without dart-defines),
`setTestNetwork('none')` (connectivity), `FakeChannel` (websocket).

## Adding a broker house

```sh
make new-app ID=fakhrul NAME="Fakhrul Securities" \
  ANDROID_ID=com.fakhrulsecurities.app IOS_ID=com.fakhrulsecurities.app
```

This copies Benemoy's app (never its env files, Firebase files or signing
keys), sets the new app id, bundle id and name everywhere, and prints the
remaining checklist: env files, brand images, contact details, `flutterfire
configure`, launcher icons and signing. `make validate` reports whatever is
still missing. Full step-by-step guide: [docs/new-app.md](docs/new-app.md).

## CI/CD

- **Every branch and PR** (`.github/workflows/ci.yml`): analyze every package,
  all tests, `make validate`, Benemoy Android + iOS debug builds.
- **Push to `prod`** (`.github/workflows/release.yml`): the same checks, then
  fastlane uploads Benemoy to **Google Play** (production, as a draft to roll
  out) and **TestFlight**. These are plain Flutter builds, so they cannot
  receive Shorebird patches; use `make sb-release-*` for that.

Secrets, store setup and the release steps: [docs/release.md](docs/release.md).

## Migration status

| Phase | Scope | Status |
|---|---|---|
| 1 | App layout, entry points, routing in app, CI, localization package, live native projects | Done |
| 2 | Fold the old `packages/features/*` DTO packages into `oms_shared/lib/app/data` (GetX CLI layout only) | Done |
| 3 | snake_case file names; split `home` into GetX modules; one widget per file; remove the `app_pkg.dart` barrels | Done |
| 4 | Move the remaining Riverpod providers to GetX controllers (behaviour change, needs QA) | Planned |

Every package, `oms_shared` included, analyzes with zero issues and CI runs
`dart analyze --fatal-infos`, so any new warning or info fails the build.

## 🧠 Claude AI Development System

This project uses a shared Claude Code memory system in `.claude/`

### First time setup
```bash
npm install -g @anthropic-ai/claude-code
claude
```
Then add your name to `.claude/settings.local.json`:
```json
{ "developerName": "Your Name Here" }
```
Then run `/r-memory-scan` to build your memory.

### Daily workflow
```
/r-start              → load memory, see project status
/r-todo               → see all pending tasks
/r-pickup             → pick up a task to work on
/r-task [desc]        → execute any task
/r-plan [feature]     → plan a big feature before coding
/r-fix [desc]         → diagnose and fix a bug
/r-done               → mark current task as complete
/r-end                → end of day summary
```

### Team rules
- Commit all `.claude/` changes after tasks
- Only `settings.local.json` and `tasks/eod/` are personal/gitignored
- Add tasks for teammates with `/r-add-task`
- Update module memory after touching any module

