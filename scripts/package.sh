#!/bin/bash
# package.sh — build a release of EPS Viewer that runs on other Macs.
#
# Usage: scripts/package.sh            (or: make package)
#
# Archives a universal Release build, signs it with your Developer ID, has Apple
# notarize it, staples the ticket and zips it:
#
#   build/release/EPS-Viewer-<version>.zip   (+ .sha256)
#
# Publishing the zip as a GitHub Release is a separate step (make publish).
#
# One-time setup:
#   1. Developer ID certificate: Xcode > Settings > Accounts > your team >
#      Manage Certificates… > + > Developer ID Application.
#   2. Notarization credentials, stored in the keychain as "epsviewer-notary":
#        xcrun notarytool store-credentials epsviewer-notary \
#            --apple-id YOUR_APPLE_ID --team-id U62T444BU5
#      It asks for an app-specific password (create one at account.apple.com >
#      Sign-In and Security > App-Specific Passwords).

set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

profile=${NOTARY_PROFILE:-epsviewer-notary}
team=$(sed -n 's/^ *DEVELOPMENT_TEAM: *//p' project.yml | head -1 | tr -d '"')
version=$(sed -n 's/^ *MARKETING_VERSION: *//p' project.yml | head -1 | tr -d '"')
out=build/release
archive=$out/EPSViewer.xcarchive
export_dir=$out/export
app="$export_dir/EPS Viewer.app"
zip=$out/EPS-Viewer-$version.zip

step() { printf '\n==> %s\n' "$1"; }
die() { printf 'error: %s\n' "$1" >&2; exit 1; }

step "Preflight"
[ -n "$team" ] || die "DEVELOPMENT_TEAM not found in project.yml"
[ -n "$version" ] || die "MARKETING_VERSION not found in project.yml"
security find-identity -v -p codesigning | grep -q "Developer ID Application" \
    || die "no Developer ID Application certificate (see the setup notes at the top of this script)"
xcrun notarytool history --keychain-profile "$profile" >/dev/null 2>&1 \
    || die "no notarization credentials named '$profile' (see the setup notes at the top of this script)"
echo "EPS Viewer $version, team $team"

step "Archive (universal Release build)"
rm -rf "$out"
mkdir -p "$out"
make -s project
xcodebuild -project EPSViewer.xcodeproj -scheme EPSViewer -configuration Release \
    -archivePath "$archive" -derivedDataPath "$out/DerivedData" -allowProvisioningUpdates \
    ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
    archive -quiet

step "Export, signed with Developer ID"
cat > "$out/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key><string>developer-id</string>
    <key>teamID</key><string>$team</string>
    <key>signingStyle</key><string>automatic</string>
</dict>
</plist>
EOF
xcodebuild -exportArchive -archivePath "$archive" -exportPath "$export_dir" \
    -exportOptionsPlist "$out/ExportOptions.plist" -allowProvisioningUpdates -quiet

step "Check the bundle"
scripts/check-bundle.sh "$app"
# (Capture first: with pipefail, grep -q closing the pipe early would count as a failure.)
archs=$(lipo -archs "$app/Contents/MacOS/EPS Viewer")
[[ $archs == *x86_64* && $archs == *arm64* ]] || die "app is not universal ($archs)"
signature=$(codesign -dvv "$app" 2>&1)
[[ $signature == *"Authority=Developer ID Application"* ]] || die "not signed with Developer ID"

step "Notarize (usually a few minutes)"
ditto -c -k --keepParent "$app" "$out/notarize.zip"
xcrun notarytool submit "$out/notarize.zip" --keychain-profile "$profile" --wait
rm "$out/notarize.zip"

step "Staple and zip"
xcrun stapler staple "$app"
spctl --assess --type execute -vv "$app"
ditto -c -k --keepParent "$app" "$zip"
shasum -a 256 "$zip" | tee "$zip.sha256"

step "Unregister the release copies"
# macOS registers every copy of the app it sees, and Finder would then prefer these
# copies' extensions over the development build's (losing the user's Quick Action choices).
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
find "$out" -name "EPS Viewer.app" -type d -prune | while IFS= read -r copy; do
    for extension in "$copy"/Contents/PlugIns/*.appex; do pluginkit -r "$extension" 2>/dev/null || true; done
    "$lsregister" -u "$copy" 2>/dev/null || true
done

step "Done"
echo "$zip"
