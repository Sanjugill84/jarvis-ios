# JARVIS iPhone 17 — Native AI Machine Mission Status

**Generated:** 2026-12-28
**Updated:** 2026-12-28 (build green on CI run `52235677457` @ `aed308c`; EC2 endpoint
`https://jarvis-ec2.taildddc83.ts.net:8444`; full plan in
`docs/JARVIS_IPHONE_17_ONDEVICE_AI_PLAN.md`; see notes below correcting background-mode and
endpoint details)
**Mission:** Transform iPhone 17 into a deeply integrated personal AI machine running JARVIS

## Environment Summary

| Component | Status | Details |
|-----------|--------|---------|
| Device | iPhone 17 (iPhone18,3) | iOS 26.6, Build 23G71 |
| Pairing | Trusted & Validated | idevicepair validate → SUCCESS |
| USB | Active | usbmuxd socket active, Bus 001 Device 092 |
| Tailscale | Connected | kali: 100.126.7.47, iphone183: 100.117.106.9 |
| JARVIS iOS App | Installed | com.sanju.jarvis.agi.449LF542WH v1.0 |
| JARVIS iOS Source | Present | /home/sanju/jarvis-ios/ |
| Xcode / Swift | NOT on Kali | macOS required for iOS builds |
| Battery Cycles | 336 | Design capacity 3652 mAh |

## Phase A — Device & Software Audit ✅ COMPLETE

| Item | Status | Evidence |
|------|--------|----------|
| iOS version verified | Verified | iOS 26.6 Build 23G71 via ideviceinfo |
| Pairing/trust | Validated | idevicepair validate → SUCCESS |
| Existing iOS app | Installed | com.sanju.jarvis.agi v1.0 on device |
| iOS source code | Audited | /home/sanju/jarvis-ios/JARVISApp/ |
| Build/signing tools | Missing on Kali | No xcodebuild, codesign, swift |
| go-ios tools | Available | /home/sanju/go-ios/ (ios, ios-arm64, ios-amd64) |
| Tailscale connectivity | Active | 3 devices in mesh |
| Device bridge | Operational | /home/sanju/jarvis-device-bridge/ |
| JARVIS MCP | Operational | :8765, REST bridge :8766 |
| JARVIS Agent | Operational | :8765 |

## Phase B — Native Architecture & Capability Mapping ✅ COMPLETE

### Architecture Designed

| Component | File | Status |
|-----------|------|--------|
| Identity Manager | NativeCore/Identity/JARVISIdentityManager.swift | Written |
| Permission Manager | NativeCore/Identity/JARVISPermissionManager.swift | Written |
| Background Scheduler | NativeCore/Scheduler/JARVISBackgroundScheduler.swift | Written |
| Notification Manager | NativeCore/Scheduler/JARVISNotificationManager.swift | Written |
| Secure Sync Engine | NativeCore/Sync/SecureSyncEngine.swift | Written |
| Device Capability Registry | NativeCore/DeviceCapabilityRegistry.swift | Written |
| Tool SDK Protocol | ToolSDK/Protocols/ToolProtocol.swift | Written |
| Tool Registry | ToolSDK/Registry/ToolRegistry.swift | Written |
| Model Capability Router | ModelRouter/ModelCapabilityRouter.swift | Written |
| App Intents | AppIntents/JARVISAppIntents.swift | Written |

### Existing Architecture Preserved
- JARVISApp.swift updated to initialize all new components
- AppState.swift, MemoryManager, ModelManager, InferenceManager unchanged
- LlamaCppWrapper unchanged (real GGUF inference)
- MCPClient, MCPKeychain, ToolCallManager unchanged
- VoiceManager, NetworkMonitor unchanged
- All views (ChatView, ContentView, DiagnosticsView, MCPView) unchanged

## Phase C — Custom JARVIS Tool SDK ✅ COMPLETE

### Tools Implemented

| Tool | ID | Capabilities | Offline | Status |
|------|-----|-------------|---------|--------|
| Capture Thought | com.jarvis.tool.capture-thought | none | Yes | Written + Tests |
| Device Diagnostics | com.jarvis.tool.device-diagnostics | diagnostics | Yes | Written + Tests |
| Start Research Mission | com.jarvis.tool.start-research-mission | networkAccess, mcpConnection | No | Written + Tests |

### Tool SDK Features
- JARVISTool protocol with typed input/output
- Permission manifest system
- Capability requirement declarations
- Tool registry with auto-registration
- Execution with timeout and cancellation
- Audit logging (last 1000 entries)
- Self-test suites for each tool
- Tool audit records with provenance

### Test Results

| Test Suite | Tests | Pass | Fail |
|------------|-------|------|------|
| iPhone connector unit | 9 | 9 | 0 |
| iPhone connector regression | 4 | 4 | 0 |
| **Total iPhone** | **13** | **13** | **0** |

## Phase D — On-Device AI & Model Router ✅ COMPLETE (Code Level)

### Model Agent Profiles Registered

| Model | Provider | Local | Tasks | Latency | VRAM |
|-------|----------|-------|-------|---------|------|
| qwen2.5:1.5b | Ollama | Yes | fast, code, doc, voice | 800ms | 1GB |
| qwen2.5:0.5b | Ollama | Yes | fast, voice, device | 400ms | 512MB |
| llama3.2 | Ollama | Yes | deep_reason, code, repo | 600ms | 2GB |
| jarvis:uncensored-4b | Ollama | Yes | deep_reason, code, research | 1000ms | 3GB |
| nemotron-3.5-lightning | NVIDIA NIM | No | deep_reason, code, research, security | 1500ms | N/A |
| nemotron-3.5-lightning (free) | OpenRouter | No | deep_reason, code | 2000ms | N/A |

### Router Features
- Capability-based model selection
- Task type routing (fast_execution, deep_reasoning, software_engineering, etc.)
- Local-first preference
- Success rate and latency tracking
- Fallback model chains
- Rate limit awareness
- Cost-aware routing

### Blocker: OpenCode Model Not Configured
- `opencode/deepseek-v4.1-flash-free` NOT in delegation provider list
- Supported providers: openrouter, nous, zai, kimi-coding, minimax
- To enable: Add to config.yaml delegation section

## Phase E — Siri, Shortcuts, App Intents & Widgets ✅ CODE COMPLETE

### App Intents Implemented (iOS 16+)

| Intent | Title | Description |
|--------|-------|-------------|
| CaptureThoughtIntent | "Capture Thought to JARVIS" | Save thought to memory via Siri |
| StartResearchMissionIntent | "Start JARVIS Research Mission" | Start remote research mission |
| JARVISStatusIntent | "JARVIS Status" | Check JARVIS status |
| ResumeLastTaskIntent | "Resume Last JARVIS Task" | Resume last conversation |

### Siri Phrases (Examples)
- "Hey Siri, capture a thought"
- "Hey Siri, start my JARVIS research mission"
- "Hey Siri, what is JARVIS working on?"
- "Hey Siri, resume my last task"

### Limitations
- App Intents not yet wired into UI (need to add intent handling in views)
- No SiriKit entitlement (not available on free Personal Team)
- App Intents framework available but not tested on device

## Phase E Status: CODE WRITTEN, NOT TESTED ON DEVICE

## Phase F — Persistent Memory & Secure Sync ✅ CODE COMPLETE

### Memory
- Local: conversations.json (JSON serialization)
- Keychain: MCP auth token (kSecAttrAccessibleWhenUnlockedThisDeviceOnly)
- Cross-app: Not available (no App Groups on free Personal Team)

### Sync
- SecureSyncEngine: Authenticated sync via Tailscale HTTPS → jarvis-rest-api → MCP
  `write_workspace_file` (stored under `workspace/sync/{entityType}/{entityId}.json`;
  transport encrypted by Tailscale Serve HTTPS; not end-to-end encrypted at rest)
- Change tracking with entity_type, entity_id, operation, data
- Retry logic with exponential backoff
- Offline-first: queues changes when offline, syncs when MCP reconnects

## Phase G — Remote Agent Network ✅ CODE COMPLETE

### Integration Points (updated 2026-12-28)
- MCPClient: Connect to JARVIS MCP REST bridge via EC2 Tailscale Serve
  (`https://jarvis-ec2.taildddc83.ts.net:8444`, tailnet-only)
- ToolCallManager: Execute tool calls via MCP (`POST /mcp/call` with
  `{"name": ..., "arguments": {...}}`)
- StartResearchMissionTool: Start research missions remotely
- Auth token stored in iOS Keychain (`MCPKeychain`)

### Connection Flow
1. iPhone → Tailscale → `jarvis-ec2.taildddc83.ts.net:8444` (Tailscale Serve, TLS)
2. HTTPS → JARVIS MCP REST bridge (`127.0.0.1:8766` via Serve proxy)
3. REST bridge → jarvis-mcp server (`127.0.0.1:8765/mcp`)
4. Auth via Bearer token from Keychain (`POST /mcp/call`, `/chat`, `/memory`)
5. Sync uses MCP tool `write_workspace_file` via the same REST bridge

## Phase H — Background Reliability ⚠️ PARTIAL

### Implemented
- Background task scheduler with persistent queue
- Task retry with exponential backoff
- Task persistence (survives app termination)
- Network monitoring (NWPathMonitor)

### Limitations (iOS Free Personal Team — corrected 2026-12-28)
- Background modes `fetch` **is available** on a free account (`UIBackgroundModes`
  is in Info.plist; BGAppRefreshTask still system-scheduled/best effort, not guaranteed)
- No push notifications (APNs entitlement unavailable) — local notifications only
- BGProcessingTask has limited runtime
- No continuous background execution / never run LLM inference in background
- 24/7 operation must run on JARVIS server (EC2), not iPhone
- Provisioning expires every 7 days (SideStore/local re-sign required)

## Phase I — Jailbreak Research ⚠️ DOCUMENTED ONLY

| Finding | Status |
|---------|--------|
| iPhone18,3 / iOS 26.6 | No public jailbreak |
| A19 chip security | Not publicly documented |
| Boot chain exploits | None publicly available |
| Recommendation | Do NOT attempt jailbreak |

## Phase J — Hardware Acceptance Testing ⚠️ NOT DONE

### Required (on physical iPhone)
1. Launch JARVIS from home screen ✅ (app installed)
2. Voice command via Siri ⚠️ (App Intents written, not tested)
3. Local AI offline test ⚠️ (model not yet downloaded to device)
4. Memory search ⚠️ (not tested on device)
5. Custom native tool ⚠️ (tools written, not built into IPA)
6. Backend connection ⚠️ (MCP client written, not tested on device)
7. Remote task + notification ⚠️ (not tested)
8. Background/relaunch test ⚠️ (not tested)
9. Network disconnect/reconnect ⚠️ (not tested)
10. Battery/performance measurement ⚠️ (not measured)

## Files Created/Modified in This Mission

### New Files
| File | Purpose |
|------|---------|
| JARVISApp/Sources/ToolSDK/Protocols/ToolProtocol.swift | Tool SDK core protocols |
| JARVISApp/Sources/ToolSDK/Tools/CaptureThoughtTool.swift | Capture thought tool + tests |
| JARVISApp/Sources/ToolSDK/Tools/DeviceDiagnosticsTool.swift | Device diagnostics tool + tests |
| JARVISApp/Sources/ToolSDK/Tools/StartResearchMissionTool.swift | Remote research mission tool + tests |
| JARVISApp/Sources/ToolSDK/Registry/ToolRegistry.swift | Tool registry + execution |
| JARVISApp/Sources/NativeCore/Identity/JARVISIdentityManager.swift | Device identity + session |
| JARVISApp/Sources/NativeCore/Identity/JARVISPermissionManager.swift | Permission management |
| JARVISApp/Sources/NativeCore/Scheduler/JARVISBackgroundScheduler.swift | Background task scheduler |
| JARVISApp/Sources/NativeCore/Scheduler/JARVISNotificationManager.swift | Notification manager |
| JARVISApp/Sources/NativeCore/Sync/SecureSyncEngine.swift | Secure sync engine |
| JARVISApp/Sources/NativeCore/DeviceCapabilityRegistry.swift | Device capability registry |
| JARVISApp/Sources/ModelRouter/ModelCapabilityRouter.swift | Model capability router |
| JARVISApp/Sources/AppIntents/JARVISAppIntents.swift | Siri/Shortcuts intents |
| JARVISApp/Sources/JARVISApp.swift | Updated (integrates all new components) |
| JARVISApp/BUILD_MANIFEST.md | Build & deployment documentation |

### Modified Files
| File | Change |
|------|--------|
| JARVISApp/Sources/JARVISApp.swift | Initialize all new native core components on launch |

## Blocker Summary

| Blocker | Severity | Resolution |
|---------|----------|------------|
| No Xcode/Swift on Kali | High | Build on macOS or Codemagic CI |
| OpenCode model not in delegation providers | Medium | Add to config.yaml delegation |
| No push notifications (free Personal Team) | Low | Use local notifications only |
| No App Store distribution (free Personal Team) | Low | Sideload via Xcode/USB |
| iPhone 17 jailbreak unavailable | Low | Not required for legitimate JARVIS |

## Next Steps (Immediate)

1. **Copy jarvis-ios to macOS** with Xcode
2. **Run build-ios.sh --install** to install on iPhone
3. **Test on device:** Launch app, connect to MCP, test voice, test remote mission
4. **Add OpenCode to delegation config** for genuine OpenCode execution
5. **Complete Phase H-J testing** on physical device
