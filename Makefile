# EPS Viewer — build helpers.
#   make            build Ghostscript (first time only), generate the project, build Debug
#   make test       run the unit tests
#   make check      check the built app's structure, Info.plist keys, entitlements, signature
#   make release    Release build
#   make register   register the built app's Quick Look extensions and reset Quick Look
#   make clean      remove Xcode build products (keeps the Ghostscript build)

DERIVED   = build/DerivedData
APP_DEBUG = $(DERIVED)/Build/Products/Debug/EPS Viewer.app
GS_LIB    = Vendor/ghostscript/lib/libgs.a
LSREGISTER = /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

# Set SIGN=adhoc to build without a developer certificate (local testing only).
ifeq ($(SIGN),adhoc)
SIGN_FLAGS = CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=
else
SIGN_FLAGS = -allowProvisioningUpdates
endif

.PHONY: all debug release project register clean test check package publish

all: debug

$(GS_LIB):
	scripts/build-ghostscript.sh

# Regenerated on every build (about a second): picks up new source files too.
project:
	xcodegen generate --quiet

debug: $(GS_LIB) project
	xcodebuild -project EPSViewer.xcodeproj -scheme EPSViewer -configuration Debug \
		-derivedDataPath $(DERIVED) $(SIGN_FLAGS) build

release: $(GS_LIB) project
	xcodebuild -project EPSViewer.xcodeproj -scheme EPSViewer -configuration Release \
		-derivedDataPath $(DERIVED) $(SIGN_FLAGS) build

test: $(GS_LIB) project
	xcodebuild -project EPSViewer.xcodeproj -scheme EPSViewer -destination 'platform=macOS' \
		-derivedDataPath $(DERIVED) $(SIGN_FLAGS) test

check:
	scripts/check-bundle.sh "$(APP_DEBUG)"

register:
	# macOS caches app icons by the bundle's date, which rebuilding does not change.
	touch "$(APP_DEBUG)"
	$(LSREGISTER) -f -R "$(APP_DEBUG)"
	pluginkit -a "$(APP_DEBUG)/Contents/PlugIns/EPSPreview.appex" \
	             "$(APP_DEBUG)/Contents/PlugIns/EPSThumbnail.appex" \
	             "$(APP_DEBUG)/Contents/PlugIns/ConvertAction.appex" \
	             "$(APP_DEBUG)/Contents/PlugIns/RepairAction.appex"
	# Drop Quick Look's cached extension records (stale after a clean rebuild).
	qlmanage -r >/dev/null 2>&1; qlmanage -r cache >/dev/null 2>&1

# Signed with Developer ID, notarized and zipped, for other Macs (see scripts/package.sh).
package: $(GS_LIB)
	scripts/package.sh

VERSION := $(shell sed -n 's/^ *MARKETING_VERSION: *//p' project.yml | head -1 | tr -d '"')
RELEASE_ZIP := build/release/EPS-Viewer-$(VERSION).zip

# Publishes the packaged zip as a GitHub Release tagged v$(VERSION).
publish:
	@test -f "$(RELEASE_ZIP)" || { echo "Run make package first"; exit 1; }
	gh release create "v$(VERSION)" "$(RELEASE_ZIP)" "$(RELEASE_ZIP).sha256" \
		--title "EPS Viewer $(VERSION)" \
		--notes "Download EPS-Viewer-$(VERSION).zip below, unzip it and move EPS Viewer to Applications. Requires macOS 14 or later, Apple silicon or Intel. See Installing in the README for the one-time setup (default viewer, Finder Quick Actions)."

clean:
	rm -rf $(DERIVED)
