# JARVIS iPhone 17 On-Device AI & Autonomy — Tested Technical Plan

**Date:** 2026-12-28 UTC
**Scope:** Existing `Sanjugill84/jarvis-ios` SwiftUI app, iPhone 17 (base, A19, 8 GB RAM), iOS 26/27,
EC2 VM (`jarvis-ec2`) JARVIS backend (Hermes gateway, `jarvis-rest-api`, `jarvis-mcp`).
**Evidence classes:** ✅ primary source · 📄 secondary source · 🧮 derived arithmetic · ❓ unverified.

> This plan reflects live VM inspection, GitHub Actions build evidence, and a cited research pass.
> It separates **verified in this environment** from **requires physical iPhone/hardware testing**.
> The VM has no Xcode and no USB/device access; physical device verification remains an owner action.

---

## 1. Executive Summary

1. **Build pipeline is green again.** After a sequence of Swift 6 compile fixes, CI run
   `52235144843` (commit `f1ac791`) produced an unsigned IPA on `macos-26-intel`
   (`JARVIS-unsigned.ipa`, 5,292,021 bytes, SHA-256
   `00635177216645ad0023edb04cad5f5a97d5ead33c7e3f7522ba9599db011131`).
   A follow-up integration commit (`aed308c`) is verified by the latest CI run recorded in §9.
2. **Engine recommendation: keep llama.cpp/GGUF via `llama.swift`.** It is the only engine that
   spans both iOS 26 and iOS 27, has Metal enabled by default, needs no paid entitlement, and is
   already wired into the repo. Cap default shipping models at **≤3B Q4 (~1.7 GB)** with 2–4K
   context on 8 GB iPhones; gate 7B Q4 (~3.9 GB) behind an explicit warning.
3. **Optional second brain:** Foundation Models (`SystemLanguageModel`, iOS 26+, 4096-token
   sessions, iPhone 16+ eligible) is a free, zero-model-size fallback when Apple Intelligence is
   available. MLX Swift is a viable iOS 17+ alternative but doubles Metal memory pressure if loaded
   alongside llama.cpp. Core ML requires owning model conversion; Core AI (`.aimodel`) is iOS 27
   only; Pythonista cannot host MLX/llama.cpp/Core ML and there is no public A19/iOS 26–27 jailbreak.
4. **Remote integration is live and tailnet-only.** Added Tailscale Serve HTTPS on
   `https://jarvis-ec2.taildddc83.ts.net:8444` → `127.0.0.1:8766` (`jarvis-rest-api`).
   Verified `GET /mcp/tools` → 200 (23 tools) and authenticated `POST /mcp/call` for `calculator`
   → `{"ok":true,"result":{"content":[{"type":"text","text":"391"}],...}}`; unauthenticated POST → 401.
5. **iOS client was repaired to match the real API contract.** `MCPClient` previously sent
   `{"tool":...}` (and non-JSON-serializable `AnyCodable` arguments) to a stale Kali host; it now
   sends `{"name":...,"arguments":...}` JSON-encoded to the EC2 endpoint, persists tokens in
   Keychain, and parses MCP `result.content[].text`. `SecureSyncEngine` now persists changes via
   the existing MCP `write_workspace_file` tool instead of a dead `/mcp/call` payload shape.
6. **Corrections to earlier assumptions:**
   - iPhone 17 ships **iOS 27** (released 2026-09-14, announced 2026-06-08); "iOS 26.x" applies only
     to a deliberately un-updated device. **Actual device note:** the previously paired iPhone 17
     (`iPhone18,3`) reported **iOS 26.6, Build 23G71** in the 2026-12-26 Kali audit
     (`MISSION_STATUS_IPHONE.md`); it cannot be re-checked while Kali is offline. The chosen stack
     (llama.cpp/llama.swift, App Intents, security-scoped Files, local notifications) supports both
     iOS 26 and iOS 27; verify the current OS version on device in Phase 2.
   - **TailscaleKit** exists (`tailscale/libtailscale`, `swift/`) and does not require the Network
     Extension entitlement, so an embedded tailnet client is feasible under a free Personal Team.
   - **The only A19 benchmark rows are from iPhone Air (A19 Pro, 5-core GPU, 12 GB)** at an old
     llama.cpp commit; there is no base iPhone 17 (8 GB) benchmark row.
   - A free Personal Team **can** use Background modes (`fetch`), App groups, Keychain sharing and
     Increased Debugging Memory Limit, but **cannot** use Push/APNs, Network Extensions, Personal
     VPN, iCloud, or the Siri entitlement (`com.apple.developer.siri` is for non-shortcut SiriKit).
     App Intents/App Shortcuts work without that entitlement; provisioning expires every 7 days.

---

## 2. Repository & Build State (verified)

| Item | State |
|---|---|
| Repo | `Sanjugill84/jarvis-ios` (`~/jarvis-ios`), `master` HEAD `aed308c` |
| CI workflow | `.github/workflows/build-ios.yml`, `runs-on: macos-26-intel`, prebuilt XcodeGen zip |
| Build command | `xcodebuild -project JARVISApp.xcodeproj -scheme JARVISApp -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO` |
| Previous verification | Run `52235144843` ✅ on `f1ac791`, IPA `00635177216645ad0023edb04cad5f5a97d5ead33c7e3f7522ba9599db011131` |
| Current integration run | Run `52235677457` ✅ on `aed308c` — IPA SHA-256 `da23cbe5127be28677b6141e879150776392731aa9e19a7339ff95307a15dc59` (§9.1) |
| Deployment target | iOS 17.0 (`project.yml`, Swift 6.0) |
| Signing | Unsigned IPA for SideStore/free Personal Team re-signing; entitlements limited to `get-task-allow` + `UNUserNotificationCenter` |
| Backups | Config backup `/home/ec2-user/backups/opencode-kali-migration/20261228T053412Z` (32 files, 32 MB) and git bundle under `~/backups/opencode-kali-migration/repo-20261228/` |

### Safe code repairs applied

| Area | Files | Change |
|---|---|---|
| CI reliability | `.github/workflows/build-ios.yml` | Explicit `macos-26-intel` runner; download prebuilt XcodeGen release instead of slow brew source build |
| Swift 6 compile | `ToolSDK/Protocols/ToolProtocol.swift`, `ToolSDK/Registry/ToolRegistry.swift` | `ToolCapability: Codable/Hashable`; `init()` requirement on `JARVISTool`; `ToolAuditRecord` memberwise init; real task-group timeout; generic `runTests` cast; MainActor registration helpers; audit tool-name lookup |
| Swift 6 compile | `Models.swift` | Full JSON `AnyCodable` (null, Bool, Int, Double, String, arrays, objects) with correct array/dictionary type ordering |
| Swift 6 compile | `ModelRouter/ModelCapabilityRouter.swift` | Mutable `ModelPerformanceHistory`/`ModelAgentProfile.performance` and computed averages; fixed argument order (`supportsVision` before `supportsCodeGeneration`); fixed `ModelPricing.currency` double initialization |
| Swift 6 compile | `NativeCore/Identity/JARVISIdentityManager.swift`, `JARVISPermissionManager.swift` | `import Security`, consistent keychain query dictionaries, mutable permission timestamps, removed redundant Sendable extension |
| Swift 6 compile | `NativeCore/Scheduler/JARVISNotificationManager.swift` | Correct `JARVISNotification.NotificationCategory` type and `userInfo` bridging (`AnyCodable.value`) |
| Swift 6 compile | `ToolSDK/Tools/StartResearchMissionTool.swift` | MainActor hop for `MCPClient.shared` access |
| Runtime correctness | `ModelManager.swift` | `.fileImporter` security-scoped access (`startAccessingSecurityScopedResource` / `stop…`), `.gguf` validation, copy off main actor |
| Runtime correctness | `NativeCore/Scheduler/JARVISBackgroundScheduler.swift` | Treat `.retrying` tasks as pending when backoff elapsed |
| Remote API | `MCPClient.swift`, `MCPView.swift` | EC2 Tailscale endpoint, Keychain token persistence, correct `/mcp/call` request (`name`/`arguments` via JSONEncoder) and response parsing (`ok`/`result.content[].text`, legacy fallback) |
| Sync | `NativeCore/Sync/SecureSyncEngine.swift` | Sync via MCP `write_workspace_file` under `sync/{entityType}/{entityId}.json` (safe path inside jarvis-mcp workspace), replacing stale Kali `/mcp/call` payload |
| Info.plist | `JARVISApp/ios/Resources/Info.plist` | ATS exception domain updated to `jarvis-ec2.taildddc83.ts.net`; `UIBackgroundModes = [fetch]` added as BGAppRefresh groundwork |
| VM networking | Tailscale Serve | Added tailnet-only `https://jarvis-ec2.taildddc83.ts.net:8444` → `127.0.0.1:8766`; reversible with `sudo tailscale serve --https=8444 off` |

---

## 3. Framework Compatibility Matrix (iPhone 17, A19, 8 GB)

| Runtime | Package / artifact | Min iOS | Works on iPhone 17? | Build/runtime constraints | Verdict | Source |
|---|---|---|---|---|---|---|
| **llama.cpp / GGUF** (in use) | `ggml-org/llama.cpp` (MIT), wrapped by `mattt/llama.swift` | Project target (iOS 17.0) | ✅ Yes; Metal default (`GGML_METAL`) | Prebuilt xcframework; `xcodebuild` required; no paid entitlement; memory is binding limit | **Primary engine** | `llama.cpp` `docs/build.md`, `docs/xcframework.md`; `mattt/llama.swift` API ✅ |
| **MLX Swift** | `ml-explore/mlx-swift` + `mlx-swift-lm` 3.33.0 (MIT) | iOS 17.0 / macOS 14.0 | ✅ Yes, but GPU/Metal competes with llama.cpp | Metal shaders require Xcode build; Swift tools 6.3; LLM libraries in `mlx-swift-lm` | Optional second engine; do not keep both models resident | `mlx-swift` `Package.swift`, `mlx-swift-lm` ✅ |
| **Core ML** (stateful LLM) | `coremltools` conversion pipeline | iOS 18 / macOS 15 for stateful `mlprogram` | ✅ Yes; ANE-backed | Must own conversion/quantization/palettization; shape constraints; model size still counts against 8 GB | Not first choice; only if a converted model is needed | Apple `coremltools` stateful-models guide ✅ |
| **Foundation Models** | `import FoundationModels`, `SystemLanguageModel` | iOS 26.0 / macOS 26.0 | ✅ If Apple Intelligence enabled; iPhone 16+ eligibility includes iPhone 17 | 4096-token session cap (instructions + prompts + tool schemas + output); on-device model uses ~7 GB storage; PCC/custom adapters need managed entitlement; on-device needs no entitlement | Optional free fallback brain; gate on `availability`; unverified under free Team ❓ | Apple `systemlanguagemodel.md`, TN3193, support 121115 ✅ |
| **Core AI** | `/documentation/CoreAI`, `.aimodel`, `apple/coreai-models` | **iOS 27.0+ only** | ✅ iOS 27; ❌ iOS 26 | New model format/export tooling (`Core AI PyTorch Extensions`); can run inside a Foundation Models session | Future target; not needed for MVP | Apple CoreAI docs ✅ |
| **Pythonista 3** | App Store app | iOS current | ❌ Cannot host MLX/llama.cpp/Core ML | No native module install; shared sandbox process; not an ML runtime path | Not viable | Pythonista App Store + FAQ ✅ |
| **Jailbreak/root** | — | — | ❌ No public jailbreak for A18/A19 or iOS 26/27 (Dec 2026) | Stock iOS sandbox only | Do not design around root | Community trackers 📄 |

**Submission note:** App Store Connect currently requires Xcode 26+ / iOS 26 SDK (since 2026-04-28)
and apps targeting iOS 13+ (since 2026-09-09); no Xcode 27 mandate listed as of 2026-12-28.
SideStore/free Personal Team re-signing is the deployment path without a paid account.

---

## 4. Hardware, RAM and Model Budget

### 4.1 Device facts

- **A19**: 6-core CPU (2 performance + 4 efficiency), 5-core GPU with Neural Accelerators,
  16-core Neural Engine; 256/512 GB storage; 6.3-inch OLED; IP68; Apple N1; dual eSIM.
- **RAM: 8 GB** (Apple does not publish RAM; Wikipedia/MacRumors/Geekbench device pages show
  7.49 GB usable). iPhone 17 Pro / iPhone Air have 12 GB. A19 memory bandwidth reported ~68.2 GB/s;
  NE ~35 TOPS (secondary sources 📄).
- Apple Intelligence on-device models use **~7 GB storage** (not RAM) per Apple's iPhone 17 spec page.
- iOS provides no swap; the model + KV cache + Metal buffers + app must fit in total RAM.

### 4.2 Weight footprint (derived from llama.cpp block sizes ✅/🧮)

`Q4_0`/`Q4_K` ≈ 4.5 bit/weight, `Q6_K` ≈ 6.56 bit/weight, `Q8_0` ≈ 8.5 bit/weight.

| Model size | Q4 (~4.5 b/w) | Q6_K (~6.56 b/w) | Q8_0 (~8.5 b/w) | Fits 8 GB iPhone 17? |
|---|---|---|---|---|
| 0.6 B | ~0.34 GB | ~0.49 GB | ~0.64 GB | ✅ comfortably |
| 1.1 B | ~0.62 GB | ~0.90 GB | ~1.17 GB | ✅ comfortably |
| 2.7 B | ~1.52 GB | ~2.21 GB | ~2.87 GB | ✅ |
| 3 B | ~1.69 GB | ~2.46 GB | ~3.19 GB | ✅ |
| 7 B / 8 B | ~3.93 GB / ~4.5 GB | ~5.7 GB | ~7.2 GB | ⚠️ tight / ❌ Q8 |
| 12–14 B | ~7–8 GB | — | — | ❌ |

**KV cache (derived):** `2 × n_layers × n_kv_heads × head_dim × bytes_per_element` per token.
Mistral-7B F16 KV ≈ 128 KiB/token → 4096-token context ≈ 512 MiB on top of weights.
Smaller 3B models with grouped-query attention are a fraction of that.

**Practical default budget:** ≤3B Q4 (~1.7 GB) with 2–4K context, leaving headroom for app/Metal.
**7B Q4** only as explicit opt-in with memory warning and 2K context. Never Q8 7B.

### 4.3 Throughput reference (proxy, not base iPhone 17) 📄

Only A19 row in llama.cpp discussion #4508 is **iPhone Air (A19 Pro, 5-core GPU, 12 GB)** at old
commit `0e18b2e`, release build, run from device:

| Model | Quant | Prompt processing (t/s) | Generation (t/s) |
|---|---|---|---|
| TinyLlama 1.1B | Q4_0 | 1811.19 | 87.33 |
| TinyLlama 1.1B | Q8_0 | 1640.39 | 53.92 |
| Phi-2 2.7B | Q4_0 | 690.04 | 36.01 |
| Phi-2 2.7B | Q8_0 | 597.27 | 21.42 |
| Mistral 7B | Q4_0 | 258.84 | 12.74 |

Chip comparison (TinyLlama 1.1B Q4_0 TG): A18 69.77, A19 87.33 t/s. Treat these as ceilings:
base iPhone 17 has the same 5-core GPU class but 8 GB vs 12 GB, and current llama.cpp builds are
generally faster than that snapshot. Third-party iPhone 17 **Pro** (12 GB) benchmarks report
llama.cpp Q4_K_M 38.8 tok/s on Gemma 4 E2B, MLX Swift 49.1 tok/s, LiteRT-LM 61.1 tok/s with
different memory modes — not like-for-like and not base iPhone 17.

**Acceptance for device testing:** measure peak resident memory and generation/prefill tok/s for
candidate models at 2K and 4K context; a candidate is shippable only if it survives multiple
turns plus backgrounding without jetsam termination.

---

## 5. Capabilities, Permissions & Free Personal Team Constraints

### 5.1 Free Personal Team capability map ✅

| Capability | Free account | Impact on JARVIS |
|---|---|---|
| Background modes (`fetch`) | ✅ | `BGAppRefreshTask` allowed; system-scheduled, best effort |
| App groups, Keychain sharing, Data protection, HealthKit, HomeKit, Maps, Increased Debugging Memory Limit | ✅ | Keychain storage works; app groups available if needed |
| Network extensions / Personal VPN | ❌ | Cannot ship own `NEPacketTunnelProvider`; use Tailscale app or TailscaleKit |
| Push notifications (APNs entitlement) | ❌ | Local notifications only; no server push |
| Siri entitlement (`com.apple.developer.siri`) | ❌ | Only for non-shortcut SiriKit requests; App Intents/App Shortcuts do not need it |
| iCloud / CloudKit / Associated domains / Sign in with Apple / In-App Purchase / Wallet / Game Center / WeatherKit | ❌ | Local storage + tailnet backend instead |
| Free provisioning limits | 10 App IDs, 3 devices, 3 apps/device, **7-day expiry** | SideStore/local refresh needed weekly; permission prompts may reset per install |

### 5.2 iOS action → API → Info.plist / permission matrix

| Action | Required API | Info.plist / entitlement | User permission | Notes |
|---|---|---|---|---|
| Import GGUF from Files | `fileImporter` → security-scoped URL; `startAccessingSecurityScopedResource`, bookmark `.withSecurityScope` | None; optionally `UIFileSharingEnabled` + `LSSupportsOpeningDocumentsInPlace` to expose `Documents/` | Files picker selection | `ModelManager.importModel` repaired with scoped access + off-main copy |
| Microphone voice input | `AVAudioSession(.record)`, `AVAudioEngine`, `SFSpeechRecognizer` | `NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription` | Microphone + Speech Recognition | Already present; no background audio mode used |
| Local notifications | `UNUserNotificationCenter.requestAuthorization([.alert,.sound,.badge])`, `UNNotificationRequest` | No APNs entitlement | Notification permission | Already implemented; no remote push on free team |
| Background refresh | `BGAppRefreshTask` + `UIBackgroundModes = fetch` | `UIBackgroundModes` (added) | None beyond system settings | System-scheduled, seconds-scale; never run LLM inference here |
| App Intents / Shortcuts | `AppShortcutsProvider`, `AppIntent`, `AppEntity`; metadata extracted by `appintentsmetadataprocessor` | No `com.apple.developer.siri` needed for shortcut requests | Shortcuts/Siri Discoverability | Must be built via xcodebuild so metadata exists; free-team execution verified only by one third-party source ❓ |
| Clipboard paste | `UIPasteControl` (iOS 16+) or `UIPasteboard` | None | Paste prompt unless `UIPasteControl` used | Prefer `UIPasteControl` in prompt box; avoid silent loops |
| Tailnet HTTPS API | `URLSession` to `https://jarvis-ec2.taildddc83.ts.net:8444` | ATS exception domain added (HTTPS already ATS-clean) | Tailscale app VPN (or TailscaleKit) | Local Network privacy prompt should not appear for VPN interface (TN3179); raw-IP HTTP would need ATS exception/CIDR |
| Camera / Photos | Not used in code | None added | — | Do not add unused usage strings |

### 5.3 Notifications, Files, Paste, Background details (citations)

- `UIDocumentPickerViewController` returns security-scoped URLs; balance start/stop calls; persist
  bookmarks with `.withSecurityScope` rather than raw URLs. Apple docs ✅
- `UIPasteboard.general.string` triggers a system paste alert; `UIPasteControl` avoids it. Apple docs ✅
- Local notifications need only `UNUserNotificationCenter` authorization; remote push needs the
  unavailable paid entitlement. Apple docs ✅
- `BGAppRefreshTask` requires `UIBackgroundModes = fetch`; execution is system-scheduled and not a
  compute window (third-party guidance 📄).
- App Shortcuts metadata is generated at compile time; ad-hoc repacked bundles show no shortcuts.
  Apple docs ✅; free-team execution corroborated by kaset ADR-0033 📄.

---

## 6. Remote Backend Integration (EC2 / Hermes)

### 6.1 Live endpoints verified on VM (2026-12-28)

| Surface | Binding / URL | Verified |
|---|---|---|
| `jarvis-mcp` MCP server | `127.0.0.1:8765/mcp` (streamable HTTP, server JARVIS-VM 1.30.0) | initialize OK; 23 tools |
| `jarvis-rest-api` | `0.0.0.0:8766`; via Tailscale Serve `https://jarvis-ec2.taildddc83.ts.net:8444` | `/health` 200; `/mcp/tools` 200 (23 tools); `/mcp/call` 401 unauth, 200 auth (`calculator` → 391) |
| `jarvis-orchestrator` / task bridge | `100.117.67.113:8768` | `/health`, `/tasks` OK |
| OpenCode remote | `https://jarvis-ec2.taildddc83.ts.net:8443` → `127.0.0.1:49374` | 200 (auth at app layer) |
| Hermes gateway user service | active (`hermes-gateway`), webapp `127.0.0.1:9120` | `/api/health` 200; `/` auth redirect |
| Hermes other listeners | `127.0.0.1:40645` (401 `gateway_auth_error`), `127.0.0.1:46443` (404), `44741` closed | Inspected; do not depend on unverified API surface |
| Tailscale peers | `jarvis-ec2` 100.117.67.113, `iphone183` active, `kali` offline (2h) | `tailscale status` |
| Tailscale Serve routes | `:443`→8765, `:8443`→49374, **`:8444`→8766 (new)** | `tailscale serve status` |

### 6.2 API contract used by the iOS app

- `GET /mcp/tools` → `{"ok": true, "tools": [{"name","description","inputSchema"}]}`
- `POST /mcp/call` (Bearer token) body `{"name": "<tool>", "arguments": {...}}`
  → `{"ok": true, "result": {"content":[{"type":"text","text":"..."}], "structuredContent": {...}, "isError": false}}`
- `POST /chat` (Bearer token) body `{"user_id","text","role"}` → `{"ok":true,"reply","provider","model","tool_calls"}`
  (currently non-streaming)
- iOS token is stored in Keychain (`MCPKeychain`, `kSecClassGenericPassword`,
  `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`). **No secrets are printed or committed.**

### 6.3 Networking rules & caveats

- **Local Network privacy (TN3179):** scope is broadcast-capable local interfaces; cellular and
  VPN interfaces are excluded → traffic to `100.x` through the Tailscale VPN should not raise the
  Local Network prompt. ✅
- **ATS is separate:** iOS 17+ blocks HTTP to IP literals by default; use HTTPS on `*.ts.net`
  (Tailscale Serve issues trusted Let's Encrypt certs) or add `NSExceptionDomains` CIDR/
  `NSAllowsLocalNetworking`. Our client uses HTTPS on `jarvis-ec2.taildddc83.ts.net:8444`, so
  ATS is satisfied; the exception domain in Info.plist documents the host explicitly.
- **Open Tailscale defect #19147:** some iPhones report SSL/protocol errors against Serve
  `*.ts.net` endpoints while host curl succeeds (open, updated 2026-12-12). **Must be tested on
  the physical iPhone.** Fallback if it reproduces: raw tailnet IP over HTTP with
  `NSAllowsLocalNetworking`/CIDR exception, or embed TailscaleKit with
  `URLSessionConfiguration.tailscaleSession`.
- **TailscaleKit option:** `tailscale/libtailscale` (`swift/README.md`) — embedded userspace
  tsnet node; `make ios` builds a framework suitable for App Store submissions; no Network
  Extension entitlement; requires Go to build; ~70 MB framework (third-party report 📄); sockets
  do not recover while suspended until foreground; needs auth key or interactive login.
- **Streaming:** `/chat` is currently non-streaming; long 3B responses at 4K context can exceed
  30–60 s. Add SSE streaming to `jarvis-rest-api` in Phase 8 with auth and tailnet-only exposure.

---

## 7. Architecture Diagram

```mermaid
flowchart TB
    subgraph iPhone["iPhone 17 (A19, 8 GB RAM, iOS 26/27) — SwiftUI app"]
        UI["SwiftUI Views<br/>ChatView · ModelLoaderView · MCPView · SettingsView"]
        AS["AppState / ObservableObject stores"]
        IM["InferenceManager<br/>(streamChat, tool loop, diagnostics)"]
        MM["ModelManager<br/>GGUF import (security-scoped) · disk models"]
        TCM["ToolCallManager"]
        MCP["MCPClient<br/>Keychain token · REST bridge client"]
        SYNC["SecureSyncEngine<br/>(offline queue)"]
        VM["VoiceManager<br/>AVAudioEngine + SFSpeechRecognizer"]
        NM["JARVISNotificationManager<br/>local notifications"]
        BG["JARVISBackgroundScheduler<br/>BGAppRefresh (fetch)"]
        AI["JARVISAppIntents /<br/>App Shortcuts"]

        subgraph LocalAI["Local inference (Metal, shared 8 GB)"]
            LC["llama.cpp via llama.swift<br/>LLaMA / GGUF · ≤3B Q4 default"]
            FM["Optional: Foundation Models<br/>SystemLanguageModel (iOS 26+, 4K ctx)"]
        end
    end

    subgraph EC2["EC2 VM jarvis-ec2 (Tailscale tailnet-only)"]
        TS["Tailscale Serve HTTPS<br/>jarvis-ec2.taildddc83.ts.net<br/>:8444 → 8766 · :443 → 8765 · :8443 → 49374"]
        REST["jarvis-rest-api :8766<br/>/health · /chat · /mcp/tools · /mcp/call · /memory"]
        MCPS["jarvis-mcp :8765/mcp<br/>23 tools: calculator, web, files, browser, memory, tasks"]
        ORCH["jarvis-orchestrator :8768<br/>task bridge"]
        HERMES["Hermes gateway (user service)<br/>webapp :9120"]
        OCODE["OpenCode server :49374"]
        WS["MCP workspace<br/>sync/{entityType}/{entityId}.json"]
    end

    subgraph External["External providers (fallback only)"]
        NV["NVIDIA NIM (verified free models)"]
        OC["OpenCode free models"]
    end

    UI --> AS --> IM
    UI --> MM
    UI --> MCP
    UI --> VM
    VM --> AS
    IM --> LC
    IM -. optional .-> FM
    IM --> TCM --> MCP
    SYNC --> MCP
    MCP -->|"HTTPS + Bearer<br/>URLSession"| TS
    TS --> REST
    REST --> MCPS
    MCPS --> WS
    MCPS --> ORCH
    REST -. future SSE .-> HERMES
    HERMES --> OCODE
    REST -. fallback providers .-> NV
    REST -. fallback providers .-> OC
    BG --> SYNC
    BG --> NM
    AI --> AS
```

**Layer responsibilities**

- **Views/AppState:** no inference on main thread beyond state updates; import/export uses
  security-scoped URLs.
- **InferenceManager / llama.cpp:** loads one local model at a time; token streaming on background
  task; tool calls are parsed from model output and executed via `ToolCallManager` → `MCPClient`.
- **MCPClient:** single HTTPS client to the REST bridge, Keychain-backed bearer token, maps MCP
  result content to text, 30 s timeout with task-group cancellation.
- **SecureSyncEngine:** offline queue persisted in `Documents/sync_changes.json`; uploads each
  change through `write_workspace_file` to `workspace/sync/...` when MCP connected.
- **EC2:** `jarvis-rest-api` is the only iOS-facing bridge; it proxies to `jarvis-mcp` locally.
  Hermes gateway and OpenCode remain internal; no service exposed publicly (Serve ≠ Funnel).

---

## 8. Phased Development Tasks & Acceptance Criteria

### Phase 0 — Build pipeline restoration (DONE)
- [x] Backup config + repo refs before changes.
- [x] Pin `macos-26-intel`; replace brew XcodeGen with prebuilt release download.
- [x] Fix all Swift 6 compile errors until unsigned IPA builds.
- **Acceptance:** CI success + artifact checksum recorded (§9). **Met** for `f1ac791`; re-verify `aed308c`.

### Phase 1 — Remote integration & contract repair (DONE, device verification pending)
- [x] Tailnet-only Tailscale Serve `:8444` → `127.0.0.1:8766`.
- [x] Point iOS MCP client at `https://jarvis-ec2.taildddc83.ts.net:8444`; persist token in Keychain.
- [x] Match REST bridge payload/response; parse MCP content text; legacy fallback.
- [x] Repair SecureSyncEngine to use `write_workspace_file`.
- [x] Update Info.plist ATS domain; add `UIBackgroundModes = fetch`.
- **Acceptance:** VM curl checks (done: 200/401/391); iOS build green; on-device connect test in Phase 2.

### Phase 2 — Physical device validation & model benchmarks (OWNER/HARDWARE REQUIRED)
1. Build IPA via CI, re-sign with SideStore/free Personal Team, install on iPhone 17.
2. Verify Tailscale app connected; test `GET https://jarvis-ec2.taildddc83.ts.net:8444/health`
   from device (watch for issue #19147 SSL failure).
3. Enter REST token in Settings (stored in Keychain); connect; confirm 23 tools listed; call
   `calculator` 17×23 → 391; call `vm_status`; test `SecureSyncEngine` produces
   `workspace/sync/...` file on VM.
4. On-device model tests with Instruments (Allocations + VM Tracker):
   - 1.1B Q4 (~0.62 GB) at 2K/4K context — record peak memory, prefill tok/s, decode tok/s.
   - 3B Q4 (~1.69 GB) at 2K/4K — record same; repeat multi-turn + background/foreground.
   - 7B Q4 (~3.93 GB) at 2K — opt-in only; confirm no jetsam with warning path.
5. Verify microphone/Speech permission prompts and local notification permission.
- **Acceptance:** ≥3B Q4 completes 10-turn conversation at 2K context without jetsam; tool call loop
  works end-to-end (model tool call → MCP → result → reply); device TLS check passes or fallback
  path chosen; results recorded in `docs/JARVIS_RECOVERY_AND_HANDOFF.md`.

### Phase 3 — Background refresh & local notifications
1. Register `BGAppRefreshTaskRequest` identifier in Info.plist (`BGTaskSchedulerPermittedIdentifiers`)
   and schedule from app foreground; handler runs quick health-check/sync only (no LLM).
2. Wire `JARVISBackgroundScheduler` pending task execution to `BGTaskScheduler` with expiration
   handler; local notification on completed remote task/health failure.
3. Respect `fetch` background mode (already added); test with Xcode debug launch
   `-BGTaskSchedulerPermittedIdentifiers` / simulated background fetch.
- **Acceptance:** scheduled refresh fires in Xcode debug test; expiration handled; no crash; no
  inference in background.

### Phase 4 — App Intents / App Shortcuts hardening
1. Ensure `JARVISAppIntents.swift` compiles into app target and `appintentsmetadataprocessor`
   emits metadata during `xcodebuild` (check build log / bundle `Metadata.appintents`).
2. Expose `SendChatMessage`, `GetModelInfo`, `GetMCPStatus`, `WebSearch` shortcuts; verify they
   execute on free-team install (known risk ❓; one third-party source says free Apple Development
   cert works; ad-hoc repack does not).
3. Add Shortcuts donate paths and App Shortcut phrases containing app name; respect 10-shortcut limit.
- **Acceptance:** shortcuts appear in Shortcuts app and run; if free-team execution fails, document
  exact error (`linkd requiresValidatedBundle`) and keep in-app actions working.

### Phase 5 — Files/model lifecycle & clipboard UX
1. Persist security-scoped bookmarks (`.withSecurityScope`) for externally referenced models;
   handle stale bookmark errors; keep copies inside `Documents/Models` for llama.cpp path access.
2. Add `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace` if Files-app model management
   is desired (reveals `Documents/`); add storage usage display and delete confirmations.
3. Add `UIPasteControl` in ChatView input area; avoid programmatic `UIPasteboard` reads.
4. Add download integrity check (size + optional SHA-256) and low-storage guard before download.
- **Acceptance:** import 1.1B GGUF from Files, relaunch, model still listed/loadable; paste control
  inserts text with no paste alert; storage deletion frees space.

### Phase 6 — Optional Foundation Models fallback (iOS 26+)
1. Guard with `#if canImport(FoundationModels)` + `@available(iOS 26.0, *)`.
2. `SystemLanguageModel.default.availability` check: handle `.available`, `.unavailable(.deviceNotEligible)`,
   `.unavailable(.modelNotReady)`, `.unavailable(.appleIntelligenceNotEnabled)`.
3. Use a separate `LanguageModelSession` with 4096-token budget; reserve tokens for instructions,
   tool schema and response; expose as "Apple Intelligence (on-device)" model option.
4. Verify behavior under free Personal Team; if entitlement blocks, leave feature off by default.
- **Acceptance:** availability state shown in UI; session responds and truncates correctly; no
  crash in simulator/device without Apple Intelligence.

### Phase 7 — Optional MLX Swift second engine (evaluation)
1. Prototype separate branch adding `mlx-swift` + `mlx-swift-lm`; do not ship both engines loaded.
2. Convert/obtain 4-bit MLX models; benchmark memory and tok/s vs llama.cpp on same device.
3. Ship only if it materially beats llama.cpp on memory or quality; otherwise keep research note.
- **Acceptance:** comparison table with peak memory/tok/s; keep llama.cpp as default.

### Phase 8 — Streaming chat & Hermes integration
1. Add authenticated SSE streaming mode to `jarvis-rest-api` `/chat` (or a new `/chat/stream`)
   with tailnet-only exposure; keep non-streaming fallback for older clients.
2. iOS `InferenceManager` consumes SSE via `URLSession.bytes(for:)`, updates message incrementally,
   cancels cleanly on stop.
3. Document Hermes gateway endpoints after verifying their auth/schema; do not depend on
   unauthenticated 40645/46443 listeners until verified.
- **Acceptance:** 3B local model streams tokens to UI; remote `/chat/stream` streams via curl and
  iOS; cancellation stops generation and releases resources.

### Phase 9 — Security & operational hardening (OWNER ACTION)
- Rotate inline `JARVIS_API_TOKEN` in `jarvis-rest-api.service`; move to root-owned 0600
  EnvironmentFile; update iOS Keychain token.
- Bind MCP 8765 to loopback and/or add auth/Tailscale ACLs (currently tailnet Serve `/` exposes it).
- Restrict EC2 security group and host firewall; stop/bind-loopback test HTTP :8080.
- Decide backup encryption/retention.
- **Acceptance:** `verify-jarvis.sh` and `verify_all.py` pass; no secret in unit files with
  world-readable perms; `/mcp/tools` auth policy documented.

### Phase 10 — TailscaleKit evaluation (decision gate)
- Evaluate embedding TailscaleKit only if requiring the user to install the Tailscale app is
  unacceptable. Requires Go build, framework size ~70 MB, auth key handling, foreground
  reconnection behavior. **Acceptance:** prototype connects to `jarvis-ec2` via
  `URLSessionConfiguration.tailscaleSession` and passes `/health`.

---

## 9. Build & Test Results (honest record)

| Check | Command / run | Result | Evidence |
|---|---|---|---|
| Config backup | `jarvis-backup.sh` | ✅ | `/home/ec2-user/backups/opencode-kali-migration/20261228T053412Z` (32 files, 32 MB) |
| Git bundle backup | repo bundle | ✅ | `~/backups/opencode-kali-migration/repo-20261228/` (chmod 600) |
| CI run `52235144843` | `f1ac791` on `macos-26-intel` | ✅ success (3m34s) | unsigned IPA 5,292,021 bytes; SHA-256 `00635177216645ad0023edb04cad5f5a97d5ead33c7e3f7522ba9599db011131` |
| CI run `52235677457` | `aed308c` integration batch | ✅ success (3m36s) | unsigned IPA 5,295,636 bytes; SHA-256 `da23cbe5127be28677b6141e879150776392731aa9e19a7339ff95307a15dc59`; contains `Metadata.appintents`; `UIBackgroundModes=[fetch]` |
| CI run `52236532932` | `8c8d502` docs-only delta from `aed308c` | ❌ job not started — **GitHub Actions billing/spending limit** (`recent account payments have failed or your spending limit needs to be increased`) | **OWNER_ACTION_REQUIRED**: resolve GitHub Billing & plans; no source changed (`git diff --name-status aed308c..8c8d502` = 3 docs files) |
| CI run `52236645998` | `279560e` docs-only update | ❌ job not started — same GitHub Actions billing/spending limit error | Source still identical to verified `aed308c`; owner action unchanged |
| REST bridge live | `curl https://jarvis-ec2.taildddc83.ts.net:8444/...` | ✅ | `/health` 200; `/mcp/tools` 200 (23 tools); `/mcp/call` 401 unauth / 200 auth (`391`) |
| Tailscale Serve | `sudo tailscale serve status` | ✅ | `:8443`→49374, `:8444`→8766, root→8765; all "tailnet only" |
| `verify-jarvis.sh` | re-run after changes | ✅ PASS=30 FAIL=0 INFO=2 (rc=0) | backup `20261228T060345Z` verified; services active |
| `verify_all.py` | re-run after changes | ✅ 5 passed, 0 failed — ALL PASS | compile 70 files; lab smoke 30/30; research smoke 20/20; bot active; secrets clean (167 files) |
| Physical iPhone 17 test | Tailscale app + SideStore IPA | **BLOCKED (OWNER_ACTION_REQUIRED)** | VM has no Xcode/device/USB; install + TLS/model benchmark on device |
| Kali remote | `kali-bridge.sh status` | **WAITING_FOR_RESOURCE** | kali offline ~2h on tailnet; no remote execution attempted |

### 9.1 Integration run `52235677457` (commit `aed308c`)

- **Result:** ✅ success in 3m36s on `macos-26-intel` (job `161533328153`).
- **Artifact:** `JARVISApp-unsigned-ipa-52235677457` (zipped artifact 5,254,581 bytes).
- **IPA:** `JARVIS-unsigned.ipa`, 5,295,636 bytes, SHA-256
  `da23cbe5127be28677b6141e879150776392731aa9e19a7339ff95307a15dc59`.
- **IPA inspection:** contains `Payload/JARVIS.app/JARVIS` (arm64 app binary, 2,391,896
  bytes), `Frameworks/llama.framework`, `Metadata.appintents/version.json` and
  `Metadata.appintents/extract.actionsdata` (8,291 bytes — App Intents metadata emitted by
  xcodebuild). Embedded `Info.plist` decoded:
  `CFBundleIdentifier=com.sanju.jarvis.agi`, `MinimumOSVersion=17.0`, `UIDeviceFamily=[1,2]`,
  `UIBackgroundModes=['fetch']`, `NSAppTransportSecurity.NSExceptionDomains` contains only
  `jarvis-ec2.taildddc83.ts.net`, `NSAllowsArbitraryLoads=false`.
- **Caveat:** unsigned IPA; device install requires SideStore/free Personal Team re-signing
  (7-day expiry). App Intents metadata presence does not prove shortcut execution on device.

### 9.2 Verification scripts (run 2026-12-28 ~06:05 UTC)

| Check | Result | Evidence |
|---|---|---|
| `~/.config/opencode/scripts/verify-jarvis.sh` | ✅ **PASS=30 FAIL=0 INFO=2** (rc=0) | Backup checksum check passes on `20261228T060345Z`; all 5 services active; MCP/REST/Tailscale checks pass; Kali offline INFO expected |
| `~/jarvis-lab/scripts/verify_all.py` (system `/usr/bin/python3`) | ✅ **5 passed, 0 failed — ALL PASS** | compile py_compile OK (70 files); lab smoke 30/30 ALL PASS; research smoke 20/20 ALL PASS; jarvis-bot active; secret scan clean (167 text files) |

**Pre-existing VM regression discovered and fixed during verification:**
`~/jarvis-lab/tools/__init__.py` had an uncommitted edit that added `list_workspace` but
accidentally deleted `run_tool`, `_USER_SCOPED_TOOLS`, `_error`, and `__all__`, breaking
`agent.core`, `bot_telegram`, lab smoke (13/16) and research smoke. Fixed on 2026-12-28 by
restoring the HEAD implementation from `git show HEAD:tools/__init__.py` and re-applying the
`list_workspace` function/schema/dispatch entry without discarding that work. Broken copy
preserved at `/tmp/opencode/tools_init_broken_20261228.py`; pre-fix snapshot exists in backup
`20261228T060345Z` (`jarvis-lab.uncommitted.diff`). No other jarvis-lab files were changed.

**Newer backup:** `/home/ec2-user/backups/opencode-kali-migration/20261228T060345Z`
(32 files, 34 MB, SHA256SUMS present) created before verification fixes; contains updated
plan doc, jarvis-lab fix snapshot, and all repo bundles/diffs.

---

## 10. Risks & Open Questions

1. **On-device TLS to Tailscale Serve (#19147)** — open Tailscale bug reports SSL errors from
   iOS to `*.ts.net` Serve endpoints. Device test is mandatory; fallback is raw tailnet IP with
   ATS exception or TailscaleKit.
2. **8 GB memory ceiling** — 7B Q4 is marginal; iOS jetsam kills apps without crash logs. Keep
   default ≤3B Q4; measure with Instruments; add memory warnings and model-unload behavior.
3. **Free-team 7-day expiry** — weekly re-sign/reinstall; may reset permissions; SideStore
   LocalDevVPN refresh mitigates. Document user workflow.
4. **App Intents on free team** — only one third-party source confirms execution under free
   Apple Development cert; verify on device; ad-hoc repack not sufficient.
5. **Foundation Models under free team** — on-device API has no entitlement per source audit, but
   untested on device; PCC/adapters require managed entitlement (not available).
6. **No push notifications** — autonomy notifications must be local scheduled/triggered by app
   foreground/background refresh, not server push.
7. **Hermes gateway API surface** — listeners observed (9120 webapp health, 40645 auth error)
   but no documented iOS integration tested; use `jarvis-rest-api` as stable bridge and verify
   Hermes endpoints before depending on them.
8. **Backend secret hygiene** — `jarvis-rest-api.service` has inline token with 0644 permissions
   (existing audit finding); rotate/move to 0600 EnvironmentFile with owner approval.
9. **Streaming** — `/chat` non-streaming today; long generations risk timeout/UX; Phase 8 adds SSE.
10. **VM cannot verify iOS runtime** — all iOS compile/package checks are CI-only; runtime behavior
    requires physical device.
11. **GitHub Actions billing block (2026-12-28 ~06:08 UTC)** — runs `52236532932` (`8c8d502`) and
    `52236645998` (`279560e`) were not started: "recent account payments have failed or your
    spending limit needs to be increased." Previous run `52235677457` (`aed308c`, identical source)
    succeeded. Owner must resolve GitHub Billing & plans before future CI builds; do not retry-spam.

---

## 11. Sources (from research pass, fetched 2026-12-28 unless noted)

**Apple primary sources (✅):**
- iPhone 17 specs: https://www.apple.com/iphone-17/specs/
- Apple Intelligence availability/storage: https://support.apple.com/en-us/121115
- Foundation Models: `systemlanguagemodel.md`, TN3193 context-window technote
- Core AI: https://developer.apple.com/documentation/coreai ; https://github.com/apple/coreai-models
- Core ML stateful models: https://apple.github.io/coremltools/docs-guides/source/stateful-models.html
- App Shortcuts: https://developer.apple.com/documentation/appintents/app-shortcuts
- Siri entitlement scope: `com.apple.developer.siri` docs; Xcode "Configuring Siri support"
- Files / security scope: `UIDocumentPickerViewController`, `startAccessingSecurityScopedResource()`,
  `UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`
- Clipboard: https://developer.apple.com/documentation/uikit/uipastecontrol
- Notifications: `asking-permission-to-use-notifications`, `scheduling-a-notification-locally-from-your-app`
- Background: `BGAppRefreshTask` docs
- Local Network privacy: TN3179; ATS: `NSAllowsLocalNetworking` docs
- Free account capabilities: https://developer.apple.com/help/account/reference/supported-capabilities-ios
- Free provisioning limits: https://developer.apple.com/help/account/basics/about-your-developer-account
- App Store requirements: https://developer.apple.com/news/upcoming-requirements/

**Repos / secondary sources (📄):**
- llama.cpp build/xcframework docs; `ggml-common.h`; discussion #4508 A-series benchmarks
- `mattt/llama.swift` GitHub API
- `ml-explore/mlx-swift` `Package.swift`; `ml-explore/mlx-swift-lm` 3.33.0
- `tailscale/libtailscale` `swift/README.md`; `tailscale/aperture-plus`;
  issue https://github.com/tailscale/tailscale/issues/19147
- `sozercan/kaset` ADR-0033 (App Intents under free Personal Team)
- `john-rocky/apple-silicon-llm-bench` iPhone 17 Pro results
- Pythonista 3 App Store listing + FAQ; jailbreak trackers (myiosjailbreak/iclarified/tweakios)
- Wikipedia `Apple A19`, `iOS 27`; Geekbench iPhone 17 device page

---

## 12. Handoff Notes

- **Last verified green build:** run `52235677457` on `aed308c` (IPA SHA-256
  `da23cbe5127be28677b6141e879150776392731aa9e19a7339ff95307a15dc59`, build 3m36s);
  prior green build `52235144843` on `f1ac791`.
- **Reversible VM change:** Tailscale Serve mapping on port `8444`. To remove:
  `sudo tailscale serve --https=8444 off`. Existing `:443`→8765 and `:8443`→49374 preserved.
- **Next action requiring owner/hardware:** resolve the GitHub Actions billing/spending-limit
  block (run `52236532932` was not started), then install the unsigned IPA from run
  `52235677457`/`aed308c` via SideStore on the physical iPhone 17; verify TLS to
  `https://jarvis-ec2.taildddc83.ts.net:8444/health`, connect MCP with Keychain token, and run
  model memory/tok/s benchmarks (Phase 2).
- **Backup reference:** initial `/home/ec2-user/backups/opencode-kali-migration/20261228T053412Z`;
  latest `/home/ec2-user/backups/opencode-kali-migration/20261228T060345Z` (34 MB, checksums present).
- **Recovery/handoff canonical doc:** `~/.config/opencode/docs/JARVIS_RECOVERY_AND_HANDOFF.md`.


---

## 13. 2026-12-30 Addendum — iOS app reliability, autonomy and installation

This section is an append-only update to the existing plan. It supersedes stale handoff notes above where the endpoint or latest build revision differs.

### 13.1 Current source improvements in progress

- Fixed the SwiftUI build blockers found in the 2026-12-30 GitHub Actions logs: duplicate row types, incorrect tool registry names, Markdown renderer returning Views wrapped in Text, bad initializer labels, timestamp formatting and invalid overlay alignment.
- Fixed tool registration so native tools are registered with both `JARVISToolRegistry` (discovery/audit) and `JARVISToolManager` (execution/App Intents).
- Replaced the old custom REST bridge assumption with MCP Streamable HTTP requests to the actual FastMCP endpoint.
- Current server URL: `https://jarvis-ec2.taildddc83.ts.net/mcp`. It requires the iPhone to be connected to the user's Tailscale tailnet.
- Added Siri App Shortcuts for Capture Thought, Start Research, JARVIS Status and Resume Last Task.
- Added a pending-approval queue for model-proposed writes and high-impact MCP tools. Read/search calls can run automatically; side effects pause until approved in Autonomous Lab.
- Agent Lab status now reflects actual local model, network, MCP, memory and scheduler state rather than static “online” placeholders.
- Research mission scheduling now requires a topic rather than enqueuing an empty remote task.
- Replaced placeholder background-task success responses with actual work or an explicit “not configured”/error result.
- Added iOS `BGAppRefreshTask` and `BGProcessingTask` registration, permitted identifiers and rescheduling. iOS chooses the actual time; this is not a persistent 24/7 daemon.

### 13.2 iOS 26 long-running execution opportunity

Apple's `BGContinuedProcessingTask` is a new iOS 26+ opportunity for user-initiated work that starts in the foreground and may continue after the app is backgrounded. The system displays progress and allows cancellation. GPU work in the background additionally requires the Background GPU Access entitlement; do not claim background GPU inference until the entitlement is available and device-tested.

Reference: https://developer.apple.com/documentation/backgroundtasks/performing-long-running-tasks-on-ios-and-ipados

### 13.3 Phone-only signing strategy

- **Best fully on-device signer when a valid certificate pair already exists:** Feather. It can sign and install an IPA locally from Files using a `.p12` certificate and matching `.mobileprovision` profile. It does not create a signing identity from nothing.
- **Free Apple Account route:** SideStore can sign/refresh on-device after it has been initially installed. Its official setup requires a computer, USB, Wi-Fi and iLoader for the initial bootstrap. Free Personal Team profiles expire after 7 days.
- **Avoid** uploading a private `.p12` and password to an unknown online signing service. Do not rely on revoked enterprise certificates or unverified “no-computer” install portals.

Detailed steps and decision tree: [PHONE_ONLY_SIGNING_AND_INSTALL.md](PHONE_ONLY_SIGNING_AND_INSTALL.md).

### 13.4 Current known blockers / verification still required

1. The 2026-12-30 builds up to commit `95e7c08` did not produce a current 2.0 IPA. Compile errors were found and corrected in subsequent commits; the latest CI run must finish before an artifact is claimed.
2. No physical iPhone test has yet verified the updated app's MCP Streamable HTTP handshake, tool listing, memory sync, local GGUF load, voice, App Shortcuts or background task behaviour.
3. Remote `start_research_mission` is still dependent on that MCP tool actually being present on the EC2 server. The app must surface “tool not found” rather than report a mission as started.
4. The iPhone 17 / iOS 26.6 installation signature must match the installed app's signing team to preserve its sandbox data during replacement. Back up the existing app's data before changing the signing team or uninstalling it.
5. A signed IPA and successful installation do not grant iOS root, private API access, arbitrary system-file access or an unbounded background daemon.

### 13.5 Acceptance gates before final IPA

- [ ] Latest macOS CI build succeeds and artifact checksum is recorded.
- [ ] IPA contains `Payload/JARVIS.app`, bundle ID `com.sanju.jarvis.agi`, arm64 executable and expected version/build.
- [ ] Signing route is chosen and verified before touching the currently installed app.
- [ ] Existing app memory/configuration is backed up.
- [ ] iPhone install and launch succeed on iOS 26.6.
- [ ] Tailscale MCP connection, discovery and one safe read tool pass.
- [ ] Destructive tool request enters approval queue and does not execute until approved.
- [ ] Local model import/inference, voice, Siri App Shortcuts and recovery after network loss are tested.
- [ ] Background-task test is user-initiated and reports actual iOS execution outcomes.

**Rule:** Do not label a feature “working” solely because its Swift code compiles. Mark it “built”, “CI-verified”, or “device-verified” distinctly.
