# JARVIS iOS Build & Deployment Manifest

**Generated:** 2026-12-28
**Project:** /home/sanju/jarvis-ios/
**Target:** iPhone 17 (iPhone18,3, iOS 26.6 Build 23G71)

## Build Environment

### Kali Linux (Current Host)
- **OS:** Kali GNU/Linux Rolling 2026.3
- **CPU:** Intel Core i5-8250U (4 cores, 8 threads)
- **RAM:** 7.6 GiB (2.2 GiB available, 83.5% swap used)
- **Swift:** NOT installed (no swiftc on Kali)
- **Xcode:** NOT installed (macOS only)
- **libimobiledevice:** Installed (idevicepair, ideviceinfo, ideviceinstaller, ifuse, idevicesyslog)
- **Tailscale:** Connected (100.126.7.47)

### Build Requirements (macOS Required)
- **macOS:** Xcode from Mac App Store
- **Swift:** Xcode command line tools
- **Apple ID:** Free Apple ID (Personal Team) for code signing
- **iPhone:** Connected via USB, trusted

### Build Script: `/home/sanju/jarvis-ios/build-ios.sh`

The build script performs:
1. Verify Xcode installation
2. Verify iPhone USB connection (if --install)
3. Resolve Swift packages (llama.swift dependency)
4. Build JARVISApp target (release mode)
5. Generate Xcode project
6. Archive for iOS device
7. Export .ipa
8. Install via USB (if --install)

**Usage:**
```bash
# Build only (no install)
./build-ios.sh

# Build and install to iPhone via USB
./build-ios.sh --install

# Build, sign, and install
SIGN=true INSTALL=true ./build-ios.sh
```

### GitHub Actions (Codemagic)

File: `/home/sanju/jarvis-ios/codemagic.yaml`
- Triggers on push to master
- Uses Codemagic macOS runner with Xcode
- Installs XcodeGen
- Resolves Swift packages
- Generates Xcode project
- Archives and exports IPA
- **NOTE:** Workflow file updated locally but NOT pushed (missing `workflow` scope on GitHub token)

## iOS App Architecture

### Target: JARVISApp
- **Bundle ID:** com.sanju.jarvis.agi
- **Display Name:** JARVIS AGI
- **Version:** 1.0 (build 1)
- **Minimum iOS:** 17.0
- **Swift Version:** 6.0
- **Code Signing:** Manual (CODE_SIGNING_REQUIRED: NO)

### Dependencies
- **llama.swift** (local GGUF inference via llama.cpp C API)
  - Path: Dependencies/llama.swift
  - Provides: LLMModel, LLMContext, LLMSampler, LLMToken types

### Entitlements (JARVISApp.entitlements)
- `get-task-allow: true` (debugging on device)
- `UNUserNotificationCenter: true` (local notifications)
- NOT included: Push Notifications, iCloud, App Groups, SiriKit, HealthKit, HomeKit, Associated Domains, Keychain Sharing
- Note: Background mode `fetch` is declared in Info.plist `UIBackgroundModes` (available on free Personal Team; not an entitlement entry)

### Info.plist Permissions
- `NSMicrophoneUsageDescription` - Voice interaction
- `NSSpeechRecognitionUsageDescription` - Speech-to-text
- `NSLocalNetworkUsageDescription` - MCP/Tailscale connectivity
- `NSFileProviderUsageDescription` - Model import from Files app
- `UIBackgroundModes` = `fetch` - BGAppRefresh groundwork
- `NSAppTransportSecurity` - explicit ATS exception domain `jarvis-ec2.taildddc83.ts.net` (HTTPS only; Serve certs are trusted)

## Source Architecture

### Core App
- `JARVISApp.swift` - App entry, Scene, component initialization
- `AppState.swift` - Central state, connection mode, conversation management
- `MemoryManager.swift` - Persistent memory (JSON file: conversations.json)
- `ModelManager.swift` - GGUF model download/import/list/delete
- `InferenceManager.swift` - Local (llama.cpp) + remote (HTTP) inference
- `LlamaCppWrapper.swift` - llama.cpp C API wrapper (LLMModel, LLMContext, sampling)
- `VoiceManager.swift` - TTS (AVSpeechSynthesizer) + STT (SFSpeechRecognizer)
- `NetworkMonitor.swift` - Network connectivity monitoring (NWPathMonitor)

### New: Tool SDK (Sources/ToolSDK/)
- `Protocols/ToolProtocol.swift` - JARVISTool protocol, types, registry, audit
- `Tools/CaptureThoughtTool.swift` - Save thoughts to memory
- `Tools/DeviceDiagnosticsTool.swift` - Device diagnostics (battery, storage, memory)
- `Tools/StartResearchMissionTool.swift` - Start remote research mission via MCP
- `Registry/ToolRegistry.swift` - Tool registry, execution, audit log

### New: Native Core (Sources/NativeCore/)
- `Identity/JARVISIdentityManager.swift` - Device identity, session, authentication
- `Identity/JARVISPermissionManager.swift` - Permission tracking and management
- `Scheduler/JARVISBackgroundScheduler.swift` - Persistent task queue, scheduling
- `Scheduler/JARVISNotificationManager.swift` - Local notifications, UNUserNotificationCenter
- `Sync/SecureSyncEngine.swift` - Encrypted sync with backend (Tailscale/MCP)

### New: Model Router (Sources/ModelRouter/)
- `ModelCapabilityRouter.swift` - Model profiles, capability routing, task routing

### New: App Intents (Sources/AppIntents/)
- `JARVISAppIntents.swift` - Siri/Shortcuts intents (CaptureThought, StartResearchMission, JARVISStatus, ResumeLastTask)

### Existing Views
- `ContentView.swift` - Tab view (Chat, Models, MCP, Diagnostics, Settings)
- `ChatView.swift` - Chat interface with streaming + voice
- `ModelLoaderView.swift` - Model management
- `MCPView.swift` - MCP client (connect, browse tools, execute)
- `DiagnosticsView.swift` - System diagnostics
- `SettingsView.swift` - Settings

## iOS Capability Status (Free Personal Team)

| Capability | Status | Notes |
|------------|--------|-------|
| Local GGUF inference | Available | llama.cpp, offline |
| Remote AI (MCP/Tailscale) | Available | Requires auth token |
| Text-to-Speech | Available | AVSpeechSynthesizer |
| Speech-to-Text | Available | Requires mic permission |
| Local Notifications | Available | UNUserNotificationCenter |
| Push Notifications (APNs) | Unavailable | Requires paid Developer |
| SiriKit / App Intents | Available API | Not yet integrated (this mission) |
| iCloud | Unavailable | Not on free Personal Team |
| App Groups | Unavailable | Not on free Personal Team |
| Background Modes | Limited | BGProcessingTask available |
| Keychain | Available | App-specific keychain |
| File Import | Available | Requires user selection |
| Jailbreak | Unavailable | iPhone18,3 / iOS 26.6 - no public jailbreak |

## Build Steps (on macOS)

```bash
# 1. Clone or copy jarvis-ios to macOS
# 2. Install Xcode from Mac App Store
# 3. Sign in with Apple ID in Xcode preferences
# 4. Connect iPhone via USB, trust this computer
# 5. Run build script:
cd /home/sanju/jarvis-ios
./build-ios.sh          # Build only
./build-ios.sh --install  # Build + install to iPhone
# 6. Launch JARVIS AGI from home screen
# 7. Connect to MCP server: https://jarvis-ec2.taildddc83.ts.net:8444 (Tailscale connected)
# 8. Enter auth token from JARVIS backend (stored in iOS Keychain)
```

## Deployment Notes

- **No Xcode on Kali:** iOS builds must be done on macOS. Consider:
  - Borrowing a Mac temporarily
  - Using macOS cloud VM (MacStadium, etc.) - may incur cost
  - Using Codemagic CI/CD (already configured)
- **Free Apple ID limitations:** Can sign and install to own devices, but no push notifications, iCloud, or App Store distribution
- **App store distribution:** Requires paid Apple Developer Program ($99/year)

## Rollback Plan

- Existing IPA (com.sanju.jarvis.agi.449LF542WH v1.0) is installed on device
- New builds can be installed over existing (same bundle ID)
- Backups: agent.py.bak.phase4.20261227, iphone_connector backups
