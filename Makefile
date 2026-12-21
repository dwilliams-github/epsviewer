# EPS Viewer — build helpers.
#   make            build Ghostscript (first time only), generate the project, build Debug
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

.PHONY: all debug release project register clean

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

register:
	$(LSREGISTER) -f -R "$(APP_DEBUG)"
	pluginkit -a "$(APP_DEBUG)/Contents/PlugIns/EPSPreview.appex" \
	             "$(APP_DEBUG)/Contents/PlugIns/EPSThumbnail.appex" \
	             "$(APP_DEBUG)/Contents/PlugIns/ConvertAction.appex" \
	             "$(APP_DEBUG)/Contents/PlugIns/RepairAction.appex"
	# Drop Quick Look's cached extension records (stale after a clean rebuild).
	qlmanage -r >/dev/null 2>&1; qlmanage -r cache >/dev/null 2>&1

clean:
	rm -rf $(DERIVED)
