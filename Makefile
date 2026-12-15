# Makefile for SpeakType

.PHONY: help ensure-whisper build clean clean-dev test coverage lint format run run-dev run-release release setup logs logs-live logs-errors logs-export install uninstall reinstall

# scripts/build-release.sh owns the Release build and where its product lands.
# Every consumer below refers to this exact product instead of guessing among
# Xcode caches.
RELEASE_APP_PATH := $(shell scripts/build-release.sh --app-path)
RELEASE_PRODUCTS_PATH := $(dir $(RELEASE_APP_PATH))

# Signing has to happen where the identity can be reached, which on the headless
# Mac mini is not the shell make runs in (see scripts/signing-session.sh).
XCODEBUILD := scripts/signing-session.sh xcodebuild

# Default target
help:
	@echo "SpeakType - Available commands:"
	@echo ""
	@echo "Development:"
	@echo "  make setup         - Initial project setup"
	@echo "  make build         - Build the project (Debug)"
	@echo "  make run           - Run the application"
	@echo "  make run-dev       - Build and run SpeakType-Dev.app"
	@echo "  make clean         - Clean build artifacts"
	@echo "  make clean-dev     - 🧹 Clean ALL app data & permissions (fresh start)"
	@echo "  make xcode         - Open in Xcode"
	@echo "  make install       - Install SpeakType to /Applications"
	@echo "  make uninstall     - Fully uninstall (no rebuild)"
	@echo "  make reinstall     - Uninstall then install again"
	@echo ""
	@echo "Testing:"
	@echo "  make test          - Run all tests"
	@echo "  make test-unit     - Run unit tests only"
	@echo "  make test-ui       - Run UI tests only"
	@echo "  make coverage      - Run unit tests with code coverage report"
	@echo ""
	@echo "Distribution:"
	@echo "  make release        - 🏷️  Bump (inferred from commits), PR to main, tag (BUMP= / VERSION= / DRY_RUN=1)"
	@echo "  make run-release    - Run the last Release build locally"
	@echo "  make package        - Create ZIP package (unsigned)"
	@echo "  make dmg            - Create DMG installer (unsigned)"
	@echo ""
	@echo "Code Quality:"
	@echo "  make lint          - Run SwiftLint"
	@echo "  make format        - Format code with SwiftLint"
	@echo ""
	@echo "Logging:"
	@echo "  make logs          - View live logs"
	@echo "  make logs-live     - Stream live logs (alias)"
	@echo "  make logs-errors   - View recent errors"
	@echo "  make logs-export   - Export last 24h logs to Desktop"

# Project setup
setup:
	@echo "Setting up project..."
	@which swiftlint > /dev/null || echo "⚠️  SwiftLint not installed. Install with: brew install swiftlint"
	@bash scripts/fetch-whisper-xcframework.sh
	@echo "✅ Setup complete!"

# The vendored binary is intentionally gitignored, so make-driven builds fetch
# it automatically on a fresh checkout. The script is a no-op when it exists.
ensure-whisper:
	@bash scripts/fetch-whisper-xcframework.sh

# Stamp BuildInfo.swift with the current compile timestamp
stamp-build-info:
	@TIMESTAMP=$$(date '+%b %d %H:%M:%S'); \
	echo "// Auto-generated — do not edit manually." > speaktype/Constants/BuildInfo.swift; \
	echo "let buildTimestamp = \"$$TIMESTAMP\"" >> speaktype/Constants/BuildInfo.swift

# Build the project
build: ensure-whisper stamp-build-info
	@echo "Building SpeakType..."
	$(XCODEBUILD) -scheme speaktype -configuration Debug build

# Build for release
build-release:
	@echo "Building SpeakType (Release)..."
	@scripts/build-release.sh

# Run release build
run-release:
	@echo "Running SpeakType (Release)..."
	@if [ ! -d "$(RELEASE_APP_PATH)" ]; then \
		echo "❌ Error: No Make-built Release app found. Run 'make build-release' first."; \
		exit 1; \
	fi; \
	echo "✅ Running App at: $(RELEASE_APP_PATH)"; \
	open "$(RELEASE_APP_PATH)"

# Run the application
run: ensure-whisper stamp-build-info
	@echo "Running SpeakType..."
	@$(XCODEBUILD) -scheme speaktype -configuration Debug build 2>&1 | grep -E "(error:|BUILD)" || true
	@open $$(find ~/Library/Developer/Xcode/DerivedData/speaktype-*/Build/Products/Debug -name "speaktype.app" -type d | head -1)

# Run the current checkout as a separate dev app identity
run-dev: stamp-build-info
	@./scripts/run-dev.sh

# Run all tests
test: ensure-whisper
	@echo "Running tests..."
	$(XCODEBUILD) test -scheme speaktype -destination 'platform=macOS'

# Run unit tests only
test-unit: ensure-whisper
	@echo "Running unit tests..."
	$(XCODEBUILD) test -scheme speaktype -destination 'platform=macOS' -only-testing:speaktypeTests

# Run UI tests only
test-ui: ensure-whisper
	@echo "Running UI tests..."
	$(XCODEBUILD) test -scheme speaktype -destination 'platform=macOS' -only-testing:speaktypeUITests

# Run unit tests with code coverage and print a per-file report for the app target
COVERAGE_RESULT := /tmp/speaktype-coverage.xcresult
coverage: ensure-whisper
	@echo "Running unit tests with coverage..."
	@rm -rf $(COVERAGE_RESULT)
	$(XCODEBUILD) test -scheme speaktype -destination 'platform=macOS' \
		-enableCodeCoverage YES -resultBundlePath $(COVERAGE_RESULT) \
		-only-testing:speaktypeTests
	@echo ""
	@echo "=== Coverage by target ==="
	@xcrun xccov view --report --only-targets $(COVERAGE_RESULT)
	@echo ""
	@echo "=== speaktype.app per-file (Views excluded; sorted ascending) ==="
	@xcrun xccov view --report --files-for-target speaktype.app $(COVERAGE_RESULT) \
		| grep '\.swift ' | grep -v '/Views/' \
		| awk '{file=$$2; sub(".*/", "", file); printf "%8s %14s  %s\n", $$(NF-1), $$NF, file}' \
		| sort -n

# Run SwiftLint
lint:
	@echo "Running SwiftLint..."
	@which swiftlint > /dev/null && swiftlint || echo "⚠️  SwiftLint not installed"

# Auto-fix SwiftLint issues
format:
	@echo "Formatting code with SwiftLint..."
	@which swiftlint > /dev/null && swiftlint --fix || echo "⚠️  SwiftLint not installed"

# Clean build artifacts
clean:
	@echo "Cleaning build artifacts..."
	$(XCODEBUILD) clean -scheme speaktype
	rm -rf build/
	rm -rf DerivedData/

# Clean all app data and permissions (for fresh development testing)
clean-dev:
	@echo "🧹 Running development cleanup..."
	@./scripts/clean-dev.sh

# Archive the application
archive: ensure-whisper
	@echo "Archiving SpeakType..."
	$(XCODEBUILD) archive -scheme speaktype -archivePath build/speaktype.xcarchive

# Package for distribution (ZIP)
package:
	@echo "📦 Packaging SpeakType for distribution..."
	@make build-release
	@mkdir -p dist
	@rm -f dist/SpeakType.zip
	@cd "$(RELEASE_PRODUCTS_PATH)" && zip -r "$(CURDIR)/dist/SpeakType.zip" speaktype.app
	@echo "✅ Created dist/SpeakType.zip"
	@ls -lh dist/SpeakType.zip

# Create DMG (requires create-dmg: brew install create-dmg)
dmg:
	@echo "💿 Creating DMG installer..."
	@make build-release
	@mkdir -p dist
	@rm -f dist/SpeakType.dmg
	@# Use the product from the controlled Release build above.
	@if [ ! -d "$(RELEASE_APP_PATH)" ]; then \
		echo "❌ Error: Expected Release app at $(RELEASE_APP_PATH)"; \
		exit 1; \
	fi; \
	echo "✅ Using App at: $(RELEASE_APP_PATH)"; \
	if [ ! -f "dmg-assets/dmg-background.png" ]; then \
		echo "Creating background with arrow..."; \
		cd dmg-assets && python3 create-background.py 2>/dev/null || ./create-background.sh 2>/dev/null || echo "Using default"; \
		cd ..; \
	fi; \
	create-dmg \
		--volname "SpeakType" \
		--volicon "speaktype/Assets.xcassets/AppIcon.appiconset/icon_512x512.png" \
		--background "dmg-assets/dmg-background.png" \
		--window-pos 200 120 \
		--window-size 660 400 \
		--icon-size 160 \
		--icon "speaktype.app" 180 170 \
		--hide-extension "speaktype.app" \
		--app-drop-link 480 170 \
		"dist/SpeakType.dmg" \
		"$(RELEASE_APP_PATH)"
	@echo "✅ Created dist/SpeakType.dmg"
	@ls -lh dist/SpeakType.dmg

# Cut a release: bump version, land it on main via PR, then tag.
# A tag is the release — no notarized DMG (the app is self-signed for local use).
# The bump level comes from the Conventional Commit subjects since the last tag:
# feat! / BREAKING CHANGE → major, feat → minor, everything else → patch.
#   make release                  # inferred bump
#   make release BUMP=minor       # force major / minor / patch
#   make release VERSION=1.2.3    # pin an exact version
#   make release DRY_RUN=1        # print the plan, change nothing
release:
	@./scripts/release.sh $(if $(VERSION),$(VERSION),$(BUMP)) $(if $(DRY_RUN),--dry-run,)

# Generate documentation
docs:
	@echo "Generating documentation..."
	@which jazzy > /dev/null && jazzy || echo "⚠️  Jazzy not installed. Install with: gem install jazzy"

# Open in Xcode
xcode:
	@echo "Opening in Xcode..."
	open speaktype.xcodeproj

# Install to /Applications
install:
	@echo "📦 Installing SpeakType to /Applications..."
	@make build-release
	@if [ ! -d "$(RELEASE_APP_PATH)" ]; then \
		echo "❌ Error: Expected Release app at $(RELEASE_APP_PATH)"; \
		exit 1; \
	fi; \
	echo "✅ Installing App from: $(RELEASE_APP_PATH)"; \
	rm -rf /Applications/SpeakType.app 2>/dev/null || true; \
	ditto "$(RELEASE_APP_PATH)" /Applications/SpeakType.app; \
	echo "✅ Installed to /Applications/SpeakType.app"

# Full uninstall - removes ALL data and permissions
uninstall:
	@echo "🗑️  Uninstalling SpeakType completely..."
	@pkill -9 speaktype 2>/dev/null || true
	@echo "   Killed running app"
	@tccutil reset Accessibility com.mggarofalo.speaktype 2>/dev/null || true
	@tccutil reset Microphone com.mggarofalo.speaktype 2>/dev/null || true
	@echo "   Reset accessibility & microphone permissions"
	@defaults delete com.mggarofalo.speaktype 2>/dev/null || true
	@rm -rf ~/Library/Application\ Support/SpeakType 2>/dev/null || true
	@rm -rf ~/Library/Preferences/com.mggarofalo.speaktype.plist 2>/dev/null || true
	@rm -rf ~/Library/Caches/com.mggarofalo.speaktype 2>/dev/null || true
	@rm -rf ~/Library/Saved\ Application\ State/com.mggarofalo.speaktype.savedState 2>/dev/null || true
	@echo "   Removed app data and preferences"
	@rm -rf ~/Library/Developer/Xcode/DerivedData/speaktype-* 2>/dev/null || true
	@echo "   Cleared Xcode build cache"
	@rm -rf /Applications/speaktype.app /Applications/SpeakType.app 2>/dev/null || true
	@echo "   Removed installed app"
	@echo "✅ Uninstall complete!"

# Reinstall - uninstall then install
reinstall:
	@echo "🔁 Reinstalling SpeakType..."
	@make uninstall
	@make install

# Quick rebuild - keeps data, just rebuilds and runs
rebuild:
	@echo "🔄 Rebuilding SpeakType (keeping data)..."
	@pkill -9 speaktype 2>/dev/null || true
	@make run

# LOGGING COMMANDS

# View live logs
logs:
	@echo "📱 Streaming SpeakType logs (Ctrl+C to stop)..."
	@echo "Tip: Run 'make run' in another terminal first"
	@echo ""
	log stream --predicate 'process == "speaktype"' --level debug --style compact

# Alias for logs
logs-live: logs

# View recent errors
logs-errors:
	@echo "❌ Recent SpeakType errors (last hour)..."
	@log show --predicate 'process == "speaktype" AND messageType == error' --last 1h --style compact || echo "No errors found"

# View recent logs (last 30 minutes)
logs-recent:
	@echo "📝 Recent SpeakType logs (last 30 minutes)..."
	@log show --predicate 'process == "speaktype"' --last 30m --style compact

# Export logs to Desktop
logs-export:
	@echo "💾 Exporting logs to Desktop..."
	@mkdir -p ~/Desktop/SpeakType_Logs
	@log show --predicate 'process == "speaktype"' --last 1d > ~/Desktop/SpeakType_Logs/app_logs_$(shell date +%Y%m%d_%H%M%S).txt
	@echo "System: $(shell sw_vers -productVersion)" > ~/Desktop/SpeakType_Logs/system_info.txt
	@echo "Date: $(shell date)" >> ~/Desktop/SpeakType_Logs/system_info.txt
	@echo "✅ Logs exported to ~/Desktop/SpeakType_Logs/"
	@open ~/Desktop/SpeakType_Logs/

# Open Console.app filtered to SpeakType
logs-console:
	@echo "Opening Console.app..."
	@open -a Console
