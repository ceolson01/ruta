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

# Sign only when a team is configured. Worktrees and fresh clones have no
# Config/Signing.xcconfig and build unsigned, which is enough to compile.
ifeq ($(wildcard Config/Signing.xcconfig),)
SIGNING := CODE_SIGNING_ALLOWED=NO
endif

XCODEBUILD = xcodebuild -quiet -project $(PROJECT) -scheme $(SCHEME) -configuration $(CONFIG) \
	-derivedDataPath $(DERIVED_DATA) -clonedSourcePackagesDirPath $(SPM_CACHE) $(SIGNING)

# Quits a running app by bundle ID without launching it if it isn't running.
quit_app = osascript -e 'if application id "$(1)" is running then tell application id "$(1)" to quit'

.DEFAULT_GOAL := help
.PHONY: help gen build test typecheck run install e2e format lint clean

help: ## List the tasks
	@grep -E '^[a-z-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-10s %s\n", $$1, $$2}'

gen: ## Generate Ruta.xcodeproj from project.yml
	$(XCODEGEN) generate --quiet --use-cache

build: gen ## Build the app (CONFIG=Debug by default, CONFIG=Release for release)
	$(XCODEBUILD) build

test: ## Run the RutaKit unit tests
	cd $(PACKAGE_DIR) && swift test --quiet

typecheck: ## Type-check the app target without Xcode (Command Line Tools fallback)
	cd $(PACKAGE_DIR) && swift build --quiet
	Scripts/typecheck-app.sh

run: build ## Build, quit any running Ruta, and launch this build
	-@$(call quit_app,$(BUNDLE_ID_Release))
	-@$(call quit_app,$(BUNDLE_ID_Debug))
	open "$(APP_PATH)"

install: ## Build Release and install it as /Applications/Ruta.app
	$(MAKE) build CONFIG=Release
	-@$(call quit_app,$(BUNDLE_ID_Release))
	rm -rf /Applications/Ruta.app
	cp -R "$(DERIVED_DATA)/Build/Products/Release/Ruta.app" /Applications/
	open /Applications/Ruta.app

e2e: ## Run the end-to-end tests against Ruta Dev
	Scripts/e2e/run.sh

format: ## Format every Swift file in place
	swift format --in-place --recursive --parallel App $(PACKAGE_DIR)/Sources $(PACKAGE_DIR)/Tests $(PACKAGE_DIR)/Package.swift

lint: ## Check formatting and style rules
	swift format lint --strict --recursive --parallel App $(PACKAGE_DIR)/Sources $(PACKAGE_DIR)/Tests $(PACKAGE_DIR)/Package.swift

clean: ## Delete build products and the generated project
	rm -rf .build $(PACKAGE_DIR)/.build $(PROJECT)
