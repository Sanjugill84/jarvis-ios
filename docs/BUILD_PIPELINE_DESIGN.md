# JARVIS iOS — Build Pipeline Design, Validation & Blocker Assessment

**Target:** iPhone 17 (iPhone18,3, A19/arm64e), iOS 26.6 Build 23G71
**Repo:** Sanjugill84/jarvis-ios (private), local clone `/home/ec2-user/jarvis-ios`, branch `feature/no-laptop-deploy`
**Status:** Release pipeline designed, staged, and verified. Automated CI build is BLOCKED (billing/runner — see §9).

---

## 1. Pipeline architecture (no laptop, no on-host Xcode)

The host is Kali Linux with no Xcode/Swift, so every iOS-native stage must run on macOS compute. The pipeline is split into two halves that never touch secrets:

```
┌─────────────────────┐   unsigned IPA   ┌──────────────────────────┐
│  CI build (macOS)   │─────────────────►│  Release stage (Linux)   │
│  GitHub Actions     │                  │  verify → manifest → ship│
│  macos-26-intel     │                  │  release-unsigned-ipa.sh │
│  CODE_SIGNING=NO    │                  │  verify-ipa.sh (gate)    │
└─────────────────────┘                  └──────────────────────────┘
        ▲                                              │
        │                                              ▼
        │                                     GitHub Release + assets
        │                                              │
        │                                      secure delivery (GitHub / tailnet :8445)
        │                                              │
        └─────────────── on-device signing ◄───────────┘
              (siboot / SideStore, free Apple ID)
```

**Stages**
1. **Build** — macOS runner (GH Actions `macos-26-intel` or Codemagic macOS M2/M4): `xcodebuild -sdk iphoneos -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build` → `Payload/JARVIS.app` → unsigned `JARVIS-unsigned.ipa`.
2. **Validate** — `scripts/verify-ipa.sh` gate (Linux-portable): ZIP integrity, Payload/`*.app`, Info.plist via `plistlib`, bundle ID `com.sanju.jarvis.agi`, min iOS ≤ 17.0, arm64 Mach-O executable, ATS exception `jarvis-ec2.taildddc83.ts.net`, `NSAllowsArbitraryLoads` off, background modes `fetch`, usage descriptions, **unsigned** (no `embedded.mobileprovision`, no `_CodeSignature`, no `.p12`/`.mobileprovision` inside archive), `llama.framework` bundled.
3. **Release** — `scripts/release-unsigned-ipa.sh`: re-runs the verify gate, stages IPA + `SHA256SUMS` + `release-manifest.json` (source commit, branch, CI run id, sha256, size, `signed: false`), default **dry run**; `--publish --tag` creates a GitHub Release with the three assets.
4. **Deliver** — GitHub Release assets (private repo, browser_download_url) + tailnet-only mirror `https://jarvis-ec2.taildddc83.ts.net:8445/JARVIS-unsigned.ipa` (verified 2026-12-28) with `INSTALL.txt` and `SHA256SUMS` next to it. On-device install via `siboot install` (docs/IOS_NO_LAPTOP_INSTALL.md) or SideStore import + Xcode/USB fallback.
5. **Sign on device** — free Apple ID via siboot/SideStore (7-day certificate, refreshable); paid path uses zsign/rcodesign-compatible re-signing with a 1-year `.p12`/profile (see §4).

---

## 2. IPA validation — verified on the current artifact

`scripts/verify-ipa.sh` was executed against `dist-release/JARVIS-unsigned.ipa`: **PASS=16, FAIL=0, WARN=0**. SHA-256 `da23cbe5127be28677b6141e879150776392731aa9e19a7339ff95307a15dc59`, 5,295,636 bytes.

| Check | Result |
|---|---|
| valid ZIP (`unzip -t`) | PASS |
| `Payload/JARVIS.app` bundle | PASS |
| Info.plist parses (python3 plistlib) | PASS |
| Bundle ID `com.sanju.jarvis.agi` | PASS |
| Display name "JARVIS AGI" | PASS |
| Version 1.0 (build 1) | PASS |
| MinimumOSVersion 17.0 ≤ required 17.0 | PASS |
| Executable `JARVIS`: Mach-O 64-bit arm64 | PASS |
| ATS exception domain `jarvis-ec2.taildddc83.ts.net` | PASS |
| `NSAllowsArbitraryLoads` not enabled | PASS |
| `UIBackgroundModes` includes `fetch` | PASS |
| Usage descriptions present (mic, speech, local network, file provider) | PASS |
| No `embedded.mobileprovision` | PASS |
| No `_CodeSignature/` | PASS |
| No `.p12`/`.mobileprovision` in archive | PASS |
| `Frameworks/llama.framework` bundled | PASS |
| SHA-256 digest recorded | PASS |

The release script reproduces the identical SHA-256 from the same IPA — reproducible staging confirmed (dry run exit 0).

**Release gate policy:** any check failure aborts the release before anything is staged or published. `--keep` preserves the extraction workdir for diagnostics.

---

## 3. Signing pipeline

CI builds are **deliberately unsigned** (`CODE_SIGNING_ALLOWED=NO`, no `.p12`, no provisioning profile in repo — `.gitignore` excludes all signing material). Signing happens on the device at install time.

**Path A — free Apple Account (current, no cost)**
- Device: iPhone 17, iOS 26.6, pairing file already imported (Lockdown + RemotePairing records), Developer Mode on, Tailscale + Wi-Fi on.
- Install: `siboot install ~/Documents/JARVIS.ipa` (download IPA over tailnet :8445 or GitHub Release, verify sha256 first), enter Apple ID + verification code **inside siboot only**, then trust the Apple Account in Settings › VPN & Device Management.
- Certificate lifetime: 7 days → refresh with `siboot refresh` (pairing file makes VPN step unnecessary). Limits: 3 sideloaded apps at once, 10 App IDs/7 days.
- Caveat (docs/IOS_SIGNING_TOOL_AUDIT.md §2): stock ldid signatures are NOT iOS-26-valid; on-device signers (siboot's own signer, SideStore) must emit SHA-256-only CodeDirectory, full 32-byte CMS hash-agility attribute, Apple-canonical DER entitlements, CS_EXECSEG. Siboot's signer validity on iOS 26.6 is **unverified** — must be proven by install + launch on the physical device (install success + launch death Code=85 is the known iOS 26 trap).

**Path B — paid ($99/yr Apple Developer or ~$7–$20/yr third-party .p12)**
- Sign IPA on macOS/Linux with zsign/rcodesign (apple-codesign) producing iOS-26-valid signatures; import `.p12` + mobileprovision into SideStore/Feather-style on-device signer for 1-year profiles; updates re-signed + reinstalled from the kept IPA.
- Enables APNs, iCloud, App Groups, TestFlight if later needed.

**Never:** CI signing (no secrets in repo), no laptop-side codesign, no repeated CI retries while billing is unresolved.

---

## 4. Release versioning

- **In-project versions:** `MARKETING_VERSION: 1.0`, `CURRENT_PROJECT_VERSION: 1` (project.yml target settings; Info.plist `CFBundleShortVersionString` / `CFBundleVersion`).
- **Release tags:** `v<marketing>.<build>-unsigned.<n>`, e.g. `v1.0.0-unsigned.1` (published 2026-12-28T10:15:59Z, targets master, assets: IPA + SHA256SUMS + release-manifest.json). Existing local tag `rollback-pre-sidestore` is unrelated to versioning.
- **Release notes:** state unsigned status, SHA-256, signing instructions (siboot/SideStore, free Apple Account, 7-day cert), no credentials in the release.
- **Version bump process:** update `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION` in project.yml → tag → CI build → release script `--publish --tag <new tag>`. Older releases remain as immutable rollback points; GitHub Releases are not marked draft/prerelease.

---

## 5. Update manifest

Two manifests exist/are planned:

**A. Release manifest (`release-manifest.json`) — exists**
Fields: artifact, sha256, size_bytes, source_commit, source_branch, staged_at_utc, repo, ci_run, signed, note. Produced by `release-unsigned-ipa.sh`; published as a release asset alongside the IPA.

**B. App update manifest (appcast) — NOT yet implemented**
Grepping the app sources found no Sparkle/appcast/OTA update check — the app has `SecureSyncEngine` (content/model sync over Tailscale to EC2) but no IPA self-update channel. Recommended appcast (served tailnet-only from EC2, e.g. `https://jarvis-ec2.taildddc83.ts.net:8444/update-manifest.json`):

```json
{
  "version": "1.0.0",
  "build": 1,
  "bundle_id": "com.sanju.jarvis.agi",
  "min_ios": "17.0",
  "signed": false,
  "installer": "siboot | SideStore | Xcode/USB",
  "ipa_url": "https://github.com/Sanjugill84/jarvis-ios/releases/download/v1.0.0-unsigned.1/JARVIS-unsigned.ipa",
  "sha256": "da23cbe5127be28677b6141e879150776392731aa9e19a7339ff95307a15dc59",
  "size_bytes": 5295636,
  "release_notes_url": "...",
  "mandatory": false,
  "expires_at": "2027-01-...T00:00:00Z"  // 7-day free-cert refresh cadence
}
```

The app compares `build` against its own `CFBundleVersion`; on match it offers the download URL (user opens Safari/Files → siboot/SideStore install — silent background install of arbitrary IPAs is not possible on jailed iOS).

---

## 6. Artifact checksums & secure delivery

- **Checksums:** SHA-256 of the IPA recorded in three places: `dist-release/SHA256SUMS` (and release asset), GitHub Release asset digest (GitHub computes `sha256:da23cbe5...` — matches), `release-manifest.json`. Delivery instructions tell users to run `shasum -a 256` and compare before installing.
- **Integrity:** IPA is a plain ZIP (`unzip -t` verified); `zip -r -X` excludes extra attributes (deterministic-ish; exact byte-reproducibility across builders still depends on Xcode-derived payload timestamps — pin `derivedDataPath` and note it).
- **Confidentiality:** IPA contains no `.p12`, no provisioning profile, no tokens, no credentials (verify-ipa §7 gate enforces this). Backend auth token is entered by the user and stored in the iOS Keychain (`MCPKeychain`, `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`) — never in the IPA or release.
- **Delivery channels:**
  1. GitHub Release asset (private repo; `browser_download_url` public only to repo members).
  2. Tailnet mirror on EC2 `:8445` with `INSTALL.txt` + `SHA256SUMS` (docs/IOS_NO_LAPTOP_INSTALL.md §3.1).
- **No Artifactory/S3:** GitHub Releases + EC2 tailnet serve is the current secure delivery; object storage can be added later with signed URLs if needed.

---

## 7. Deployment diagnostics

- **Pre-install:** `scripts/verify-ipa.sh <ipa>` (gate), `shasum -a 256` compare vs `SHA256SUMS`/manifest.
- **Install:** `scripts/install-ios.sh [ipa]` (USB via libimobiledevice `ideviceinstaller` — requires the physical iPhone; not runnable in-session) or `siboot install` (no-computer path, docs/IOS_NO_LAPTOP_INSTALL.md §3).
- **Post-install checks:** trust developer profile in Settings; Developer Mode on (`siboot devmode`); pairing file seen (`siboot pairing apps`); app launches (watch for Code=85 launch death = invalid iOS-26 signature); Tailscale on for MCP backend at `https://jarvis-ec2.taildddc83.ts.net:8444` (`/health`, `/mcp/tools`, `/mcp/call` with bearer token from Keychain).
- **Refresh cycle:** `siboot refresh` before the 7-day certificate expires; SideStore background refresh does the same automatically.
- **Known untested:** all of §3 steps 3.2–3.5 require the physical iPhone 17 (session has no USB device bridge; `idevice_id -l` on this EC2 host shows no device). `docs/IOS_NO_LAPTOP_INSTALL.md` §7 lists known-unverified items explicitly.

---

## 8. Reproducible builds

- Pin Xcode version in CI (`sudo xcode-select -switch` to latest, or pin a specific Xcode 26 image once iOS 26 SDK is broadly available).
- Build with fixed `derivedDataPath build/DerivedData`, Release configuration, `generic/platform=iOS`.
- Commit dependency sources (`Dependencies/llama.swift` is vendored locally); `Package.resolved` and `.build/` are gitignored — consider committing `Package.resolved` for dependency locking.
- Deterministic packaging: `zip -r -X` (no extra attributes), IPA named `JARVIS-unsigned.ipa`, SHA-256 recorded at build and release time.
- Provenance: `release-manifest.json` binds IPA → source commit + branch + CI run id + timestamp. Current release trace: run `52235677457` → commit `aed308c` → IPA sha `da23cbe5...` → tag `v1.0.0-unsigned.1`.

---

## 9. macOS build services & compute credits (investigation)

**GitHub Actions (self-hosted alternative not available)**
- Workflow `Build JARVIS iOS App` is active on `master`, runs on `macos-26-intel`, 45-min timeout, artifact `JARVISApp-unsigned-ipa-<run_id>` (expires 60 days).
- Last green run: `52235677457` (commit `aed308c`, success 2026-12-28 06:02). Its artifact still exists (5,254,581 bytes, expires 2027-03-28) — source for `--from-run` releases.
- Last two runs (`52236645998`, `52236711665`, docs-only commits) failed in ~3 seconds (`build` job started 06:06:28, completed 06:06:31) — runner never acquired; consistent with the documented GitHub Actions billing block ("second GitHub Actions billing-blocked run"; backup mission logs: "All 11 previous runs failed (runner never acquired)").
- **Compute credits:** GitHub Free gives 2,000 Linux-equivalent Actions minutes/month for private repos; macOS jobs carry a 10× multiplier (~200 macOS minutes included). With the default $0 spending limit, usage beyond the allowance is a hard stop, and macOS jobs in private repos require a valid payment method even within included minutes ("Usage blocked" state). The `gh` billing API returned 404 because the token lacks the `user` scope; completing `gh auth refresh -s user` requires a device-flow browser step that could not be completed in this session (no clipboard/browser). Exact billing state must be confirmed by the owner at GitHub Settings → Billing.
- **Decision honored:** CI is NOT being retried while billing/runner restrictions are unresolved.

**Codemagic (macOS cloud — alternative, account not connected)**
- `codemagic.yaml` exists at repo root (untracked locally; mission backups state it was pushed previously). Builds unsigned IPA on Xcode macOS runners; no laptop needed.
- Free plan (individuals): **250 free macOS M2 build minutes/month**, reset on the 1st; 1 concurrent build; builds up to 120 min; then $0.095/min (M2), $0.114/min (M4). Unlimited apps, community support.
- Action for owner: create account at codemagic.io, connect `Sanjugill84/jarvis-ios`, enable builds on push to `master`. Verify Codemagic's latest Xcode image supports the iOS 26 SDK (Xcode 26) before relying on it.
- Codemagic build duration cap in the yaml (`max_build_duration: 120`) matches the free-tier build limit.

**Other macOS options (not investigated in depth):** MacStadium / MacInCloud / AWS Mac instances — viable if a Mac is borrowed or rented; all require Apple ID for signing.

---

## 10. Current blocker assessment

| Blocker | Severity | Evidence | Required action |
|---|---|---|---|
| GitHub Actions macOS runner blocked by billing | HIGH | Last 2 CI runs failed in ~3s (runner never acquired); docs record "second billing-blocked run"; 11 prior runs failed per mission logs | Owner: add valid payment method / raise spending limit at GitHub Settings → Billing, then re-enable CI. Do not retry CI in this session. |
| Exact billing state unconfirmed | MEDIUM | `gh api /users/Sanjugill84/settings/billing/actions` → 404 (needs `user` scope); `gh auth refresh -s user` needs device-flow browser auth, unavailable here | Owner completes device flow or checks billing UI directly. |
| No Xcode/Swift on Linux EC2 | HIGH (structural) | Host is Kali; no xcodebuild/swift | All iOS builds must use macOS CI (GH Actions/Codemagic/rented Mac). |
| No physical iPhone access in-session | HIGH | `idevice_id -l` empty on host; device previously paired (idevicepair OK) per mission logs | Owner performs install + launch test on iPhone 17 (docs/IOS_NO_LAPTOP_INSTALL.md). |
| SideStore not installed on device | OPEN | BUILD_RECOVERY_REPORT lists it as an open blocker | Install SideStore via iLoader (Kali + USB), import IPA, sign with free Apple ID. |
| On-device signer iOS-26 validity | UNVERIFIED | Siboot/SideStore signer not proven on iOS 26.6; stock ldid is invalid (Code=85 trap) | Verify install + launch on device; if Code=85, switch to zsign/rcodesign-compatible signing or paid cert path. |
| App update manifest (appcast) | LOW | None implemented; app has no OTA IPA update check | Implement `update-manifest.json` served tailnet-only from EC2 (design in §5.B). |
| `feature/no-laptop-deploy` is 2 commits ahead of `master` | LOW | `c0397c4`, `e2503ec` not on `master`; release tag targets `master` | Merge or rebase onto master after billing unblocked; keep `dist-release/` gitignored. |

**Bottom line:** The release half of the pipeline is complete and verified (validate → manifest → checksums → GitHub Release + tailnet mirror, all dry-run proven and one release already published: `v1.0.0-unsigned.1` with IPA sha `da23cbe5...`). The build half (automated macOS CI producing fresh unsigned IPAs on push) is ready in workflow form but cannot run until the GitHub Actions billing block is cleared by the repo owner. Per instructions, CI has not been retried and will not be retried until billing is resolved.

**Reference artifacts already in repo:** `scripts/verify-ipa.sh`, `scripts/release-unsigned-ipa.sh`, `scripts/install-ios.sh`, `.github/workflows/build-ios.yml`, `codemagic.yaml`, `docs/IOS_NO_LAPTOP_INSTALL.md`, `docs/IOS_SIGNING_TOOL_AUDIT.md` (full signing-tool audit), `dist-release/JARVIS-unsigned.ipa` + `SHA256SUMS` + `release-manifest.json`.