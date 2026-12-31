# Unsigned iOS Build Path — JARVIS AGI

**Purpose:** document how JARVIS iOS is compiled *unsigned* on macOS CI, and keep
that phase strictly separate from Apple code signing and physical-device
installation, which require an Apple ID/Developer account and never run in the
unsigned CI workflow.

Repo: `/home/ec2-user/jarvis-ios` (origin `Sanjugill84/jarvis-ios`)
Prebuilt unsigned IPA: release `v1.0.0-unsigned.2`, from `master` @ `9adef4d`,
CI run `52679687146` (artifact `JARVISApp-unsigned-ipa-52679687146`)
SHA-256: `1f1fee0494113db7ebd6c6857018177cd1317bf100f4ee2a8ebcefc1e31c4849`
(5,699,867 bytes — verified 2026-12-31 on this Linux host with
`scripts/verify-ipa.sh`: 16 PASS / 0 FAIL / 0 WARN; supersedes
`v1.0.0-unsigned.1` @ `aed308c`, sha256 `da23cbe5…5dc59`)

---

## Phase separation (the rule)

| Phase | What happens | Needs Apple credentials? | Runs in unsigned CI? |
|---|---|---|---|
| **1. Compile (unsigned)** | `xcodebuild build` with `CODE_SIGNING_ALLOWED=NO`, `CODE_SIGNING_REQUIRED=NO`, empty `CODE_SIGN_IDENTITY`/entitlements → `.app` bundle → unsigned `.ipa` (zip of `Payload/`) | No | **Yes** |
| **2. Sign (Apple)** | `codesign` + `.mobileprovision` + `xcodebuild -exportArchive` with a team ID, or Xcode Organizer upload / notarization | Yes (Apple ID or Developer Program) | **No** — never in unsigned workflow |
| **3. Install (device)** | USB via `ideviceinstaller`, or on-device re-signing with SideStore/siboot using a free Apple Account (7-day cert), or TestFlight | Yes | **No** |

**Never mix phases:** the unsigned CI job must not touch `.p12`, `.mobileprovision`, `CODE_SIGN_IDENTITY`, or `ideviceinstaller`. Signing and installation are manual/off-CI steps documented below.

---

## Phase 1 — Unsigned compilation (macOS CI)

Runner: `macos-26-intel` (Xcode latest, selected via `xcode-select -switch`). Swift toolchain comes with Xcode. `xcodegen` is installed from the official prebuilt release zip (Homebrew builds from source and is too slow on the Intel image).

Build command (from `.github/workflows/build-ios.yml`, lines 57-71):

```bash
xcodebuild \
  -project JARVISApp.xcodeproj \
  -scheme JARVISApp \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGN_ENTITLEMENTS="" \
  build
```

Project generation (XcodeGen from `project.yml`) precedes the build:

```bash
swift package resolve            # resolves Dependencies/llama.swift (local path dep)
xcodegen generate                # produces JARVISApp.xcodeproj
```

Packaging (from build-ios.yml lines 73-87):

```bash
APP_PATH=$(find build/DerivedData/Build/Products/Release-iphoneos \
             -maxdepth 1 -name 'JARVIS.app' -type d | head -1)
rm -rf Payload JARVIS-unsigned.ipa
mkdir -p Payload
cp -R "$APP_PATH" Payload/JARVIS.app
zip -r -X JARVIS-unsigned.ipa Payload/
shasum -a 256 JARVIS-unsigned.ipa
```

Artifact: `JARVIS-unsigned.ipa`, uploaded via `actions/upload-artifact@v4`
(name `JARVISApp-unsigned-ipa-${{ github.run_id }}`).

### How to prove the result is unsigned

Run on any macOS host with the built `.app` or extracted IPA:

```bash
codesign -dv Payload/JARVIS.app          # must fail: "code object is not signed"
test ! -e Payload/JARVIS.app/embedded.mobileprovision
test ! -d Payload/JARVIS.app/_CodeSignature
```

`scripts/verify-ipa.sh` is Linux/macOS portable (python3 plistlib, not PlistBuddy) and checks: valid ZIP, `Payload/*.app`, `Info.plist` parses, bundle ID `com.sanju.jarvis.agi`, `MinimumOSVersion 17.0`, executable is a Mach-O binary, ATS exception domain `jarvis-ec2.taildddc83.ts.net`, `NSAllowsArbitraryLoads` disabled, `UIBackgroundModes` includes `fetch`, usage descriptions present, **no** `embedded.mobileprovision`, **no** `_CodeSignature/`, no `.p12`/`.mobileprovision` anywhere. Result on the prebuilt IPA: PASS=16 FAIL=0 WARN=0.

---

## Phase 2 — Apple code signing (NOT in CI)

Requires a Mac with Xcode and an Apple ID (free Personal Team) or paid Apple Developer Program.

1. Sign in to Xcode with the Apple ID → Xcode creates a Personal Team.
2. Build/archive as in Phase 1, then export with an `ExportOptions.plist` that sets
   `method` (`development`, `ad-hoc`, or `app-store`) and a non-empty `teamID`.
   Current repo `ExportOptions.plist` uses `method: development` with an empty
   `teamID` and `signingStyle: Automatic` — it is inconsistent with
   `project.yml` (`CODE_SIGN_STYLE: Manual`, `CODE_SIGNING_ALLOWED: NO`) and is
   only suitable for a personal-team local build after a team ID is filled in.
3. `codesign -dv` should show a valid Authority chain; `embedded.mobileprovision`
   and `_CodeSignature/` appear inside the app bundle — the IPA is then signed
   and must NOT be distributed as the unsigned artifact.

Free Personal Team limits: sideload to own devices only, 7-day certificates, no
push notifications (APNs), no iCloud/App Groups/associated domains — all
consistent with the app's entitlements (`JARVISApp.entitlements`: `get-task-allow`,
`UNUserNotificationCenter` only) and `Info.plist` (no push-related keys).

---

## Phase 3 — Physical-device installation (NOT in CI)

Options, in order of effort:

1. **USB install (local Mac):** `ideviceinstaller -u <UDID> -i <signed IPA>` after
   `idevice_id -l` confirms a trusted, USB-connected iPhone. `build-ios.sh --install`
   automates this (needs `libimobiledevice`: `brew install libimobiledevice`).
2. **On-device signing (no Mac, free Apple Account):** install the unsigned IPA with
   SideStore or siboot; the on-device signer applies a free-account certificate
   (7-day, renewable). This is the intended path for the unsigned artifact:
   `scripts/release-unsigned-ipa.sh` stages it with a manifest noting
   "Sign on-device with siboot or SideStore using a free Apple Account."
3. **TestFlight / App Store:** requires paid Developer Program, App Store Connect
   upload, review — not configured in this repo.

Target device per `BUILD_MANIFEST.md`: iPhone 17 (iPhone18,3), iOS 26.6, Build 23G71.
No public jailbreak exists for iPhone 17/A19 on iOS 26.6, so on-device signing via
SideStore/siboot (free Apple Account) is the only credential-free installation path.

---

## Files reviewed (build configuration)

| File | Finding |
|---|---|
| `.github/workflows/build-ios.yml` | GitHub Actions unsigned build on `macos-26-intel`; XcodeGen from prebuilt binary; `CODE_SIGNING_ALLOWED=NO`/`CODE_SIGNING_REQUIRED=NO`; produces `JARVIS-unsigned.ipa` artifact. Noise: `codesign -dv` step (lines 94) runs on an unsigned app (harmless, `|| true`, misleading). `PlistBuddy` is macOS-only — fine for macOS CI. |
| `codemagic.yaml` | Codemagic equivalent of the same unsigned pipeline. Billing-blocked per context; not pushed to GitHub (missing workflow scope). Format differs from `build-ios.yml` but covers the same steps. |
| `build-ios.sh` | **BUG fixed (line 11):** `IOS_PROJECT="$SCRIPT_DIR/jarvis-ios"` resolved to a nonexistent nested `jarvis-ios/` directory, breaking `cd` + `swift package resolve`. Changed to `IOS_PROJECT="$SCRIPT_DIR"` (script lives in repo root). Also note: `swift build -c release` builds a macOS executable (not an iOS bundle); the real iOS artifact comes from the `xcodebuild archive`/`exportArchive` steps. |
| `project.yml` | XcodeGen project: iOS 17.0 deployment target, `com.sanju.jarvis.agi`, Swift 6.0, C++20, bitcode off, `CODE_SIGN_STYLE: Manual` with empty signing identity — consistent with unsigned builds. `INFOPLIST_FILE: JARVISApp/ios/Resources/Info.plist` (exists). `llama-swift` package maps to local `Dependencies/llama.swift`, product `LlamaSwift`. |
| `Package.swift` | `swift-tools-version: 6.0`, local path dependency `Dependencies/llama.swift`, executable target `JARVISApp` at `JARVISApp/Sources`. SPM cannot produce an iOS `.app` bundle (no Info.plist handling on Linux/macOS `swift build`) — xcodebuild is the required iOS path. |
| `ExportOptions.plist` | `method: development`, empty `teamID`, `signingStyle: Automatic` — inconsistent with `project.yml` manual signing; only usable locally after filling in a Personal Team ID. |
| `JARVISApp/JARVISApp.entitlements` | `get-task-allow: true`, `UNUserNotificationCenter: true` only — consistent with free Personal Team; no paid-only entitlements. |
| `JARVISApp/ios/Resources/Info.plist` | Bundle ID `com.sanju.jarvis.agi`, exec `JARVIS`, iOS 17 min, ATS exception domain `jarvis-ec2.taildddc83.ts.net` (HTTPS only), `UIBackgroundModes: fetch`, usage descriptions for mic/speech/local-network/file-provider. Consistent and complete for the features used. |
| `scripts/verify-ipa.sh` | Portable IPA verification (Linux + macOS), used to verify the prebuilt unsigned IPA: PASS=16/FAIL=0/WARN=0. |
| `scripts/release-unsigned-ipa.sh` | Release staging from a verified unsigned IPA (dry-run by default), never signs or touches credentials. |

---

## Source-level analysis (Swift files)

All 27 Swift files under `JARVISApp/Sources/` were reviewed, plus the orphaned
`JARVISApp/src/` tree. Key references below are `JARVISApp/Sources/<path>:<line>`.

### Missing / orphaned files (no build break, but confusing)

- `JARVISApp/src/JARVISApp.swift:4` — a second `@main struct JARVISApp` stub with
  its own `ContentView`/`ModelLoader` duplicates. Not compiled: SPM target path is
  `JARVISApp/Sources` and `project.yml` sources also cover only `JARVISApp/Sources`.
  Dead code; recommend deleting or moving to an archive branch.
- `JARVISApp/src/ContentView.swift`, `JARVISApp/src/ModelLoader.swift` — same,
  orphaned duplicates of `Sources/Views/ContentView.swift` and a simulated
  (non-functional) model loader. The real UI uses `Sources/Views/*`.

### Types referenced but defined elsewhere (all present)

`JARVISApp.swift:6-14` composes managers that all exist:
`JARVISToolManager` (`ToolSDK/Protocols/ToolProtocol.swift:339`),
`JARVISIdentityManager` (`NativeCore/Identity/JARVISIdentityManager.swift:72`),
`JARVISPermissionManager` (`NativeCore/Identity/JARVISPermissionManager.swift:47`),
`SecureSyncEngine` (`NativeCore/Sync/SecureSyncEngine.swift:60`),
`JARVISBackgroundScheduler` (`NativeCore/Scheduler/JARVISBackgroundScheduler.swift:71`),
`JARVISNotificationManager` (`NativeCore/Scheduler/JARVISNotificationManager.swift:55`),
`DeviceCapabilityRegistry` (`NativeCore/DeviceCapabilityRegistry.swift:91`),
`ModelCapabilityRouter` (`ModelRouter/ModelCapabilityRouter.swift:185`),
`JARVISIntentDonator` (`AppIntents/JARVISAppIntents.swift:165`).

`ToolRegistry.swift:111-114` `registerAllJARVISTools()` references
`CaptureThoughtTool`, `DeviceDiagnosticsTool`, `StartResearchMissionTool` — all
present in `ToolSDK/Tools/`.

### API usage consistency issues to verify on macOS (headers not available on Linux)

`llama.swift` is a binary XCFramework target (`Dependencies/llama.swift/Package.swift:20-26`,
llama.cpp b13368) downloaded at build time; its C headers are not in the repo, so
the calls below in `LlamaCppWrapper.swift` could not be compiled here and must be
verified against the downloaded `llama` module on macOS:

- `:36` `llama_model_load_from_file(path, params)` — `path` is a Swift `String`; the
  C API takes `UnsafePointer<CChar>`. Swift does not implicitly bridge `String`
  to `UnsafePointer<CChar>`; likely needs `path.withCString`.
- `:147` `llama_memory_clear(mem, true)` — C imports as `llama_memory_clear(_:data:)`;
  the call is missing the `data:` label.
- `:166` `llama_batch_ext_add_token(batch, 0, token)`, `:171`
  `llama_batch_ext_set_pos(batch, idx, &pos)`, `:176`
  `llama_batch_ext_set_output_logits(batch, lastIdx, true)` — missing argument
  labels (`idx:`, `pos:`); also the `llama_batch_ext_*` API and `llama_process`
  (`:178`) may not exist in llama.cpp b13368 (the unified `llama_process` API
  postdates some b13xx releases). Confirm symbol-by-symbol against the XCFramework
  headers before the first Xcode build.

### Verified bug (reproduced on Linux Swift 6.3.3)

`MCPClient.swift:134`:
```swift
let inputSchema = (toolDict["inputSchema"] as? [String: AnyCodable]) ?? [:]
```
`JSONSerialization` produces `NSString`/`NSNumber` values, so the conditional cast
to `[String: AnyCodable]` always fails at runtime and every discovered MCP tool
gets an empty input schema (`[:]`). Reproduced in isolation on Linux:
cast result count 0 where 2 keys were expected. Fix: decode the schema through
`AnyCodable` (e.g. `JSONDecoder().decode([String: AnyCodable].self, from:)` on the
raw JSON data) instead of casting the already-deserialized `[String: Any]`.

### Portability notes (Linux Swift 6.3.3, via Swiftly)

- 14 Foundation-only files typecheck cleanly under Swift 6.3.3 on Linux
  (`Models.swift`, `ToolProtocol.swift`, `ToolRegistry.swift`, all 3
  `ToolSDK/Tools`, `MemoryManager.swift`, `ToolCallManager.swift`,
  `JARVISPermissionManager.swift`, `JARVISBackgroundScheduler.swift`,
  `SecureSyncEngine.swift`, `ModelCapabilityRouter.swift`,
  `DeviceCapabilityRegistry.swift`, plus `MCPClient.swift` with scratch-only
  stubs for Apple frameworks):
  - `MCPClient` imports `Combine` (line 2) but only declares an unused
    `cancellables` property — Apple-only import, unused on iOS too.
  - `MCPClient`, `ModelCapabilityRouter.validate`, `ModelManager.downloadModel`
    use `URLSession`, which on Linux lives in the separate `FoundationNetworking`
    module (not `Foundation`).
  - `ModelManager.importModel` uses `URL.startAccessingSecurityScopedResource()`
    (Darwin-only) unconditionally — needs an `os(iOS)` guard for Linux builds.
- Not Linux-compilable (expected, Apple frameworks): `LlamaCppWrapper` (C `llama`
  API), `InferenceManager` (`LlamaSwift`), `VoiceManager` (`AVFoundation`,
  `Speech`), `NetworkMonitor` (`Network`), `JARVISIdentityManager` (`Security`),
  `JARVISNotificationManager` (`UserNotifications`), all `Views/` (SwiftUI),
  `AppIntents/` (App Intents).
- Runtime-tested on Linux: `scripts/verify-ipa.sh` against
  `dist-release/JARVIS-unsigned.ipa` — PASS=16, FAIL=0, WARN=0; SHA-256 matches
  `dist-release/SHA256SUMS` and `release-manifest.json`.

---

## Recommendations

1. Keep `.github/workflows/build-ios.yml` as the canonical unsigned CI workflow
   (remove or silence the harmless `codesign -dv` noise at line 94).
2. Fill in `ExportOptions.plist` `teamID` only for local Personal Team signing;
   leave CI unsigned (`CODE_SIGNING_REQUIRED: NO`).
3. Verify `LlamaCppWrapper` llama.cpp C API calls against the b13368 XCFramework
   headers on the first macOS build (items listed above).
4. Fix `MCPClient.swift:134` input-schema cast so discovered tools carry their real
   schemas.
5. Do not put `.p12`/`.mobileprovision`, `CODE_SIGN_IDENTITY`, or
   `ideviceinstaller` steps in any workflow job that publishes an "unsigned"
   artifact; signing (Phase 2) and installation (Phase 3) remain off-CI.
6. Publish the unsigned IPA via `scripts/release-unsigned-ipa.sh` (dry-run by
   default; `--publish --tag` to create the GitHub Release) and install on-device
   with SideStore/siboot using a free Apple Account — no jailbreak needed and none
   exists for iPhone 17/iOS 26.6 anyway.