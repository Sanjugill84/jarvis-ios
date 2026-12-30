# JARVIS iPhone-only IPA Signing & Installation Guide

**Target:** iPhone 17 (A19), iOS 26.6  
**Bundle ID:** `com.sanju.jarvis.agi`  
**Goal:** Build on GitHub Actions, then sign/install from the iPhone without keeping a computer connected.

## Important distinction

GitHub Actions can produce an **unsigned** device IPA. An unsigned IPA is not installable as-is on a stock iPhone. iOS still requires a valid signing identity and provisioning profile (or a trusted signing app that can obtain/use one).

## Route A — Feather (best when a valid certificate pair is already available)

Feather is an on-device IPA manager/signer for stock iOS 16+. It signs locally with:
- a `.p12` signing certificate and its password;
- a matching `.mobileprovision` provisioning profile.

**Phone workflow**
1. Install Feather through a trusted, working installation method.
2. Obtain a valid certificate pair from your own Apple Developer team. Check that its App ID covers `com.sanju.jarvis.agi` and that the profile includes this iPhone's UDID for Ad Hoc signing.
3. Transfer the `.p12` and `.mobileprovision` to Files; import them into Feather.
4. Download the JARVIS unsigned IPA from the GitHub Actions artifact and open it in Files.
5. In Feather, import the IPA, select the matching certificate/profile, sign, then install.
6. Trust the developer profile / enable Developer Mode if iOS requests it.
7. Open JARVIS and test it before removing the previous installation.

Feather does **not** generate a signing certificate merely from the app IPA. If there is no certificate pair, this route is not ready yet.

Official sources:
- Feather project: https://github.com/ars2nb/Feather
- Feather project documentation: https://feather.claration.dev/

## Route B — SideStore (free Apple Account, but one-time computer bootstrap)

SideStore can renew and install apps on-device after its initial installation. The official documented bootstrap requires a computer, USB connection, iLoader, Apple Account and Wi-Fi. Its on-device workflow uses the SideStore VPN tunnel for refresh/install operations.

Free Personal Team limitations published by Apple:
- App IDs expire after 7 days.
- Registered devices expire after 7 days.
- Provisioning profiles expire 7 days after issuance.
- A Personal Team can install up to 3 apps per device.

This means refresh/re-sign is needed every 7 days. SideStore is not a true “zero-computer first install” option.

Official sources:
- SideStore prerequisites: https://docs.sidestore.io/docs/installation/prerequisites
- SideStore install: https://docs.sidestore.io/docs/installation/install.html
- Apple's Personal Team limits: https://developer.apple.com/help/account/basics/about-your-developer-account/

## Route C — Paid Apple Developer certificate

A valid certificate/profile from an enrolled Apple Developer Program team can be imported into Feather and used for on-device signing. This avoids depending on a free 7-day Personal Team profile, but it has an annual fee. It is optional; do not spend money unless Sanju explicitly chooses this route.

## Safety / data-preservation checklist

- Never send a private `.p12` or certificate password to an unknown “online IPA signer”.
- Avoid revoked enterprise certificates and profiles from unknown sellers.
- Keep the old JARVIS installation until the new app launches and its core functions pass.
- Same bundle ID alone does not guarantee data preservation: the signing team / application identifier must also be compatible. Back up app data before uninstalling or changing teams.
- Do not remove Tailscale; JARVIS's private MCP endpoint is tailnet-only.

## Current build pipeline

The repository workflow creates an unsigned IPA and uploads it as a GitHub Actions artifact. Latest build status and artifact are in:
https://github.com/Sanjugill84/jarvis-ios/actions

Download the artifact ZIP on iPhone, save the contained `.ipa` in Files, then use Route A or Route B. Do not attempt to install an unsigned archive directly.
