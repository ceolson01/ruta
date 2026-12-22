# Ruta build tasks. `make help` lists them.

SHELL := /bin/bash
# Homebrew's tools, found even when /opt/homebrew/bin isn't on PATH.
XCODEGEN := $(firstword $(wildcard /opt/homebrew/bin/xcodegen /usr/local/bin/xcodegen) xcodegen)

PROJECT      := Ruta.xcodeproj
SCHEME       := Ruta
PACKAGE_DIR  := Packages/RutaKit
DERIVED_DATA := $(CURDIR)/.build/DerivedData
# One package cache for every checkout and worktree, so dependencies download once.
SPM_CACHE    ?= $(HOME)/Library/Caches/Ruta/SourcePackages
CONFIG       ?= Debug

APP_NAME_Debug     := Ruta Dev
APP_NAME_Release   := Ruta
BUNDLE_ID_Debug    := com.curtisolson.Ruta.dev
BUNDLE_ID_Release  := com.curtisolson.Ruta
APP_PATH = $(DERIVED_DATA)/Build/Products/$(CONFIG)/$(APP_NAME_$(CONFIG)).app
# Where `run` installs the build. Applications, so the + picker in System
# Settings lists it beside the installed Ruta: from macOS 27.3 that picker is
# how the user allows Accessibility, and a build left in DerivedData isn't in
# it. The path stays the same, and the build keeps its identity across
# rebuilds (same bundle ID and signing team), so one allow lasts.
INSTALLED_APP = /Applications/$(APP_NAME_$(CONFIG)).app

# Sign only when a team is configured. Worktrees and fresh clones have no
# Config/Signing.xcconfig and build unsigned, which is enough to compile.
ifeq ($(wildcard Config/Signing.xcconfig),)
SIGNING := CODE_SIGNING_ALLOWED=NO
endif

XCODEBUILD = xcodebuild -quiet -project $(PROJECT) -scheme $(SCHEME) -configuration $(CONFIG) \
	-destination 'platform=macOS,arch=arm64' \
	-derivedDataPath $(DERIVED_DATA) -clonedSourcePackagesDirPath $(SPM_CACHE) $(SIGNING)

# Quits a running app by bundle ID without launching it if it isn't running.
# Quits the app with bundle ID $(1) if it's running, and waits (up to 5 s)
# until it has exited: Ruta finishes its last config save before quitting,
# and launching again while it's still on its way out fails. `lsappinfo`
# checks first, because AppleScript can't even compile a reference to an
# app macOS has never seen (Release before the first `make install`).
quit_app = if lsappinfo find bundleid="$(1)" | grep -q ASN; then \
	osascript -e 'tell application id "$(1)" to quit' \
	-e 'repeat 50 times' -e 'if application id "$(1)" is not running then exit repeat' -e 'delay 0.1' -e 'end repeat'; \
	fi

.DEFAULT_GOAL := help
.PHONY: help gen build test run install release site e2e e2e-test profile format lint clean

help: ## List the tasks
	@grep -E '^[a-z0-9-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-10s %s\n", $$1, $$2}'

gen: ## Generate Ruta.xcodeproj from project.yml
	$(XCODEGEN) generate --quiet --use-cache

build: gen ## Build the app (CONFIG=Debug by default, CONFIG=Release for release)
	$(XCODEBUILD) build

test: ## Run the RutaKit unit tests
	cd $(PACKAGE_DIR) && swift test --quiet

run: build ## Build, install as /Applications/Ruta Dev.app, quit any running Ruta, and launch it
	-@$(call quit_app,$(BUNDLE_ID_Release))
	-@$(call quit_app,$(BUNDLE_ID_Debug))
	rm -rf "$(INSTALLED_APP)"
	ditto "$(APP_PATH)" "$(INSTALLED_APP)"
	open "$(INSTALLED_APP)"

install: ## Build Release and install it as /Applications/Ruta.app
	$(MAKE) run CONFIG=Release

release: ## Build the Ruta.zip people download, in .build/release (see docs/RELEASING.md)
	Scripts/release.sh

# The page's images already live elsewhere in the repo, so they're gathered here
# instead of kept twice. The website's workflow runs this too.
site: ## Put the website together in .build/site (open index.html to preview it)
	rm -rf .build/site
	mkdir -p .build/site
	cp site/index.html site/install.sh .build/site/
	cp docs/images/onboarding.png .build/site/
	cp App/Assets.xcassets/AppIcon.appiconset/icon_256x256@2x.png .build/site/icon.png
	cp App/Assets.xcassets/AppIcon.appiconset/icon_32x32@2x.png .build/site/favicon.png

e2e: ## Tile a real desktop with Ruta Dev and check the result (takes focus briefly)
	Scripts/e2e/run.sh

e2e-test: ## Unit-test the end-to-end checks on sample dumps (touches no desktop)
	cd Scripts/e2e && swift test --quiet

# How long `make profile` records: make profile PROFILE_TIME=2m
PROFILE_TIME ?= 30s

profile: ## Record Ruta Dev in Instruments while you use it (30 s), then open the trace
	Scripts/profile.sh $(PROFILE_TIME)

format: ## Format every Swift file in place
	swift format --in-place --recursive --parallel App $(PACKAGE_DIR)/Sources $(PACKAGE_DIR)/Tests $(PACKAGE_DIR)/Package.swift

lint: ## Check formatting and style rules
	swift format lint --strict --recursive --parallel App $(PACKAGE_DIR)/Sources $(PACKAGE_DIR)/Tests $(PACKAGE_DIR)/Package.swift

clean: ## Delete build products and the generated project
	rm -rf .build $(PACKAGE_DIR)/.build $(PROJECT)
