# OMS trading workspace commands. Run `make` to see them.
#
#   make run                      Benemoy on UAT
#   make run ENV=prod             Benemoy on production servers
#   make run APP=fakhrul          another broker-house app
#   make appbundle                Play Store bundle (production)
#   make sb-patch-android         Shorebird code-push patch (production)

APP ?= benemoy
ENV ?= uat

# Release builds default to production unless ENV is given explicitly.
RELEASE_ENV = $(if $(filter command line environment,$(origin ENV)),$(ENV),prod)

FLUTTER = fvm flutter
DART = fvm dart

# Shorebird builds with the same Flutter version FVM pins for the workspace.
SB_FLUTTER = $(shell sed -n 's/.*"flutter": *"\([^"]*\)".*/\1/p' .fvmrc)

# Release builds: obfuscated Dart, symbols kept per app in apps/<house>/build/symbols
# (git-ignored). Keep them for every shipped version: Crashlytics and
# `flutter symbolize` need them to read stack traces.
OBFUSCATE = --obfuscate --split-debug-info=build/symbols
OBF_ENV_FILE = build/env.$(RELEASE_ENV).obf.json

.DEFAULT_GOAL := help
.PHONY: help setup apps devices doctor run run-ios apk appbundle ipa deploy-android deploy-ios pods check analyze test validate check-pins new-app clean \
	sb-doctor sb-release-android sb-release-ios sb-patch-android sb-patch-ios _sb _obf_env

help: ## Show available commands
	@echo "Usage: make <command> [APP=benemoy] [ENV=uat|prod]\n"
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "}; {printf "  \033[36m%-20s\033[0m %s\n", $$1, $$2}'
	@echo "\nApps: $$(ls apps | tr '\n' ' ')"

setup: ## First time / after pulling: pinned Flutter for IDE + all dependencies
	fvm use --skip-pub-get --force
	$(DART) pub global activate melos 8.11.1
	$(DART) pub global run melos bootstrap

apps: ## List broker-house apps
	@ls apps

devices: ## List phones, emulators and simulators
	$(FLUTTER) devices

doctor: ## Check the Flutter/Xcode/Android setup
	$(FLUTTER) doctor

run: _env ## Run on a connected device (default: Benemoy, UAT)
	cd apps/$(APP) && $(FLUTTER) run -t lib/main_$(ENV).dart --dart-define-from-file=env/$(ENV).json

run-ios: _env ## Run on physical iPhone in profile mode (bypasses Xcode 27.3 LLDB hang)
	@dev="$(DEVICE)"; \
	if [ -z "$$dev" ]; then \
		dev=$$(xcrun devicectl list devices 2>/dev/null | awk '/connected/ && /physical/ { for (i=1;i<=NF;i++) if ($$i ~ /^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{16}$$/ || $$i ~ /^[0-9A-Fa-f]{40}$$/) { print $$i; exit } }'); \
	fi; \
	cd apps/$(APP) && $(FLUTTER) run --profile $${dev:+-d $$dev} -t lib/main_$(ENV).dart --dart-define-from-file=env/$(ENV).json

apk: ## Build a release APK (default: production, arm64+arm32 only, obfuscated endpoints)
	@$(MAKE) --no-print-directory _obf_env ENV=$(RELEASE_ENV)
	cd apps/$(APP) && $(FLUTTER) build apk --release --target-platform android-arm64,android-arm -t lib/main_$(RELEASE_ENV).dart --dart-define-from-file=$(OBF_ENV_FILE) $(OBFUSCATE)

appbundle: ## Build the Play Store bundle (default: production, obfuscated endpoints)
	@$(MAKE) --no-print-directory _obf_env ENV=$(RELEASE_ENV)
	cd apps/$(APP) && $(FLUTTER) build appbundle --release -t lib/main_$(RELEASE_ENV).dart --dart-define-from-file=$(OBF_ENV_FILE) $(OBFUSCATE)

ipa: ## Build the App Store archive (default: production, obfuscated endpoints)
	@$(MAKE) --no-print-directory _obf_env ENV=$(RELEASE_ENV)
	cd apps/$(APP) && $(FLUTTER) build ipa --release -t lib/main_$(RELEASE_ENV).dart --dart-define-from-file=$(OBF_ENV_FILE) $(OBFUSCATE)

deploy-android: ## Release to Google Play from this Mac (CI does this on push to prod)
	@$(MAKE) --no-print-directory _env ENV=prod
	cd apps/$(APP) && fastlane android deploy

deploy-ios: ## Release to TestFlight from this Mac (CI does this on push to prod)
	@$(MAKE) --no-print-directory _env ENV=prod
	cd apps/$(APP) && fastlane ios deploy

sb-doctor: ## Shorebird: check the code-push setup of the app
	@$(MAKE) --no-print-directory _sb
	cd apps/$(APP) && shorebird doctor

sb-release-android: ## Shorebird: build + register an Android release (default: production)
	@$(MAKE) --no-print-directory _obf_env _sb ENV=$(RELEASE_ENV)
	cd apps/$(APP) && shorebird release android --flutter-version=$(SB_FLUTTER) --target=lib/main_$(RELEASE_ENV).dart -- --dart-define-from-file=$(OBF_ENV_FILE) $(OBFUSCATE)

sb-release-ios: ## Shorebird: build + register an iOS release (default: production)
	@$(MAKE) --no-print-directory _obf_env _sb ENV=$(RELEASE_ENV)
	cd apps/$(APP) && shorebird release ios --flutter-version=$(SB_FLUTTER) --target=lib/main_$(RELEASE_ENV).dart -- --dart-define-from-file=$(OBF_ENV_FILE) $(OBFUSCATE)

sb-patch-android: ## Shorebird: push a Dart-only patch to Android users (default: production)
	@$(MAKE) --no-print-directory _obf_env _sb ENV=$(RELEASE_ENV)
	cd apps/$(APP) && shorebird patch android --target=lib/main_$(RELEASE_ENV).dart -- --dart-define-from-file=$(OBF_ENV_FILE) $(OBFUSCATE)

sb-patch-ios: ## Shorebird: push a Dart-only patch to iOS users (default: production)
	@$(MAKE) --no-print-directory _obf_env _sb ENV=$(RELEASE_ENV)
	cd apps/$(APP) && shorebird patch ios --target=lib/main_$(RELEASE_ENV).dart -- --dart-define-from-file=$(OBF_ENV_FILE) $(OBFUSCATE)

check: analyze test validate ## Analyze, test and validate everything

analyze: ## Static analysis (every package strict: any issue fails)
	$(DART) pub global run melos run analyze

test: ## Run all tests (unit + widget/UI tests)
	cd packages/core/broker_config && $(DART) test
	cd packages/shared/oms_shared && $(FLUTTER) test

validate: ## Check env files, brand assets and app ids of every app
	$(DART) run tool/validate_apps.dart

check-pins: ## TLS pinning: every server of every house (or APP=x) passes its pinned CAs
	$(DART) run packages/core/broker_config/tool/check_pins.dart $(if $(filter command line,$(origin APP)),$(APP),)

new-app: ## Create a broker app: make new-app ID=x NAME="X Ltd" ANDROID_ID=com.x.app IOS_ID=com.x.app [EXCHANGE=dse|cse|both]
	$(DART) run tool/new_app.dart --id "$(ID)" --name "$(NAME)" --android-id "$(ANDROID_ID)" --ios-id "$(IOS_ID)" --exchange "$(or $(EXCHANGE),dse)"

pods: ## Reinstall iOS pods when an iOS build complains about pods
	cd apps/$(APP) && $(FLUTTER) pub get
	cd apps/$(APP)/ios && pod install --repo-update

clean: ## Fix strange build errors: wipe build outputs and iOS pods of the app
	cd apps/$(APP) && $(FLUTTER) clean
	rm -rf apps/$(APP)/ios/Pods
	cd apps/$(APP) && $(FLUTTER) pub get

_env:
	@test -d apps/$(APP) || (echo "No app 'apps/$(APP)'. Apps: $$(ls apps | tr '\n' ' ')" && exit 1)
	@test "$(ENV)" = uat -o "$(ENV)" = prod || (echo "ENV must be uat or prod" && exit 1)
	@test -f apps/$(APP)/env/$(ENV).json || (echo "Missing apps/$(APP)/env/$(ENV).json — copy apps/$(APP)/env/example.json and fill it in." && exit 1)

_obf_env: _env
	@$(DART) run packages/core/broker_config/tool/obfuscate_env.dart apps/$(APP)/env/$(ENV).json apps/$(APP)/build/env.$(ENV).obf.json

# Every app needs its own Shorebird app_id: a shared id would send one house's patch to another house's users.
_sb:
	@test -d apps/$(APP) || (echo "No app 'apps/$(APP)'. Apps: $$(ls apps | tr '\n' ' ')" && exit 1)
	@command -v shorebird >/dev/null || (echo "Shorebird CLI not installed: https://docs.shorebird.dev" && exit 1)
	@test -f apps/$(APP)/shorebird.yaml || (echo "apps/$(APP) has no shorebird.yaml — run: cd apps/$(APP) && shorebird init" && exit 1)
	@id=$$(sed -n 's/^app_id: *//p' apps/$(APP)/shorebird.yaml); \
	others=$$(grep -l "^app_id: *$$id" apps/*/shorebird.yaml | grep -v "^apps/$(APP)/"); \
	test -z "$$others" || (echo "Shorebird app_id of $(APP) is also used by: $$others"; echo "Give each of those apps its own id: cd apps/<house> && shorebird init --force"; exit 1)
