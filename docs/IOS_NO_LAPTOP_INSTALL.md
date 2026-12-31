# Installing JARVIS on an iPhone with no computer

Verified 2026-12-31 against `FrizzleM/siboot` 2.6.1 source and release notes,
`FrizzleM/SideInstaller` 2.7.4 docs, and this repo's own CI output.
(First written 2026-12-28 against siboot 2.6.0.)

Target device in this document: **iPhone 17, iOS 26.6**, Tailscale installed,
a-Shell mini and siboot 2.6.0 already installed, a pairing file with both a
**Lockdown** and a **RemotePairing** record already imported, Developer Mode on.

> **Update (2026-12-31): update to siboot 2.6.1 before signing in.** 2.6.1
> fixes the `-29004` failure the 2.6.0 build hits. See §3.0.

---

## 1. The one thing that decides everything: your iOS version

siboot cannot pair with the iPhone it runs on below iOS 27. From
`siboot/README.md` → *Requirements*:

> An iPhone or iPad on **iOS 27 or later**, or on iOS 17 to 26 with a pairing
> file made on a computer

and from `siboot/ashell/siboot/app.py`:

```
NEEDS_PAIRING_FILE = ("iOS %s can't pair with itself: that needs iOS 27.
Import a pairing file made on a computer ...")
```

**iOS 26.6 therefore requires an imported pairing file.** You already have one.
That is the whole reason this path can work without a laptop.

Because your file also holds a **Lockdown** record, siboot connects **with no
VPN at all** — no WireGuard, no Loopback, no LocalDevVPN. From
`siboot/ashell/README.md` → *With no VPN: a pairing file with a lockdown record*:

| Pairing | siboot connects |
|---|---|
| iPhone paired with itself (iOS 27), or a file with a RemotePairing record alone | through Loopback (WireGuard), on Wi-Fi |
| **A file with a lockdown record, on any iOS siboot runs on** | **by itself, over Wi-Fi or Personal Hotspot** |

It reaches lockdownd on port **62078** at the phone's own address, using an
IPv6 socket carrying IPv4 bound to `lo0`, then a TLS lockdown session with the
file's host certificate. It allows **10 seconds**; if that network fails it
tries the other, then Loopback.

> Honest caveat, quoted from the same section: *"Over Personal Hotspot and below
> iOS 27 nobody has tried it (ldprobe's issue 1 reports the hotspot refused on
> iOS 27.2), and siboot's hasn't run in a-Shell on an iPhone yet."*
> Your phone is on Personal Hotspot (`bridge100`, 172.20.10.1). **If the direct
> route fails, turn on Wi-Fi as well** — the documented primary path is Wi-Fi.

---

## 2. Root cause of the two errors you hit

### `ConnectionRefusedError` — not a bug, and there is no "siboot API" to call

siboot does **not** expose a stable local API. From `siboot/main.py`:

- `free_port()` picks a port in **49200 + random(0..11999)**, i.e. a *random*
  free port in 49200–61199, explicitly avoiding 62078.
- The page is served on `127.0.0.1` at that port with a **random 32-hex key**.
- The port and key are written to `~/Documents/.siboot/running`.
- `serve()` only runs **while a-Shell is in front**. From the README:
  *"Closing a-Shell ends it."*

So anything that tries to reach a fixed siboot port while siboot is not running
— or after a-Shell was closed, or from another process — gets
`ConnectionRefusedError`. **Expected.** Use either:

1. the siboot page inside a-Shell, or
2. the `siboot ...` commands, which run in the same a-Shell process:
   `siboot apps`, `siboot install <ipa>`, `siboot refresh`,
   `siboot pairing apps`, `siboot devmode`, `siboot loopback`, `siboot log`.

### `-20970` and `-29004` — Apple-side changes, already fixed in siboot 2.5.0+

From `siboot/ashell/README.md` → *Signing in to Apple*:

> Since 25 December 2026 Apple answers a sign-in that doesn't say which app it
> comes from with error **-20970**, "Your account information was entered
> incorrectly", without looking at the account. siboot says it's siboot.

> Since about 20 December 2026 Apple refuses many new identities before it
> looks at the account (error **-29004**, "possible environment mismatch"),
> eleven in twelve on 25 December, and never takes one it has refused. siboot
> then makes another and tries again, up to 20 on each of two servers. That
> takes about 40 seconds on average, two and a half minutes at most, and the
> one Apple takes is kept for the next sign-ins.

**2.6.1 (2026-12-28 10:55 UTC) is the real fix.** From its release notes:

> Sign-in gets past Apple's error **-29004 in seconds**. Apple turns down most
> new anisette identities made without a serial number, so siboot now makes
> them with one, as SideInstaller 2.7.3 does.

SideInstaller 2.7.3 tested it against Apple on 2026-12-28: identities made
with serial `C02000000000` were accepted **30 of 30**, and without it **4 of
105**. SideInstaller 2.7.4 (2026-12-29) is the current app release.

The 2.5.0 release notes had already addressed *"errors -20970 and -29004"*, but
2.6.0 still needed the long retry loop; 2.6.1 removes the retry cost.

**These are not wrong passwords.** On 2.6.1 a sign-in should be near-instant;
it will still ask for the verification code again, as for a new Mac.

If it still fails: Settings › Anisette server › **Auto**. siboot tries, in
order: `ani.iloader.app`, `new.ani.sidestore.io`, `ani3.stikstore.app`,
`ani2.stikstore.app`, `ani2.iloader.app`, `mac-ani.jkcoxson.com`,
`ani.jkcoxson.com`, `win.ani.sidestore.io`. Make sure no other VPN app is on.
All of these answered **HTTP 200** from the EC2 VM on 2026-12-28.

---

## 3. Exact steps on the iPhone

Prerequisites: Tailscale **on**, Wi-Fi **on** (Personal Hotspot alone is the
untested path — use Wi-Fi if you can), Developer Mode **on**.

### 3.0 Update siboot to 2.6.1 first

You are on 2.6.0. 2.6.1 is the release that fixes `-29004` (see §2).

```sh
siboot update
```

If that fails, re-run the official install line (it verifies the SHA before
running anything):

```sh
curl -fsSL https://raw.githubusercontent.com/FrizzleM/siboot/main/ashell/install.sh | sh
```

Verified 2026-12-31: the 2.6.1 `ashell/bin/siboot.zip` in the official repo has
SHA-256 `f97ad844127ab6dd308da7a3e2c1f8ca1e9d96fb9d55478a63b3ab32e53cdb48`,
which is exactly the `SHA256=` value carried inside `install.sh`.

Never take siboot from any other site or mirror — it asks for your Apple
Account. Only `FrizzleM/siboot` and the install line above.

### 3.1 The IPA is already served to the phone

The VM publishes it tailnet-only on port 8445 (verified 2026-12-31). Current
build is release **`v1.0.0-unsigned.2`**, from `master` @ `9adef4d`, green CI
run `52679687146`:

```
https://jarvis-ec2.taildddc83.ts.net:8445/JARVIS-unsigned.ipa
  sha256  1f1fee0494113db7ebd6c6857018177cd1317bf100f4ee2a8ebcefc1e31c4849
  size    5,699,867 bytes
  bundle  com.sanju.jarvis.agi   min iOS 17.0
```

The previous build (`v1.0.0-unsigned.1`, from `aed308c`, sha256 `da23cbe5…5dc59`)
is still downloadable from the GitHub release if you need to compare.

`siboot install` takes a file **or a link**, so no separate download is needed:

```sh
siboot install https://jarvis-ec2.taildddc83.ts.net:8445/JARVIS-unsigned.ipa
```

To check the download yourself first:

```sh
curl -fsSL -o ~/Documents/JARVIS.ipa \
  https://jarvis-ec2.taildddc83.ts.net:8445/JARVIS-unsigned.ipa
shasum -a 256 ~/Documents/JARVIS.ipa
# 1f1fee0494113db7ebd6c6857018177cd1317bf100f4ee2a8ebcefc1e31c4849
siboot install ~/Documents/JARVIS.ipa
```

`INSTALL.txt`, `SHA256SUMS` and `release-manifest.json` sit next to it at the
same URL.

### 3.2 Start siboot (if needed)

```sh
siboot
```

siboot runs only while a-Shell is in front; closing a-Shell ends it.

### 3.3 Confirm pairing and prerequisites

```sh
siboot devmode      # Developer Mode on
siboot pairing apps # the imported pairing file is seen
siboot loopback     # "off" is FINE with a lockdown record
```

If siboot says the file was refused, it was made for a different iPhone, or
before the iPhone was erased or its trusted computers were reset. You would
need a **new** pairing file made on a computer.

### 3.4 Install and sign in

Either run the link command from §3.1, or use the **Install** tab and pick the
IPA from Files.

Enter your Apple Account email, password and verification code **in siboot
itself**. Never paste them into a script, a file, a chat, or a repo. siboot
keeps the sign-in Apple returns, never the password.

Open reports on 2.6.1 to check before blaming your account (2026-12-30/31):
`#35` `-20970` on a brand-new Apple Account never used on an Apple device;
`#34` Apple code 1100 "session has expired" registering the phone; `#33` HTTP
503 from Apple's sign-in server (retry later); `#32` `-29004` — that is the
2.6.0 bug fixed in 2.6.1.

After the first install: Settings › General › VPN & Device Management › trust
your Apple Account.

### 3.5 Point the app at the backend

The app talks to the EC2 backend over the tailnet only:

```
https://jarvis-ec2.taildddc83.ts.net:8444
  GET  /health     -> {"ok":true,"service":"jarvis-rest-api"}
  GET  /mcp/tools  -> 23 tools
  POST /mcp/call   -> {"name":"calculator","arguments":{"expression":"17*23"}}  -> 391
```

`/mcp/call` needs the JARVIS API **bearer token**. It is **not** inside the IPA;
the app stores whatever you enter in the iOS Keychain (`MCPKeychain`). Tailscale
must be on for the app to reach the backend.

### 3.6 Keep it alive on a free account: the refresh Shortcut

A free Apple Account's apps expire after 7 days. `siboot refresh` renews every
app siboot installed and keeps its data. The recipe below is from siboot's
`ashell/README.md` (**Refreshing from Shortcuts**), adapted for **iOS 26.6**:

1. Shortcuts app › **+** › Add Action › search **a-Shell** ›
   **Execute Command**.
   Command: `siboot refresh`
   Tap **Show More** and set **"Open the app to execute the commands?"** to
   **Yes**.
   - Below iOS 27 there is **no Execute Long Command** action, so this switch
     is the supported path. It opens a-Shell, which means the **iPhone must be
     unlocked** and **a-Shell stays in front** while the refresh runs.
   - A plain Execute Command without that switch is killed by Shortcuts after
     10 seconds, which is usually too short for a refresh.
2. Add **Show Notification** with the action's result (optional).
3. Name the Shortcut, e.g. `JARVIS refresh`.
4. Shortcuts › **Automation** › **+** › **Time of Day**, Daily at a time you
   use the phone (or **When Charger Is Connected**) › **Run Immediately** ›
   **Run Shortcut**: `JARVIS refresh`.

A refresh needs Wi-Fi (Mobile Data Mode does not work), the imported pairing
file, and the phone unlocked with a-Shell in front while it runs. **Skip the
"Set VPN" action**: your pairing file has a Lockdown record, so no VPN is
needed. If a refresh stops for something only you can answer (Apple asking
to sign in again, or which team signs), siboot says so: open siboot and refresh
from **My apps**.

---

## 4. What a free Apple Account can and cannot do

| | Free Apple Account | Paid Developer Program ($99/yr) |
|---|---|---|
| Signing certificate | **7 days**, then refresh | 1 year |
| Apps installed at once | 3 | far more |
| Different App IDs | 10 per 7 days | — |
| Push notifications | no | yes |
| TestFlight / App Store | no | yes |

Refresh a free account's apps with `siboot refresh`, or a daily Shortcut running
`siboot refresh` — exact steps for iOS 26.6 in §3.6 (with a Lockdown pairing
file you do **not** need the "Set VPN" step).

**Nothing here requires or uses a paid account.** Upgrading is a purchase and
needs your explicit say-so.

---

## 5. Reproducing the build / release

The GitHub Actions billing limit that blocked CI on 2026-12-28 has **cleared**:
a push to `master` runs *Build JARVIS iOS App* on `macos-26-intel` and produces
a fresh unsigned IPA artifact (~8 minutes). Green run `52679687146` on `9adef4d`
produced the current release.

The release half stays reproducible from any verified IPA:

```sh
# from a green run's artifact (reproduces the exact SHA-256)
scripts/release-unsigned-ipa.sh --from-run 52679687146 --tag v1.0.0-unsigned.2

# from a local IPA
scripts/release-unsigned-ipa.sh --ipa path/to/JARVIS-unsigned.ipa --tag v1.0.0-unsigned.2

# actually publish (adds a GitHub Release; private repo, no credentials involved)
scripts/release-unsigned-ipa.sh --from-run 52679687146 --tag v1.0.0-unsigned.2 --publish
```

Default is a **dry run**. `scripts/verify-ipa.sh` is the gate and refuses to
pass an IPA that is signed, has a leaked certificate, has the wrong bundle ID,
or lacks the ATS exception (16 checks, exit 1 on FAIL).

With `--from-run`, `release-manifest.json` records the **run's** head commit,
branch and URL — not the local checkout's HEAD. That provenance fix was made
2026-12-31; earlier manifests for `--from-run` could name the wrong commit.

Note: the release script and docs live on branch `feature/no-laptop-deploy`,
not yet merged into `master` (master carries its own
`docs/PHONE_ONLY_SIGNING_AND_INSTALL.md`).

---

## 6. Fallback that needs no signing at all

Verified working end to end from the VM on 2026-12-28. On the iPhone, Tailscale
on, in Safari:

```
https://jarvis-ec2.taildddc83.ts.net:8444
```

Share › **Add to Home Screen**. `/chat` returned a reply and `/mcp/call`
`calculator 17*23` returned `391`. This does not replace or damage the native
app.

---

## 7. Fallback if on-device sign-in still fails: USB via Kali

`iloader` v2.4.8 (2026-12-26) publishes **Linux** builds — `.deb`, `.rpm` and
`.AppImage` for amd64 and arm64 — and does the same Apple-ID signing over USB
with `usbmuxd`. It is the tool SideStore's own docs use for the one-time
computer install.

The Kali laptop is on the same tailnet and its USB enumeration has been
verified to see exactly one device: `iPhone18,3`, iOS 26.6, pairing valid.
So this path is available **when Kali is awake**, and it needs the Apple ID
typed on Kali — the laptop is then the signing host, not a Mac.

Preconditions: Kali online on the tailnet, `usbmuxd` running, the iPhone
plugged in and trusted, the Apple ID at hand. The Apple ID password is entered
into iloader on Kali; it is never sent to the VM, a chat, a file, or a repo.

This path was **not** exercised in this round: Kali was offline on the tailnet
at the time (`kali-bridge.sh status` → unreachable, last seen 42m earlier).

---

## 8. Known-unverified items (do not treat as done)

- siboot has **never been run in a-Shell on a physical iPhone** per its own
  README; only the iOS 27.3 simulator was tested.
- Personal Hotspot + below iOS 27 is untested by siboot's author.
- Tailscale Serve TLS from iOS Safari has not been confirmed on this device.
- No step in section 3 has been executed on the physical iPhone 17 from this VM
  — the VM has no USB, no Xcode, and no device bridge. Those steps are yours.
- siboot 2.6.1 fixes `-29004`, but open issues `#33`/`#34`/`#35` (2026-12-30/31)
  show HTTP 503, Apple code 1100 and `-20970` on brand-new Apple Accounts can
  still occur on 2.6.1. They are not fixed by 2.6.1.
- The Kali/iloader USB path is researched and its preconditions are verified,
  but it has not been executed.
- The §3.6 Shortcuts recipe comes from siboot's own README, not from a run on
  this iPhone. In particular, whether Shortcuts' "Execute Command" with
  "Open the app to execute the commands?" behaves as documented on iOS 26.6
  is unconfirmed on device. If it fails, refresh from siboot's **My apps** tab.
- v1.0.0-unsigned.2 is verified structurally (16/16 checks, unsigned, correct
  bundle, ATS exception) and byte-identical to the GitHub release asset, but it
  has not been installed or launched on the physical iPhone.

