#!/usr/bin/env bash
# Publishes the version in pubspec.yaml, so installed apps can update to it:
#   tool/release.sh "What is new in this version"
# Raise `version:` in pubspec.yaml (both parts, such as 1.2.0+3), commit and push
# first. Run it on the computer that holds the signing key: Android refuses an
# update signed with any other key.
set -euo pipefail
cd "$(dirname "$0")/.."

NOTES=${1:?Say what is new}
SIGNER=b43913cb29ad3fa650f6dae98060ad2ecf8acbc9c24a72e4d75cf41a91b7c14e
SDK=${ANDROID_HOME:-$HOME/Android/Sdk}
export PATH="$HOME/development/flutter/bin:$PATH"

VERSION=$(sed -n 's/^version: \([0-9.]*\)+.*/\1/p' pubspec.yaml)
TAG="v$VERSION"
APK=build/app/outputs/flutter-apk/app-release.apk

fail() { echo "Stopped: $1" >&2; exit 1; }
[ -z "$(git status --porcelain)" ] || fail "commit your changes first"
git fetch -q origin
[ -n "$(git branch -r --contains HEAD)" ] || fail "push your commits first"
! gh release view "$TAG" >/dev/null 2>&1 || fail "$TAG is already published"

flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64

# No `grep -q` here: it stops reading early, which pipefail reports as an error.
TOOLS="$SDK/build-tools/$(ls "$SDK/build-tools" | sort -V | tail -1)"
"$TOOLS/apksigner" verify --print-certs "$APK" 2>/dev/null | grep "SHA-256 digest: $SIGNER" >/dev/null ||
  fail "the APK is not signed with the usual key"
"$TOOLS/aapt2" dump badging "$APK" | grep "versionName='$VERSION'" >/dev/null ||
  fail "the APK has the wrong version"

cp "$APK" "build/steps-$VERSION.apk"
gh release create "$TAG" "build/steps-$VERSION.apk" --target "$(git rev-parse HEAD)" \
  --title "Steps $VERSION" --notes "$NOTES"
