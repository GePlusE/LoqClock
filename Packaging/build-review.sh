#!/bin/zsh
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/.build/xcode-test"
APP_DIR="${LOQCLOCK_REVIEW_APP_PATH:-$ROOT_DIR/Artifacts/LoqClock Test.app}"
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
cd "$ROOT_DIR"
swift build --configuration debug --skip-update --scratch-path "$BUILD_DIR"
BIN_DIR="$(swift build --configuration debug --scratch-path "$BUILD_DIR" --show-bin-path)"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_DIR/LoqClock" "$APP_DIR/Contents/MacOS/LoqClock"
cp Packaging/LoqClock-Info.plist "$APP_DIR/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string com.gepluse.loqclock.review "$APP_DIR/Contents/Info.plist"
plutil -replace CFBundleDisplayName -string 'LoqClock Test' "$APP_DIR/Contents/Info.plist"
plutil -replace CFBundleName -string 'LoqClock Test' "$APP_DIR/Contents/Info.plist"
plutil -replace CFBundleVersion -string "${LOQCLOCK_REVIEW_BUILD_NUMBER:-1}" "$APP_DIR/Contents/Info.plist"
codesign --force --sign - "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"
printf 'Review app: %s\n' "$APP_DIR"
