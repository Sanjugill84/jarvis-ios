#!/bin/bash
# install-ios.sh — Install JARVIS AGI .ipa on iPhone via USB
# Usage: ./install-ios.sh [path/to/JARVISApp.ipa]
#
# Requires: libimobiledevice (ideviceinstaller, idevice_id)
#           iPhone connected via USB and trusted

set -euo pipefail

IPA_PATH="${1:-}"

if [[ -z "$IPA_PATH" ]]; then
    # Find the most recent .ipa in build/export
    IPA_PATH=$(ls -t /home/sanju/jarvis-ios/build/export/*.ipa 2>/dev/null | head -1)
fi

if [[ -z "$IPA_PATH" || ! -f "$IPA_PATH" ]]; then
    echo "ERROR: No .ipa file found. Build first with build-ios.sh or specify path."
    echo "Usage: $0 [path/to/JARVISApp.ipa]"
    exit 1
fi

echo "=== JARVIS AGI iOS Install ==="
echo "IPA: $IPA_PATH"

# Detect device
DEVICE=$(idevice_id -l 2>/dev/null | head -1)
if [[ -z "$DEVICE" ]]; then
    echo "ERROR: No iPhone detected via USB."
    echo "1. Connect your iPhone via USB"
    echo "2. On the iPhone, tap 'Trust' when prompted"
    echo "3. Enter your passcode if required"
    echo "4. Re-run this script"
    exit 1
fi

echo "Device UDID: $DEVICE"
ideviceinfo -u "$DEVICE" 2>/dev/null | grep -E 'ProductName|ProductVersion|DeviceName' || true

# Check if app is already installed (for upgrade)
APP_ID="com.sanju.jarvis.agi"
if ideviceinstaller -u "$DEVICE" -l 2>/dev/null | grep -q "$APP_ID"; then
    echo "App already installed. Upgrading..."
    ideviceinstaller -u "$DEVICE" -U "$IPA_PATH"
else
    echo "Installing fresh..."
    ideviceinstaller -u "$DEVICE" -i "$IPA_PATH"
fi

echo ""
echo "=== Install complete ==="
echo "Launch 'JARVIS AGI' from your home screen."
echo ""
echo "First-time setup:"
echo "1. Grant microphone permission when prompted"
echo "2. Grant local network permission for MCP/Tailscale connectivity"
echo "3. Go to Models tab to download or import a GGUF model"
echo "4. Go to Settings > MCP to connect to your JARVIS MCP server"
echo "   (http://<laptop-tailscale-ip>:8765/mcp)"
echo "5. Start chatting!"
