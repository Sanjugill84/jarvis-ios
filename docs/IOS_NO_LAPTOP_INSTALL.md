# Installing JARVIS on an iPhone with no computer

Verified 2026-12-28 against `FrizzleM/siboot` 2.6.0 source and release notes,
`FrizzleM/SideInstaller` docs, and this repo's own CI output.

Target device in this document: **iPhone 17, iOS 26.6**, Tailscale installed,
a-Shell mini and siboot 2.6.0 already installed, a pairing file with both a
**Lockdown** and a **RemotePairing** record already imported, Developer Mode on.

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

The 2.5.0 release notes confirm: *"Sign-in gets past errors -20970 and -29004,
and says why Apple couldn't be reached."* You are on **2.6.0**, so both are
handled. **These are not wrong passwords.** Let a sign-in run the full ~2.5
minutes; it will ask for the verification code again, as for a new Mac.

If it still fails: Settings › Anisette server › **Auto**. siboot tries, in
order: `ani.iloader.app`, `new.ani.sidestore.io`, `ani3.stikstore.app`,
`ani2.stikstore.app`, `ani2.iloader.app`, `mac-ani.jkcoxson.com`,
`ani.jkcoxson.com`, `win.ani.sidestore.io`. Make sure no other VPN app is on.
All of these answered **HTTP 200** from the EC2 VM on 2026-12-28.

---

## 3. Exact steps on the iPhone

Prerequisites: Tailscale **on**, Wi-Fi **on** (Personal Hotspot alone is the
untested path — use Wi-Fi if you can), Developer Mode **on**.

### 3.1 Get the IPA

The VM publishes it tailnet-only on port 8445 (verified 2026-12-28):

```sh
curl -fsSL -o ~/Documents/JARVIS.ipa \
  https://jarvis-ec2.taildddc83.ts.net:8445/JARVIS-unsigned.ipa

shasum -a 256 ~/Documents/JARVIS.ipa
# must print:
# da23cbe5127be28677b6141e879150776392731aa9e19a7339ff95307a15dc59
```

`INSTALL.txt` and `SHA256SUMS` sit next to it at the same URL.

### 3.2 Start siboot

```sh
siboot
```

### 3.3 Confirm pairing and prerequisites

```sh
siboot devmode      # Developer Mode on
siboot pairing apps # the imported pairing file is seen
siboot loopback     # "off" is FINE with a lockdown record
```

If siboot says the file was refused, it was made for a different iPhone, or
before the iPhone was erased or its trusted computers were reset. You would
need a **new** pairing file made on a computer.

### 3.4 Install

Either use the **Install** tab and pick the IPA from Files, or:

```sh
siboot install ~/Documents/JARVIS.ipa
```

Enter your Apple Account email, password and verification code **in siboot
itself**. Never paste them into a script, a file, a chat, or a repo. siboot
keeps the sign-in Apple returns, never the password.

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
`siboot refresh` (with a Lockdown pairing file you do **not** need the
"Set VPN" step).

**Nothing here requires or uses a paid account.** Upgrading is a purchase and
needs your explicit say-so.

---

## 5. Reproducing the build / release

CI is currently blocked by a GitHub Actions billing limit, so the release half
of the pipeline is driven from an already-verified IPA:

```sh
# from the green run's artifact (reproduces the exact SHA-256)
scripts/release-unsigned-ipa.sh --from-run 52235677457 --tag v1.0.0-unsigned.1

# from a local IPA
scripts/release-unsigned-ipa.sh --ipa path/to/JARVIS-unsigned.ipa --tag v1.0.0-unsigned.1

# actually publish (adds a GitHub Release; private repo, no credentials involved)
scripts/release-unsigned-ipa.sh --from-run 52235677457 --tag v1.0.0-unsigned.1 --publish
```

Default is a **dry run**. `scripts/verify-ipa.sh` is the gate and refuses to
pass an IPA that is signed, has a leaked certificate, has the wrong bundle ID,
or lacks the ATS exception.

Once billing is fixed, a plain push to `master` runs *Build JARVIS iOS App* on
`macos-26-intel` and produces a fresh unsigned IPA.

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

## 7. Known-unverified items (do not treat as done)

- siboot has **never been run in a-Shell on a physical iPhone** per its own
  README; only the iOS 27.3 simulator was tested.
- Personal Hotspot + below iOS 27 is untested by siboot's author.
- Tailscale Serve TLS from iOS Safari has not been confirmed on this device.
- No step in section 3 has been executed on the physical iPhone 17 from this VM
  — the VM has no USB, no Xcode, and no device bridge. Those steps are yours.
