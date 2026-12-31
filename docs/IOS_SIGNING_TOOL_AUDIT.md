# iOS Installation/Signing Tool Audit — JARVIS Mobile Platform

**Target:** iPhone 17 (iPhone18,3, A19/arm64e), iOS 26.6 Build 23G71
**Access:** No physical iPhone access in this session; device previously paired/trusted (idevicepair OK), USB active, Tailscale mesh.
**Local sources inspected:** siboot v2.6.0 source at `/home/ec2-user/.hermes/cache/scratch/` (siboot_app.py, siboot_main.py, siboot_web.py, ...); JARVIS iOS repo at `/home/ec2-user/jarvis-ios/` (docs: BUILD_MANIFEST.md, MISSION_STATUS_IPHONE.md, TRACK_B_JAILBREAK_RESEARCH.md, BUILD_RECOVERY_REPORT.md).
**Web sources:** GitHub repos/READMEs/AGENTS.md for SideStore, AltStore, TrollStore, Dopamine, SideInstaller, AltServer-Linux forks, plus iOS 26 sideloading status guides (iloader.org, silisko.com, ipswdl.com).
**Constraint honored:** No jailbreak attempted or recommended for A19/iOS 26.6 (none exists publicly; see verdict below). Open-source licenses noted where known; reuse must be checked against each license (AGPLv3 is viral copyleft).

---

## 0. Target-environment verdict (frames everything below)

| Finding | Detail |
|---|---|
| Jailbreak | **None publicly exists** for iPhone 17 (A18/A19 excluded by Dopamine, Cyanide, all trackers). iOS 26 jailbreak limited to 26.0–26.0.1 on A12/A13 only. |
| Firmware signing | iOS 26.6 (23G71) is **unsigned** for iPhone18,3; only iOS 27.3 (24C69) and 27.2.1 (24B156) are signed. A restore would move the device to iOS 27.x, which has no jailbreak on any device. |
| Signing identity available | Free Apple ID (Personal Team): 7-day app expiry, 10 App IDs/week, no APNs push, no iCloud/App Groups, no TestFlight. Paid $99/yr: 1-year profiles, push, entitlements. |
| Persistent daemons without jailbreak | **No tool audited enables this on stock iOS 26.6.** See §6. |
| Build tooling | No Xcode/Swift on Kali host; iOS IPA builds require macOS (Xcode) or Codemagic macOS runner. JARVIS app already installed on device via Xcode/USB (com.sanju.jarvis.agi v1.0, Team 449LF542WH). SideStore not yet installed on device (open blocker in BUILD_RECOVERY_REPORT). |

Bottom line: JARVIS on iPhone 17/iOS 26.6 is a **jailed, free-team, sideloaded native app** with background-execution limits and 7-day re-signing. Nothing in the audited tool set changes that without a jailbreak.

---

## 1. Per-tool audits

### 1.1 Siboot / SideInstaller (FrizzleM) — on-device install engine

| Aspect | Finding |
|---|---|
| Source | github.com/FrizzleM/siboot (Python, runs in a-Shell/a-Shell mini on iPhone); github.com/FrizzleM/SideInstaller (SwiftUI app + `rust-core` Rust FFI over `idevice`/`isideload`/`apple-codesign-quick`). Local flattened copy in `/home/ec2-user/.hermes/cache/scratch/` (siboot_app.py, siboot_main.py, siboot_web.py, siboot_web.html...). |
| Architecture | Entirely on-device. `siboot` is a long-running Python process serving a local HTTP page (`http://127.0.0.1:<port>/<key>/`) from a-Shell; keeps itself alive via Picture-in-Picture while pairing, Shortcuts Execute Long Command on iOS 27. SideInstaller is a SwiftUI app with a Rust core (WireGuard tunnel at 127.0.0.1:51820 answering its own Noise IK handshake; in-process software TCP stack). |
| Process lifecycle | Siboot: one run per build; page reloads on update (boot id changes); `quit`/Ctrl-C ends it; `update` downloads new build and restarts. SideInstaller: normal iOS app lifecycle (background suspension applies). |
| Installation mechanism | iOS 27: iPhone pairs with itself (Settings › Pair with siboot); below iOS 27: pairing file imported (made on a computer via iLoader/idevice_pair lockdown record). Reaches itself through a LocalDevVPN/WireGuard loopback tunnel (no computer, no VPN service). Then `installation_proxy` / `installation_proxy_connect_rsd` (RSD) over the tunnel installs the signed `.app`/`IPA`; `house_arrest` writes pairing files into SideStore/LiveContainer containers. |
| Signing approach | Personal Apple ID via GrandSlam SRP auth (anisette identity, renewable tokens) or imported `.p12` + provisioning profile. Free Apple ID: one App ID per app, 10/week limit, 7-day apps; paid/enterprise cert: up to 1 year, apps keep own bundle IDs. Every extension signed under the app's profile/entitlements with main-app ID + suffix (no extra App ID). Signing done with SideInstaller's vendored isideload `Engine.performSign` → `apple-codesign`. |
| Package verification | iOS AMFI/CoreTrust at install; `applicationverificationfailed` → "iOS refused the app's signature, try again". Install/upload progress reported; `TooManyApps` (3 sideloaded app limit) handled with delete-one-then-retry guidance. |
| Update engine | Siboot self-updates (downloads new build, restarts at same address, page reloads). Sideloaded apps refreshed: new profile (no IPA) or re-sign + reinstall from kept IPA; per-app signer (Apple ID or imported cert) tracked; expiry = min(profile, cert). Catalog sources with versions/channels; "update one app" or "refresh all". |
| Recovery behavior | Cancelled run ends at next step/question/download piece (`http.hang_up`); lost pairing → re-pair (self-pair on iOS 27 or re-import file); refused imported pairing → new pairing file; VPN dropped mid-install → tunnel reopened, waiting for connection; signed IPA discarded after install (`discard_signed`). |
| iOS 26.6 | On-device, no jailbreak — mechanically applicable. **Unconfirmed:** whether siboot's signer emits iOS-26-valid signatures (SHA-256 CodeDirectory, full 32-byte CMS hash-agility attribute, DER entitlements, CS_EXECSEG — see §1.8). Same signing barrier as AltStore. |
| Persistent daemons | No. Regular sandboxed user app. |
| License | To verify (not stated in local source). |

**Relevance:** Best reference for a fully on-device signing+install pipeline (pairing, self-pair, loopback, GrandSlam auth, cert/profile management, app-ID accounting, refresh). JARVIS could reuse the *design*, not the AGPL/unknown-licensed code, and would still need an iOS-26-valid signer.

---

### 1.2 SideStore (SideStore/SideStore) — untethered AltStore fork

| Aspect | Finding |
|---|---|
| Source | github.com/SideStore/SideStore (fork of altstoreio/AltStore). Related: SideKit, SideServer-macOS, MacAnisette, RemoteAnisette, anisette-servers. |
| License | **AGPLv3** (strong copyleft — viral for derivative works; JARVIS reuse would require license compliance review or clean-room reimplementation). |
| Architecture | Regular sandboxed iOS app (SwiftUI; Swift Concurrency rewrite since 0.6.4, replacing AltStore's GCD). Uses EM Proxy (jkcoxson/em_proxy, LocalDevVPN entitlement) + Jitterbug loopback method to install without a computer; Minimuxer (jkcoxson/minimuxer) is a sandboxed usbmuxd-alike lockdown muxer letting the on-device VPN "discover" the phone. Roxas framework (Riley Testut) used, being phased out. |
| Process lifecycle | Foreground app for downloads/signing; background refresh via iOS background execution to renew 7-day profiles before expiry. VPN tunnel lives while SideStore operates; iOS runs one VPN at a time. |
| Installation mechanism | Signs IPA with personal dev cert (free Apple ID), then installs through the LocalDevVPN loopback tunnel — the "specially designed VPN tricks iOS into installing them." No AltServer, no computer after setup. |
| Signing approach | Personal Apple ID → personal development certificate; free team = 7-day expiry, refreshed periodically in background (when on Wi-Fi / background time granted). |
| Package verification | iOS AMFI at install; install failures surface as generic errors; expired apps must be re-signed/reinstalled. |
| Update engine | App sources (AltStore JSON); background refresh renews profiles; updates downloaded and re-signed through the store UI. Nightly + beta CI builds (GitHub Actions). |
| Recovery | Re-import/regenerate pairing file after major iOS upgrade (pairing is version-bound); delete-and-reinstall expired apps. |
| iOS 26.6 | Verified working on iOS 26 (guides: SideStore 0.7.0 nightly, iOS 15+); regenerate pairing file after upgrade to iOS 26. Same iOS-26 signing caveat as AltStore (§1.8). |
| Persistent daemons | No. Sandboxed app; background refresh only, system-scheduled/best-effort. |

**Relevance:** Reference design for computer-free on-device sideloading (EM Proxy/Minimuxer loopback). AGPLv3 — do not copy code into JARVIS without license review; reimplement equivalent loopback-install logic independently if needed.

---

### 1.3 AltStore / AltServer (altstoreio/AltStore)

| Aspect | Finding |
|---|---|
| Source | github.com/altstoreio/AltStore (AGPLv3, with explicit permission for original code reuse); subprojects: AltKit (shared framework), AltSign (Apple comms + resigning), Roxas. |
| Architecture | Two halves: AltStore (sandboxed iOS app) + AltServer (sandboxed macOS/Windows/Linux menu-bar app). Client-server over USB/Wi-Fi (usbmuxd, iTunes Wi-Fi sync). |
| Process lifecycle | AltServer runs on computer; AltStore refreshes apps only when on same Wi-Fi as AltServer (background app refresh). AltStore 2.3 added limited on-device signing. |
| Installation mechanism | User signs in AltServer with Apple ID; AltServer obtains dev cert via Apple GrandSlam, registers device, creates App ID + provisioning profile, signs IPA (AltSign/ldid), installs via USB `installation_proxy` or Wi-Fi sync. |
| Signing approach | Free Apple ID → free dev cert → 7-day apps. AltStore 2.3: on-device signing with cert sealed in bundle. |
| Package verification | AMFI at install; install-reported-success-but-killed-at-launch (Code=85) class of failure on iOS 26 (see §1.8). |
| Update engine | AltStore app-checks sources; background refresh renews 7-day profiles when AltServer reachable. |
| Recovery | Re-pair/re-trust device via USB; re-sign on cert expiry. |
| iOS 26.6 | **Needs signing fixes for iOS 26.4+**: stock vendored ldid (2022) emits a CMS hash-agility attribute with the SHA-256 CodeDirectory hash truncated to 20 bytes → CoreTrust rejects (`AMFI: cmsBlobVerifyWithAgilityHash failed`); app installs, dies at launch Code=85. Fixed forks use **zsign** (zhlynn/zsign#391, SHA-256-only CodeDirectory + Apple-canonical DER entitlements + CS_EXECSEG — verified on iPhone 16 Pro Max iOS 26.5) or **rcodesign/apple-codesign**, or an ldid fix (capture full 32-byte hash before truncation). AltServer-Linux-NG (jaakkopalvaila) and hroy123/AltServer-Linux-26 target iOS 26.4/27; also replaced Apple's GrandSlam crypto with clean-room `libgsa` (OpenSSL) and updated SRP/SPD/auth flows for iOS 26. Verified end-to-end on iOS 26.5. |
| Persistent daemons | No. |
| License | AGPLv3. |

**Relevance:** Apple-auth → cert → profile → sign pipeline is the canonical reference; signing step must be replaced with zsign/rcodesign for iOS 26.6. AGPLv3.

---

### 1.4 TrollStore (opa334/TrollStore)

| Aspect | Finding |
|---|---|
| Source | github.com/opa334/TrollStore (theos + libarchive build). Installers: TrollInstallerX, TrollHelperOTA, TrollInstallerMDC, TrollRestore. |
| Architecture | Jailed iOS app, permasigned via CoreTrust AMFI bug (multiple signers in one binary not verified correctly). Fakesigns binaries with ldid + arbitrary entitlements; preserves entitlements on install with a fake root certificate. |
| Supported firmware | **iOS 14.0 beta 2 – 16.6.1, 16.7 RC (20H18), 17.0 only.** iOS 16.7.x (excluding RC) and 17.0.1+ **never supported** unless a third CoreTrust bug is found. |
| iOS 26.6 | **Not supported and not applicable.** No TrollStore path for iOS 26. |
| Capabilities (where supported) | Permanent install of any IPA; arbitrary entitlements (unsandboxing, persona-mgmt root, no-container); root helpers; URL-scheme install (`apple-magnifier://install?url=`); JIT enable. |
| Cannot do | Spawn launch daemons (requires `CS_PLATFORMIZED`); tweak injection into system processes (requires `TF_PLATFORM` + PAC bypass + PMAP trust bypass); proper platformization; survives icon-cache reload without a "persistence helper" installed into a system app (re-registers apps as "System"). |
| Persistent daemons without jailbreak | No — even where it works, no launch daemons; and it does not exist for iOS 26.6 anyway. |
| License | Not stated in README; verify before reuse. |

**Relevance:** None for iPhone 17/iOS 26.6 (firmware-incompatible). Its entitlement tricks (unsandboxing, persona-mgmt) are only useful post-jailbreak/CoreTrust, which is unavailable here.

---

### 1.5 Dopamine (opa334/Dopamine) — jailbreak

| Aspect | Finding |
|---|---|
| Source | github.com/opa334/Dopamine (MIT). Subprojects: libjailbreak, XPF, libroot, ElleKit, systemhook. |
| Architecture | Semi-untethered **rootless** jailbreak. Userland exploit chain → kernel read/write (physrw, kcall via XPF) → trustcache + bootstrap launch → `/var/jb` rootless prefix; launchdhooked + boomerang XPC for primitives; `DYLD_INSERT_LIBRARIES=/usr/lib/systemhook.dylib` for tweak injection; basebin (`/usr/libexec/dopamine`) holds the jailbreak runtime. |
| Supported firmware | iOS 15.0–17.3.1 (A14–A17 Pro, M1, M2); iOS 15.0–18.7.1 and 26.0–26.0.1 (**A12/A13 only**); iOS 15.0–18.7.1 arm64. **No A18/A19 support on any version.** |
| iOS 26.6 / iPhone 17 | Not supported. No public jailbreak for A19 on any iOS (confirmed by 6+ sources in TRACK_B_JAILBREAK_RESEARCH.md). |
| Persistent daemons | Jailbreak-dependent (rootless daemons via `/var/jb` bootstrap). N/A for target — no jailbreak exists. |
| License | MIT. |

**Relevance:** Not usable on target. Reference only if a future A19 jailbreak arrives; then Procursus bootstrap + Sileo/Zebra + ElleKit become the tweak/daemon stack.

---

### 1.6 Bootstrap / Procursus (ProcursusTeam/Procursus)

| Aspect | Finding |
|---|---|
| Source | docs.procurs.us; github.com/ProcursusTeam/Procursus (and roothide/Procursus-roothide). |
| Architecture | Cross-compiled *nix userland bootstrap for Darwin/iOS: `dpkg`, `apt`, `zsh`/`bash`, `coreutils`, `openssh`, `sudo`, `git`, `python3`, plus libraries. Makefile-based package build system; per-firmware suites (`firmware.sh`, CPU subtype). No jailbreak-specific code/injection hooks — hooking left to projects (ElleKit, libhooker, Substitute). |
| Deployment | Rootless `/var/jb` or RootHide `.jbroot-<random>` folder under `/private/var/containers/Bundle/Application/`; requires a jailbreak to write outside the app container and to load a `launchd`/bootstrap. Modern variants: OwnGoal Bootstrap (roothide folders, OwnGoal Packages/Stripe APT repos). |
| Package managers | Works with Sileo, Zebra, Cydia out of the box. |
| iOS 26.6 | Jailbreak-only; not applicable to stock iOS 26.6. |
| Persistent daemons | Only via jailbreak bootstrap; not available on target. |
| License | Open source (GNU-derived toolchain); verify package-level licenses. |

**Relevance:** If JARVIS ever runs on a jailbroken device, this is the standard userland + APT stack. On stock iOS 26.6: rebuild independently (JARVIS already has its own on-device storage, sync, and tool SDK — no dpkg/apt needed).

---

### 1.7 Sileo (Sileo/Sileo) and Zebra (zbrateam/Zebra)

| Aspect | Sileo | Zebra |
|---|---|---|
| Role | Modern APT package-manager frontend (SwiftUI), default on Dopamine/palera1n/Taurine/Odyssey. | Lightweight package manager, UIKit, iOS 9–26, rootful & rootless. |
| Source | github.com/Sileo/Sileo | github.com/zbrateam/Zebra |
| Jailbreak required | Yes | Yes |
| iOS 26.6 | Not applicable (needs jailbreak + bootstrap) | Not applicable |
| Backend | APT + dpkg (Procursus bootstrap) | APT + dpkg |
| Persistent daemons | No (package manager UI; daemons come from jailbreak) | No |
| License | Verify (Sileo historically GPL) | Verify |

**Relevance:** UI/reference for a package-manager-style app catalog; not buildable for stock iOS 26.6 without jailbreak. JARVIS's own "sources/catalog" model (siboot-style) covers app listing/updates without APT.

---

### 1.8 Feather (claration/feather / pxbug/feather) and related on-device signers

| Aspect | Finding |
|---|---|
| Source | github.com/claration/feather (also pxbug/feather mirror); forks: BatSign (8yy/BatSign — auto-updates, background signing, self-heal on revoked cert), SayoSign (Asuka4scape-team — `.p12` or Apple ID, OCSP revocation check, own tweak hooking engine, offline install). |
| Architecture | On-device iOS signer app; imports `.p12` + `.mobileprovision` (paid Apple Developer Program certs, $7–$20/yr via 3rd-party vendors or $99/yr Apple); parses profile entitlements (App Groups shown); signs IPAs on-device with **zsign**; supports AltStore JSON app repos; ElleKit `.dylib`/`.deb` injection; iOS 26 Liquid Glass patching. iOS 15–26+. |
| Signing | `.p12`/profile certs (up to 1 year); cert continuity across updates; self-heal re-signs apps when a cert is revoked (BatSign). |
| Install | On-device IPA install; AltStore/SideStore/Feather-compatible JSON sources; offline install (SayoSign). |
| Package verification | AMFI at install; cert revocation checked live via OCSP (SayoSign). |
| Update engine | Repo-driven; background auto-update (BatSign). |
| Persistent daemons | No. |
| License | Verify per repo. |

**Relevance:** On-device `.p12` signing is the path to 1-year (non-expiring-quickly) apps without a Mac. JARVIS could adopt a zsign-based on-device re-signer for its own IPA updates once a paid cert is available; still no persistent daemon.

---

### 1.9 Related signing/package plumbing (context)

| Tool | Role |
|---|---|
| **zsign** (zhlynn/zsign, PR #391) | On-device/host IPA signer producing iOS-26-valid signatures: SHA-256-only CodeDirectory, Apple-canonical DER entitlements, correct `CS_EXECSEG`. Needed by AltServer-Linux forks on iOS 26.4+. |
| **ldid** | Classic iOS signer; stock 2022 vendored version is **not** iOS-26-valid (20-byte-truncated agility hash → Code=85 kills at launch). Fixed upstream forks exist. |
| **rcodesign / apple-codesign** | Modern Rust codesign (Apple algorithms); drop-in replacement for ldid in AltServer sign path (NyaMisty/AltServer-Linux issue #131 fix). |
| **isideload** (FrizzleM) | Rust signing library vendored in SideInstaller; registers App ID/profile, retrieves/creates dev cert, signs with apple-codesign; writes `embedded.mobileprovision` into bundles. |
| **Jitterbug / StikPair (RPPairing) / EM Proxy / Minimuxer** | Loopback-install primitives: Jitterbug's loopback method, StikPair's RPPairing over LocalDevVPN, EM Proxy's WireGuard server, Minimuxer's sandboxed usbmuxd. SideInstaller combines RPPairing + LocalDevVPN lockdown + SideStore install/refresh model. |
| **LiveContainer / Madeira / StikDebug / BariStore / iLoader** | App cloning/sandbox bypass (LiveContainer), JIT launch helpers (StikDebug, siboot `openjit`), alternative sideloaders (iLoader, Madeira, BariStore). JIT on iOS 26 requires LiveContainer 3.7.0+ / updated StikDebug. |
| **Sideloadly / Esign / Nemesis / KSign** | Computer-based / enterprise-signed sideloaders; KSign confirmed only up to iOS 26.2. |

---

## 2. iOS 26.6 signing reality (critical for any re-signing path)

Public teardowns of AltStore-Linux failures on iOS 26.4+ show exactly what AMFI now demands; anything that signs IPAs for iPhone 17/26.6 must satisfy it:

1. **SHA-256-only CodeDirectory** (old dual SHA-1+SHA-256 ldid output rejected).
2. **CMS hash-agility attribute** OID `1.2.840.113635.100.9.2` must carry the **full 32-byte** SHA-256 CodeDirectory hash — not truncated to 20 bytes; must also include a matching SHA-1 entry for the primary directory.
3. **Designated requirement** must be generated (not empty).
4. **Apple-canonical DER entitlements** blob (not legacy DER).
5. Correct **`CS_EXECSEG`** executable-segment flags; nested components (extensions, frameworks) signed consistently.
6. `codesign --verify --deep --strict` passes on Apple Silicon; install may report success while launch dies with `Code=85` / `AMFI: cmsBlobVerifyWithAgilityHash failed` — the failure is silent at install time.

**Fixes proven in the wild:** delegate final codesign to **zsign** (zhlynn/zsign#391 / GLESign/zsign fe1750d) or **rcodesign** (apple-codesign); replace Apple GrandSlam crypto with clean-room **libgsa** (OpenSSL) for iOS 26 auth (SRP-6a, SPD decryption with HMAC-SHA256-derived keys, application tokens). Verified end-to-end on iPhone 16 Pro Max, iOS 26.5.

**Implication for JARVIS:** if JARVIS ever self-installs/re-signs its own IPA on-device (e.g., via SideStore/Feather-style flow), the signer must be zsign/rcodesign-class, not stock ldid. Building that signer in-house = "rebuild independently."

---

## 3. Architecture comparison matrix

| Tool | Source / license | Jailbreak? | Works on iOS 26.6 / iPhone 17? | Install mechanism | Signing | Package verification | Update engine | Persistent daemon? | JARVIS action |
|---|---|---|---|---|---|---|---|---|---|
| Siboot / SideInstaller | FrizzleM (Python + Swift/Rust); local source | No | Plausible (unverified signer) | Self-pair/loopback + installation_proxy (RSD) | Apple ID GrandSlam or .p12; apple-codesign | AMFI at install | Self-update; profile refresh or re-sign+reinstall | No | **Reference** (on-device pipeline design) |
| SideStore | SideStore/SideStore, AGPLv3 | No | Yes (guides) | LocalDevVPN/EM Proxy loopback install | Personal Apple ID, 7-day | AMFI at install | Background refresh; AltStore JSON sources | No | **Reference** only (AGPLv3 — no code copy) |
| AltStore / AltServer | altstoreio/AltStore, AGPLv3 | No | Yes, but signer broken on 26.4+ | USB/Wi-Fi sync from AltServer | Apple ID → dev cert → profile (ldid; needs zsign/rcodesign for iOS 26) | AMFI at install | Background refresh via AltServer | No | **Reference** (auth→cert→profile pipeline); signing must be rebuilt |
| TrollStore | opa334/TrollStore | No | **No** (max iOS 17.0) | CoreTrust permasign install | Fakesign + fake root cert | CoreTrust bypass | Self-update via TrollStore | No (no launch daemons even where supported) | **Rebuild independently** — not applicable |
| Dopamine | opa334/Dopamine, MIT | **Yes** | **No** (no A19 JB) | Exploit + bootstrap install | N/A (jailbreak) | N/A | Cydia/Sileo/Zebra + Procursus repos | Only via jailbreak | **Not applicable** |
| Procursus (bootstrap) | ProcursusTeam/Procursus | Yes | No | Jailbreak installs /var/jb userland | N/A | dpkg/apt | APT repos | Only via jailbreak | **Rebuild independently** — JARVIS has own storage/sync |
| Sileo | Sileo/Sileo | Yes | No | Package manager on jailbreak | N/A | dpkg | APT repos | No | **Reference** UI only |
| Zebra | zbrateam/Zebra | Yes | No | Package manager on jailbreak | N/A | dpkg | APT repos | No | **Reference** UI only |
| Feather / BatSign / SayoSign | claration/feather et al. | No | Yes (iOS 15–26+) | On-device IPA install from repos | .p12 + profile via zsign (1-yr) | AMFI + OCSP revocation | Repo-driven auto-update | No | **Adopt pattern** (on-device zsign re-signing for app updates) |
| LiveContainer / StikDebug / iLoader | Various | No | Yes (iOS 26) | App cloning / JIT launch | N/A | N/A | N/A | No | **Reference** (JIT/debug tooling only) |

---

## 4. Persistent daemons without jailbreak — definitive answer

**No audited tool enables persistent launch daemons on stock iOS 26.6, and none can on iPhone 17 specifically.**

Reasoning per category:

- **AltStore / SideStore / Siboot / Feather:** Installed apps are ordinary sandboxed user apps (mobile user, app container). Background execution is limited to `BGAppRefreshTask`/`BGProcessingTask` (system-scheduled, best-effort, finite runtime, no guarantees — already noted in MISSION_STATUS_IPHONE.md Phase H). No `LaunchDaemons`, no `/Library/LaunchDaemons` write access, no `SBAwayController`/SpringBoard injection. Free Personal Team adds no APNs, so no push-triggered wake; only local notifications.
- **TrollStore:** Not supported on iOS 26.6 at all. Even on supported firmware it explicitly **cannot spawn a launch daemon** (requires `CS_PLATFORMIZED`, which TrollStore cannot obtain) and cannot inject into system processes; persistence relies on a helper grafted into a system app and re-registration after icon-cache reloads.
- **Dopamine / Procursus / Sileo / Zebra:** Daemon capability exists only inside a jailbreak; no public jailbreak for A19/iOS 26.6 (and iOS 26.6 is unsigned, so no restore path to a jailbreakable version).
- **Feather/on-device signers:** Sign and install; do not change the app's sandbox or background model.

**JARVIS consequence:** 24/7 operation must run on the JARVIS server (EC2, already operational at `jarvis-ec2.taildddc83.ts.net:8444` via Tailscale). The iPhone app uses local notifications + BGProcessingTask (best-effort) + on-demand launch via Siri/App Intents/MCP. Do not plan for a persistent iPhone-side daemon unless a jailbreak arrives (Track B recommendation: do not attempt).

---

## 5. What JARVIS Mobile Platform should reuse / improve / rebuild

### Reuse (design/reference only; license-check first)
- **Siboot/SideInstaller:** 8-step install flow (network → pair → connect → signin → download → sign → install → finish), self-pairing (iOS 27) / pairing-file import (older iOS), per-app signer tracking, expiry = min(profile, cert), handoff of pairing/cert to installed apps, install/reinstall/refresh UI.
- **SideStore:** Computer-free loopback install model (EM Proxy + Minimuxer + LocalDevVPN) as a reference for how an app can install IPAs without a desktop.
- **AltStore/AltServer:** Apple GrandSlam auth → development certificate → device registration → App ID → provisioning profile → sign → `installation_proxy` install pipeline.
- **Feather:** On-device `.p12`/profile signing and AltStore-JSON sources as a model for app catalog + updates.

### Improve (build on existing JARVIS pieces)
- **Signing/re-signing:** If distributing JARVIS updates as IPAs on iOS 26.6, implement an **on-device zsign/rcodesign-based re-signer** (per §2) so updates install with AMFI-valid signatures; pair with 1-year paid `.p12` + profile (Feather model) to avoid 7-day expiry; or keep free-team 7-day cycle with automated refresh (SideStore model).
- **Update engine:** JARVIS already has `SecureSyncEngine` over Tailscale to EC2; extend it to deliver IPA + manifest, then install via the on-device signer + `installation_proxy` (needs entitlement/MDM-like access — on jailed iOS, silent install of arbitrary IPAs from an app is not possible; user must open SideStore/Files or use Xcode/USB). Accept this limit: updates via SideStore import or Xcode/USB.
- **Background reliability:** Keep `JARVISBackgroundScheduler` + `BGProcessingTask` (best-effort), local notifications (no APNs on free team), retry with exponential backoff (already implemented), offline-first queue (already implemented).
- **Pairing/trust:** Device already trusted via USB (idevicepair OK); document re-trust after erase (iOS 26.6 is unsigned → erase forces iOS 27.x).

### Rebuild independently (do not reuse code)
- **Package manager (dpkg/apt, Procursus, Sileo, Zebra):** Jailbreak-only; JARVIS is jailed. JARVIS's Tool SDK + JSON sources + local storage already cover app-level tool/plugin management without APT.
- **TrollStore-style permasigning:** Firmware-incompatible (iOS 26.6); CoreTrust bug unavailable. Not rebuildable for this target.
- **Jailbreak/daemon stack (Dopamine, libjailbreak, ElleKit, bootstrap):** Not available for A19/iOS 26.6; do not attempt (Track B verdict).
- **iOS-26-valid signer:** Stock ldid is invalid; build or vendor zsign/rcodesign-equivalent signing if on-device re-signing is ever needed.

---

## 6. Summary of facts vs. uncertainties

| Item | Status |
|---|---|
| No public jailbreak for iPhone 17/A19 on any iOS | Verified (6+ sources; TRACK_B_JAILBREAK_RESEARCH.md) |
| iOS 26.6 (23G71) unsigned for iPhone18,3 | Verified (firmware signing table) |
| SideStore works on iOS 26 | Per public guides (pairing file must be regenerated after upgrade) |
| TrollStore supports iOS 26.6 | No (max iOS 17.0) |
| Dopamine supports A19/iOS 26.6 | No |
| iOS-26 signing requirements (SHA-256 CodeDirectory, full 32-byte agility hash, DER entitlements, CS_EXECSEG) | Verified via AltStore-Linux teardowns; fix (zsign/rcodesign) verified on iOS 26.5 hardware |
| Siboot's own signer is iOS-26-valid | **Unverified** — local source does not prove it; must test before relying |
| Any tool gives persistent daemons without jailbreak on iOS 26.6 | **No** — definitive per audit above |
| SideStore installed on iPhone 17 | No (open blocker, BUILD_RECOVERY_REPORT) |
| JARVIS app installed on device | Yes, via Xcode/USB (com.sanju.jarvis.agi v1.0, Team 449LF542WH) |

---

## 7. Files examined

- Local: `/home/ec2-user/.hermes/cache/scratch/` (siboot v2.6.0: siboot_app.py, siboot_main.py, siboot_web.py, siboot_web.html, siboot_awake.py, siboot_device_lockdown.py, siboot_pairing_imported.py)
- Local: `/home/ec2-user/jarvis-ios/` (BUILD_MANIFEST.md, MISSION_STATUS_IPHONE.md, TRACK_B_JAILBREAK_RESEARCH.md, BUILD_RECOVERY_REPORT.md, Package.swift, build-ios.sh, codemagic.yaml)
- Web: github.com/SideStore/SideStore (+AGENTS.md), github.com/altstoreio/AltStore, github.com/opa334/TrollStore, github.com/opa334/Dopamine, github.com/FrizzleM/SideInstaller (+NOTES.md), github.com/FrizzleM/siboot, NyaMisty/jaakkopalvaila/hroy123/dragoshont AltServer-Linux forks, zbrateam/Zebra, Sileo/Sileo, ProcursusTeam/Procursus, claration/feather (+BatSign, SayoSign), iloader.org/silisko.com/ipswdl.com iOS 26 sideloading guides.

---

## Recommended next steps for JARVIS on iPhone 17 (iOS 26.6)

1. Do not pursue jailbreak or TrollStore (both unavailable/inapplicable).
2. Install SideStore on iPhone 17 via iLoader (Kali + USB) per docs/IOS_FREE_SIDESTORE_INSTALL.md (unblocked item in BUILD_RECOVERY_REPORT), then import JARVIS IPA into SideStore and sign with the free Apple ID (7-day cycle).
3. If a paid Apple Developer account ($99/yr) or third-party `.p12` ($7–$20/yr) is obtained: sign JARVIS IPA with zsign/rcodesign-compatible tooling (Feather pattern) for 1-year profiles; implement on-device re-signing only if an iOS-26-valid signer is verified.
4. Keep persistence on the EC2 backend; iPhone side = local notifications + best-effort background tasks + on-demand launch.
5. Re-test any signing change against a real iPhone 17/iOS 26.6 device: install must succeed **and** app must launch (install-success + launch-failure Code=85 is the known iOS 26 trap).