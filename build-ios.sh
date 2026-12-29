#!/bin/bash
# build-ios.sh — Build JARVIS AGI iOS app on macOS
# Usage: ./build-ios.sh [--sign] [--install]
#
# Requires: macOS with Xcode, Apple Developer account (or free Apple ID)
#           iPhone connected via USB for --install

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# This script lives inside the jarvis-ios repo root, so the project is
# $SCRIPT_DIR itself (the old "$SCRIPT_DIR/jarvis-ios" resolved to a
# nonexistent nested jarvis-ios/ directory and broke `cd` + `swift package resolve`).
IOS_PROJECT="$SCRIPT_DIR"
BUILD_DIR="$IOS_PROJECT/build"
SIGN=${SIGN:-false}
INSTALL=${INSTALL:-false}

echo "=== JARVIS AGI iOS Build Script ==="
echo "Project: $IOS_PROJECT"
echo ""

# Step 1: Verify Xcode
if ! command -v xcodebuild &> /dev/null; then
    echo "ERROR: xcodebuild not found. Install Xcode from the Mac App Store."
    exit 1
fi
echo "Xcode: $(xcodebuild -version | head -1)"

# Step 2: Verify iPhone connected (if --install)
if [[ "$INSTALL" == "true" ]]; then
    if ! command -v idevice_id &> /dev/null; then
        echo "ERROR: idevice_id not found. Install libimobiledevice: brew install libimobiledevice"
        exit 1
    fi
    DEVICE=$(idevice_id -l 2>/dev/null | head -1)
    if [[ -z "$DEVICE" ]]; then
        echo "ERROR: No iPhone detected via USB. Connect your iPhone and trust this computer."
        exit 1
    fi
    echo "iPhone detected: $DEVICE"
    ideviceinfo -u "$DEVICE" 2>/dev/null | grep -E 'ProductName|ProductVersion' || true
fi

# Step 3: Resolve Swift packages
echo ""
echo "--- Resolving Swift packages ---"
cd "$IOS_PROJECT"
swift package resolve

# Step 4: Build
echo ""
echo "--- Building JARVISApp ---"
swift build -c release --target JARVISApp

# Step 5: Generate Xcode project and archive
echo ""
echo "--- Generating Xcode project ---"
swift package generate-xcodeproj

echo ""
echo "--- Archiving for iOS device ---"
xcodebuild -scheme JARVISApp \
    -configuration Release \
    -sdk iphoneos \
    -destination 'generic/platform=iOS' \
    -archivePath "$BUILD_DIR/JARVISApp.xcarchive" \
    archive

# Step 6: Export .ipa
echo ""
echo "--- Exporting .ipa ---"
mkdir -p "$BUILD_DIR/export"
xcodebuild -exportArchive \
    -archivePath "$BUILD_DIR/JARVISApp.xcarchive" \
    -exportOptionsPlist "$IOS_PROJECT/ExportOptions.plist" \
    -exportPath "$BUILD_DIR/export"

IPA_PATH=$(ls "$BUILD_DIR/export"/*.ipa 2>/dev/null | head -1)
if [[ -z "$IPA_PATH" ]]; then
    echo "ERROR: No .ipa produced. Check build logs."
    exit 1
fi
echo "Built: $IPA_PATH"

# Step 7: Install via USB (if requested)
if [[ "$INSTALL" == "true" ]]; then
    echo ""
    echo "--- Installing on iPhone via USB ---"
    if ! command -v ideviceinstaller &> /dev/null; then
        echo "ERROR: ideviceinstaller not found. Install: brew install libimobiledevice"
        exit 1
    fi
    ideviceinstaller -u "$DEVICE" -i "$IPA_PATH"
    echo "Install complete. Launch JARVIS AGI from your home screen."
fi

echo ""
echo "=== Build complete ==="
echo "IPA: $IPA_PATH"
