#!/bin/zsh
# Builds build/Nubloo.app (release), signed with the local "TwoDots Dev" certificate if there is one, else ad hoc.
#   scripts/build-app.sh         build
#   scripts/build-app.sh --run   build, then quit the running copy and open the new one
set -euo pipefail
cd "${0:A:h}/.."
APP=build/Nubloo.app
swift build -c release --product Nubloo
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Nubloo "$APP/Contents/MacOS/Nubloo"
sed "s/__VERSION__/$(cat VERSION)/g" Resources/Info.plist > "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"   # drawn by design/make-icon.swift
# What plays in any app or browser: a small library /usr/bin/perl loads (see Resources/NowPlayingHelper.m).
clang -dynamiclib -fobjc-arc -O2 -arch arm64 -mmacosx-version-min=14.0 -framework AppKit \
  Resources/NowPlayingHelper.m -o "$APP/Contents/Resources/NowPlaying.dylib"
ID=-; if security find-identity -p codesigning | grep -q '"TwoDots Dev"'; then ID="TwoDots Dev"; fi
codesign --force --sign "$ID" "$APP/Contents/Resources/NowPlaying.dylib"
codesign --force --options runtime --timestamp=none --entitlements Resources/App.entitlements --sign "$ID" "$APP"
echo "Built $APP"
if [[ "${1:-}" == "--run" ]]; then pkill -x Nubloo 2>/dev/null && sleep 1 || true; open -g "$APP"; fi
