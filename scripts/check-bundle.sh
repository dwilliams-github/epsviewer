#!/bin/bash
# check-bundle.sh — verify a built EPS Viewer.app is assembled correctly.
#
# Usage: scripts/check-bundle.sh "path/to/EPS Viewer.app"
#
# Catches configuration mistakes that compile fine but break at run time:
# missing components, missing Info.plist keys (e.g. XPCService), wrong
# entitlements, links to Homebrew libraries, invalid signatures.

set -u
app=${1:?usage: $0 "path/to/EPS Viewer.app"}
root=$(cd "$(dirname "$0")/.." && pwd)
failures=0
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT

pass() { printf '  ok    %s\n' "$1"; }
fail() { printf '  FAIL  %s\n' "$1"; failures=$((failures + 1)); }
check() { local what=$1; shift; if "$@" >/dev/null 2>&1; then pass "$what"; else fail "$what"; fi; }

# plist_is FILE KEYPATH EXPECTED — Info.plist value equals EXPECTED
plist_is() { [ "$(plutil -extract "$2" raw -o - "$1" 2>/dev/null)" = "$3" ]; }
plist_has() { plutil -extract "$2" raw -o - "$1" >/dev/null 2>&1 || plutil -extract "$2" json -o - "$1" >/dev/null 2>&1; }

# entitlement_is FILE KEY EXPECTED — entitlement keys contain dots, so use PlistBuddy, not plutil.
# Array elements: KEY:0
entitlement_is() { [ "$(/usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null)" = "$3" ]; }

# Entitlements of a bundle, as an XML plist file (empty file if unreadable; checks then fail).
entitlements() {
    local out="$scratch/$(basename "$1").entitlements"
    codesign -d --entitlements - --xml "$1" > "$out" 2>/dev/null
    echo "$out"
}

contents="$app/Contents"
plugins="$contents/PlugIns"
service="$contents/XPCServices/GhostscriptService.xpc"
service_name=$(sed -n 's/.*serviceName = "\(.*\)".*/\1/p' "$root/Sources/Shared/GhostscriptServiceProtocol.swift")

echo "== Components"
check "app exists" test -d "$app"
check "GSKit.framework embedded" test -d "$contents/Frameworks/GSKit.framework"
for x in EPSPreview EPSThumbnail ConvertAction RepairAction; do
    check "$x.appex embedded" test -d "$plugins/$x.appex"
done
check "GhostscriptService.xpc embedded" test -d "$service"
check "user guide bundled for the Help menu" test -s "$contents/Resources/USER.md"

echo "== Info.plist"
info="$contents/Info.plist"
check "app icon compiled" test -s "$contents/Resources/Assets.car"
check "app names its icon (CFBundleIconName = AppIcon)" plist_is "$info" CFBundleIconName AppIcon
check "About window credits name the source repository" grep -q "github.com/dwilliams-github/epsviewer" "$contents/Resources/Credits.html"
check "app declares the epsviewer URL scheme" plist_is "$info" CFBundleURLTypes.0.CFBundleURLSchemes.0 epsviewer
check "app declares document types" plist_has "$info" CFBundleDocumentTypes
group=$(plutil -extract EPSAppGroup raw -o - "$info" 2>/dev/null)
check "app names its app group ($group)" test -n "$group"
check "Quick Look preview extension point" plist_is "$plugins/EPSPreview.appex/Contents/Info.plist" NSExtension.NSExtensionPointIdentifier com.apple.quicklook.preview
check "Quick Look thumbnail extension point" plist_is "$plugins/EPSThumbnail.appex/Contents/Info.plist" NSExtension.NSExtensionPointIdentifier com.apple.quicklook.thumbnail
for pair in ConvertAction:convert RepairAction:repair; do
    x=${pair%%:*} action=${pair##*:}
    xi="$plugins/$x.appex/Contents/Info.plist"
    check "$x is a Finder action (com.apple.services)" plist_is "$xi" NSExtension.NSExtensionPointIdentifier com.apple.services
    check "$x performs '$action'" plist_is "$xi" EPSBatchAction "$action"
    check "$x uses the app's app group" plist_is "$xi" EPSAppGroup "$group"
done
si="$service/Contents/Info.plist"
check "service identifier matches serviceName in code ($service_name)" plist_is "$si" CFBundleIdentifier "$service_name"
check "service declares XPCService.ServiceType = Application" plist_is "$si" XPCService.ServiceType Application
check "service package type is XPC!" plist_is "$si" CFBundlePackageType 'XPC!'

echo "== Entitlements"
for bundle in "$app" "$plugins"/*.appex "$service"; do
    e=$(entitlements "$bundle")
    check "$(basename "$bundle") is sandboxed" entitlement_is "$e" com.apple.security.app-sandbox true
done
for bundle in "$app" "$plugins/ConvertAction.appex" "$plugins/RepairAction.appex"; do
    e=$(entitlements "$bundle")
    check "$(basename "$bundle") is in app group $group" entitlement_is "$e" com.apple.security.application-groups:0 "$group"
done
e=$(entitlements "$service")
check "service entitlements are readable" test -s "$e"
check "service has no file access" bash -c "! grep -q 'com.apple.security.files' '$e'"
check "service has no network access" bash -c "! grep -q 'com.apple.security.network' '$e'"
check "service has no app group" bash -c "! grep -q 'application-groups' '$e'"

echo "== Linking"
binaries=$(find "$app" -type f -perm +111 -path '*/MacOS/*'; find "$app" -type f -path '*.framework/Versions/A/GSKit')
check "nothing links Homebrew or /usr/local libraries" bash -c "! (echo \"$binaries\" | while IFS= read -r b; do otool -L \"\$b\"; done | grep -E '/opt/homebrew|/usr/local')"
# Debug builds contain only this Mac's architecture; Release builds are universal.
app_archs=$(lipo -archs "$contents/MacOS/EPS Viewer" 2>/dev/null)
gskit_archs=$(lipo -archs "$contents/Frameworks/GSKit.framework/Versions/A/GSKit" 2>/dev/null)
check "GSKit has the app's architectures ($app_archs)" test -n "$app_archs" -a "$app_archs" = "$gskit_archs"

echo "== Signature"
check "codesign --verify --deep --strict" codesign --verify --deep --strict "$app"
team=$(codesign -dv "$app" 2>&1 | sed -n 's/^TeamIdentifier=//p')
for bundle in "$plugins"/*.appex "$service" "$contents/Frameworks/GSKit.framework"; do
    check "$(basename "$bundle") signed by the app's team ($team)" \
        bash -c "codesign -dv '$bundle' 2>&1 | grep -q '^TeamIdentifier=$team\$'"
done

echo
if [ "$failures" -eq 0 ]; then echo "All checks passed."; else echo "$failures check(s) failed."; fi
[ "$failures" -eq 0 ]
