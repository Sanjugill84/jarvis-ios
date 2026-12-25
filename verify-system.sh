#!/bin/bash
# verify-system.sh — Verify JARVIS AGI infrastructure
# Tests: model connectivity, MCP, AGI, iPhone USB, Tailscale

set -euo pipefail

PASS=0
FAIL=0

pass() { echo "  [PASS] $1"; PASS=$((PASS+1)); }
fail() { echo "  [FAIL] $1"; FAIL=$((FAIL+1)); }

echo "============================================"
echo "  JARVIS AGI System Verification"
echo "  $(date)"
echo "============================================"
echo ""

# 1. Model connectivity (Nemotron 3.5 Super VL)
echo "--- 1. Model Connectivity ---"
if grep -q "nemotron-3.5-super-vl-120b-a12b" /home/sanju/.hermes/profiles/nemotron3ultra/config.yaml 2>/dev/null; then
    pass "Nemotron 3.5 Super VL configured as default model in Hermes"
else
    fail "Nemotron 3.5 Super VL not found in Hermes config"
fi

if grep -q "nemotron-3.5-super-vl-120b-a12b" /home/sanju/.hermes/profiles/nemotron3ultra/provider_models_cache.json 2>/dev/null; then
    pass "Nemotron 3.5 Super VL available in NVIDIA provider cache"
else
    fail "Nemotron 3.5 Super VL not in provider cache"
fi

# 2. Hermes gateway
echo ""
echo "--- 2. Hermes Gateway ---"
if curl -s -m 5 http://100.83.76.48:8642/health > /dev/null 2>&1; then
    pass "Hermes gateway health endpoint reachable (port 8642)"
else
    fail "Hermes gateway not reachable"
fi

# 3. jarvis-mcp server + REST bridge
echo ""
echo "--- 3. JARVIS MCP Server (port 8765) + REST Bridge (port 8766) ---"
TOKEN=$(grep '^JARVIS_AGENT_TOKEN=' /home/sanju/jarvis-agent/.env 2>/dev/null | cut -d= -f2-)
if curl -s -m 5 -H "Authorization: Bearer $TOKEN" http://127.0.0.1:8765/health 2>/dev/null | grep -q '"status":"ok"'; then
    pass "jarvis-mcp health endpoint OK (port 8765)"
else
    fail "jarvis-mcp health endpoint failed (port 8765)"
fi

if curl -s -m 5 http://127.0.0.1:8766/health 2>/dev/null | grep -q '"status":"ok"'; then
    pass "MCP REST bridge health endpoint OK (port 8766)"
else
    fail "MCP REST bridge health endpoint failed (port 8766) — start with: cd ~/jarvis-mcp && python3 rest_bridge.py"
fi

if curl -s -m 5 -X POST http://127.0.0.1:8766/mcp/call -H "Content-Type: application/json" -H "Authorization: Bearer $TOKEN" -d '{"tool":"kali_health"}' 2>/dev/null | grep -q '"success":true'; then
    pass "MCP REST bridge kali_health call OK"
else
    fail "MCP REST bridge kali_health call failed"
fi

if curl -s -m 5 http://100.83.76.48:8766/health 2>/dev/null | grep -q '"status":"ok"'; then
    pass "MCP REST bridge reachable via Tailscale (100.83.76.48:8766)"
else
    fail "MCP REST bridge not reachable via Tailscale"
fi

if curl -s -m 5 --insecure https://kali.tail11a785.ts.net/health 2>/dev/null | grep -q '"status":"ok"'; then
    pass "MCP REST bridge reachable via Tailscale HTTPS Serve (kali.tail11a785.ts.net)"
else
    fail "MCP REST bridge not reachable via Tailscale HTTPS Serve"
fi

if curl -s -m 5 --insecure -H "Authorization: Bearer $TOKEN" https://kali.tail11a785.ts.net/mcp/tools 2>/dev/null | grep -q '"tools"'; then
    pass "MCP tools list via HTTPS Serve with auth"
else
    fail "MCP tools list via HTTPS Serve failed"
fi

if curl -s -m 5 --insecure -X POST https://kali.tail11a785.ts.net/mcp/call -H "Content-Type: application/json" -H "Authorization: Bearer $TOKEN" -d '{"tool":"kali_health"}' 2>/dev/null | grep -q '"success":true'; then
    pass "MCP kali_health via HTTPS Serve with auth"
else
    fail "MCP kali_health via HTTPS Serve failed"
fi

if curl -s -m 5 --insecure -X POST https://kali.tail11a785.ts.net/mcp/call -H "Content-Type: application/json" -H "Authorization: Bearer $TOKEN" -d '{"tool":"kali_tasks"}' 2>/dev/null | grep -q '"success":true'; then
    pass "MCP kali_tasks via HTTPS Serve with auth"
else
    fail "MCP kali_tasks via HTTPS Serve failed"
fi

if curl -s -m 5 -o /dev/null -w "%{http_code}" -H "Authorization: Bearer wrongtoken" http://127.0.0.1:8766/mcp/tools 2>/dev/null | grep -q "401"; then
    pass "MCP REST bridge rejects invalid token (401)"
else
    fail "MCP REST bridge does not reject invalid token"
fi

# 4. jarvis-agi project
echo ""
echo "--- 4. JARVIS AGI Python Project ---"
cd /home/sanju/jarvis-agi
if PYTHONPATH=src python3 -m jarvis health 2>/dev/null | grep -q '"status".*"ok"'; then
    pass "jarvis-agi health check OK"
else
    fail "jarvis-agi health check failed"
fi

if PYTHONPATH=src python3 -m jarvis memory remember verify_test ok 2>/dev/null | grep -q '"status"'; then
    pass "jarvis-agi memory write OK"
else
    fail "jarvis-agi memory write failed"
fi

if PYTHONPATH=src python3 -m jarvis eval 2>/dev/null | grep -q '"status": "PASS"'; then
    pass "jarvis-agi evaluation suite PASS"
else
    fail "jarvis-agi evaluation suite failed"
fi

# 5. iPhone USB
echo ""
echo "--- 5. iPhone USB Connection ---"
if idevice_id -l 2>/dev/null | grep -q '.'; then
    DEVICE=$(idevice_id -l | head -1)
    pass "iPhone detected via USB: $DEVICE"
    if ideviceinfo -u "$DEVICE" 2>/dev/null | grep -q 'ProductVersion: 26.6'; then
        pass "iPhone running iOS 26.6"
    else
        fail "iPhone iOS version not 26.6 (or unreadable)"
    fi
else
    fail "No iPhone detected via USB"
fi

# Check iOS build tools
echo ""
echo "--- 6. iOS Build Tools ---"
if command -v xcodebuild &> /dev/null; then
    pass "xcodebuild available (macOS)"
else
    fail "xcodebuild not available (Kali Linux — need macOS for iOS build)"
fi

if command -v ideviceinstaller &> /dev/null; then
    pass "ideviceinstaller available for USB install"
else
    fail "ideviceinstaller not available"
fi

# 7. Tailscale
echo ""
echo "--- 7. Tailscale Mesh ---"
if tailscale status 2>/dev/null | grep -q 'kali'; then
    pass "Tailscale running on this host"
else
    fail "Tailscale not running"
fi

# 8. iOS app source
echo ""
echo "--- 8. iOS App Source Code ---"
if [[ -f /home/sanju/jarvis-ios/Package.swift ]]; then
    pass "Package.swift exists"
else
    fail "Package.swift missing"
fi

if [[ -f /home/sanju/jarvis-ios/JARVISApp/Sources/JARVISApp.swift ]]; then
    pass "JARVISApp.swift exists"
else
    fail "JARVISApp.swift missing"
fi

if [[ -f /home/sanju/jarvis-ios/JARVISApp/Sources/Views/ChatView.swift ]]; then
    pass "ChatView.swift exists"
else
    fail "ChatView.swift missing"
fi

if [[ -f /home/sanju/jarvis-ios/JARVISApp/Sources/MCPClient.swift ]]; then
    pass "MCPClient.swift exists"
else
    fail "MCPClient.swift missing"
fi

if [[ -f /home/sanju/jarvis-ios/.github/workflows/build-ios.yml ]]; then
    pass "GitHub Actions macOS build workflow exists"
else
    fail "GitHub Actions workflow missing"
fi

# Summary
echo ""
echo "============================================"
echo "  Results: $PASS passed, $FAIL failed"
echo "============================================"

if [[ $FAIL -gt 0 ]]; then
    exit 1
fi
exit 0
