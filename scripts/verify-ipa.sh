#!/usr/bin/env bash
#
# verify-ipa.sh — verify an unsigned JARVIS IPA before it is shipped to a phone.
#
# Portable: runs on Linux (this EC2 VM) and macOS. Reads Info.plist with
# python3 + plistlib, never with /usr/libexec/PlistBuddy (macOS-only), so
# fields cannot silently degrade to NOT_FOUND the way the previous version did.
#
# Usage:
#   scripts/verify-ipa.sh <path-to-ipa> [--expect-bundle-id ID]
#                                [--expect-min-ios VER] [--expect-ats DOMAIN]
#                                [--json OUTFILE] [--keep]
#
# Exit codes:
#   0  every check passed
#   1  at least one check FAILED
#   2  usage / environment error
#
# This script never signs, modifies, or deletes the IPA. Read-only.

set -uo pipefail

IPA_PATH=""
EXPECT_BUNDLE_ID="com.sanju.jarvis.agi"
EXPECT_MIN_IOS=""
EXPECT_ATS="jarvis-ec2.taildddc83.ts.net"
JSON_OUT=""
KEEP=0

die() { echo "ERROR: $*" >&2; exit 2; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --expect-bundle-id) EXPECT_BUNDLE_ID="${2:-}"; shift 2 ;;
    --expect-min-ios)   EXPECT_MIN_IOS="${2:-}";   shift 2 ;;
    --expect-ats)       EXPECT_ATS="${2:-}";       shift 2 ;;
    --json)             JSON_OUT="${2:-}";         shift 2 ;;
    --keep)             KEEP=1; shift ;;
    -h|--help)          sed -n '2,22p' "$0"; exit 0 ;;
    -*)                 die "unknown option: $1" ;;
    *)                  if [[ -z "$IPA_PATH" ]]; then IPA_PATH="$1"; shift
                        else die "unexpected argument: $1"; fi ;;
  esac
done

[[ -n "$IPA_PATH" ]] || die "missing IPA path. Usage: verify-ipa.sh <path-to-ipa>"
[[ -f "$IPA_PATH" ]] || die "IPA not found: $IPA_PATH"
command -v python3 >/dev/null 2>&1 || die "python3 is required"
command -v unzip  >/dev/null 2>&1 || die "unzip is required"

PASS=0; FAIL=0; WARN=0
FAILED_ITEMS=()
ok()   { PASS=$((PASS+1)); echo "PASS  $*"; }
bad()  { FAIL=$((FAIL+1)); FAILED_ITEMS+=("$*"); echo "FAIL  $*"; }
warn() { WARN=$((WARN+1)); echo "WARN  $*"; }

echo "=== JARVIS IPA verification ==="
echo "IPA:      $IPA_PATH"
echo "Size:     $(stat -c '%s' "$IPA_PATH" 2>/dev/null || stat -f '%z' "$IPA_PATH") bytes"
echo "SHA-256:  $(sha256sum "$IPA_PATH" 2>/dev/null | cut -d' ' -f1 || shasum -a 256 "$IPA_PATH" | cut -d' ' -f1)"
echo ""

# Extracting the IPA needs room for the uncompressed app bundle (~20 MB for
# the current build). On this VM /tmp is a small tmpfs that other work can
# fill, so TMPDIR is honoured only when it actually has space; otherwise fall
# back to a roomier filesystem instead of failing mid-extract.
pick_tmpbase() {
  local need_kb=65536 cand avail
  for cand in "${TMPDIR:-}" /var/tmp "${HOME:-/tmp}/.cache" /tmp; do
    [[ -n "$cand" && -d "$cand" && -w "$cand" ]] || continue
    avail="$(df -Pk "$cand" 2>/dev/null | awk 'NR==2 {print $4}')"
    [[ -n "$avail" && "$avail" -ge "$need_kb" ]] && { printf '%s\n' "$cand"; return 0; }
  done
  printf '%s\n' "${TMPDIR:-/tmp}"
}
WORKDIR="$(mktemp -d "$(pick_tmpbase)/jarvis-ipa-verify.XXXXXX")"
if [[ $KEEP -eq 1 ]]; then echo "(keeping workdir $WORKDIR)"; else trap 'rm -rf "$WORKDIR"' EXIT; fi

# ---------------------------------------------------------------- 1. ZIP ----
echo "--- 1. Archive ---"
if unzip -tqq "$IPA_PATH" >/dev/null 2>&1; then
  ok "valid ZIP archive (unzip -t)"
else
  bad "not a valid ZIP archive"
fi

unzip -qq "$IPA_PATH" -d "$WORKDIR" >/dev/null 2>&1 || bad "could not extract IPA"

APP_DIR="$(find "$WORKDIR/Payload" -maxdepth 1 -name '*.app' -type d 2>/dev/null | head -1)"
if [[ -n "$APP_DIR" ]]; then
  ok "app bundle found: $(basename "$APP_DIR")"
else
  bad "no .app bundle under Payload/"
  echo ""; echo "RESULT: PASS=$PASS FAIL=$FAIL WARN=$WARN"
  exit 1
fi

PLIST="$APP_DIR/Info.plist"
[[ -f "$PLIST" ]] || { bad "Info.plist missing from app bundle"; }

# ------------------------------------------------- 2..n. plist via python --
if [[ -f "$PLIST" ]]; then
  INFO_JSON="$(python3 - "$PLIST" <<'PY'
import json, plistlib, sys
try:
    with open(sys.argv[1], 'rb') as fh:
        p = plistlib.load(fh)
except Exception as exc:
    print(json.dumps({"_error": "%s: %s" % (type(exc).__name__, exc)}))
    sys.exit(0)
ats = p.get('NSAppTransportSecurity', {}) or {}
domains = sorted((ats.get('NSExceptionDomains') or {}).keys())
exe = p.get('CFBundleExecutable')
print(json.dumps({
    "bundle_id": p.get('CFBundleIdentifier'),
    "display_name": p.get('CFBundleDisplayName') or p.get('CFBundleName'),
    "short_version": p.get('CFBundleShortVersionString'),
    "build_version": p.get('CFBundleVersion'),
    "executable": exe,
    "min_ios": p.get('MinimumOSVersion'),
    "background_modes": p.get('UIBackgroundModes') or [],
    "allows_arbitrary_loads": bool(ats.get('NSAllowsArbitraryLoads')),
    "ats_domains": domains,
    "permissions": sorted(k for k in p if k.startswith('NS') and k.endswith('UsageDescription')),
    "_error": None,
}))
PY
)"

  if python3 -c 'import json,sys; sys.exit(0 if json.loads(sys.argv[1]).get("_error") is None else 1)' "$INFO_JSON" 2>/dev/null; then
    ok "Info.plist parses (python3 plistlib)"
  else
    bad "Info.plist unreadable: $INFO_JSON"
  fi

  get() { python3 -c 'import json,sys; d=json.loads(sys.argv[1]); v=d.get(sys.argv[2]); print("" if v is None else (v if isinstance(v,str) else json.dumps(v)))' "$INFO_JSON" "$1"; }

  BUNDLE_ID="$(get bundle_id)"
  DISPLAY_NAME="$(get display_name)"
  SHORT_VERSION="$(get short_version)"
  BUILD_VERSION="$(get build_version)"
  EXECUTABLE="$(get executable)"
  MIN_IOS="$(get min_ios)"
  BG_MODES="$(get background_modes)"
  ATS_DOMAINS="$(get ats_domains)"
  PERMS="$(get permissions)"
  ARBITRARY="$(get allows_arbitrary_loads)"

  echo ""
  echo "--- 2. Identity ---"
  echo "  Bundle ID:     ${BUNDLE_ID:-<none>}"
  echo "  Display name:  ${DISPLAY_NAME:-<none>}"
  echo "  Version:       ${SHORT_VERSION:-<none>} (build ${BUILD_VERSION:-<none>})"
  echo "  Min iOS:       ${MIN_IOS:-<none>}"
  echo "  Executable:    ${EXECUTABLE:-<none>}"

  if [[ -n "$EXPECT_BUNDLE_ID" ]]; then
    [[ "$BUNDLE_ID" == "$EXPECT_BUNDLE_ID" ]] \
      && ok "bundle ID matches $EXPECT_BUNDLE_ID" \
      || bad "bundle ID is '${BUNDLE_ID:-<none>}', expected $EXPECT_BUNDLE_ID"
  fi

  if [[ -n "$EXPECT_MIN_IOS" ]]; then
    if [[ -n "$MIN_IOS" ]]; then
      # compare as dotted versions
      low=$(python3 -c 'import sys; a,b=sys.argv[1].split("."),sys.argv[2].split("."); print("yes" if [int(x) for x in (a+["0"]*3)[:3]] < [int(x) for x in (b+["0"]*3)[:3]] else "no")' "$MIN_IOS" "$EXPECT_MIN_IOS")
      [[ "$low" == "no" ]] \
        && ok "MinimumOSVersion $MIN_IOS <= required $EXPECT_MIN_IOS" \
        || bad "MinimumOSVersion $MIN_IOS is newer than required $EXPECT_MIN_IOS"
    else
      bad "MinimumOSVersion absent; cannot prove the IPA runs on the target iOS"
    fi
  else
    [[ -n "$MIN_IOS" ]] && ok "MinimumOSVersion present: $MIN_IOS" || warn "MinimumOSVersion absent"
  fi

  echo ""
  echo "--- 3. Executable ---"
  if [[ -n "$EXECUTABLE" && -f "$APP_DIR/$EXECUTABLE" ]]; then
    ok "executable present: $EXECUTABLE"
    if command -v file >/dev/null 2>&1; then
      FT="$(file "$APP_DIR/$EXECUTABLE")"
      echo "  $FT"
      case "$FT" in
        *Mach-O*) ok "Mach-O binary (not a script/placeholder)" ;;
        *)        warn "not recognised as Mach-O by 'file'" ;;
      esac
    fi
  else
    bad "executable '$EXECUTABLE' not found in app bundle"
  fi

  echo ""
  echo "--- 4. ATS / network ---"
  if [[ -n "$EXPECT_ATS" ]]; then
    if [[ "$ATS_DOMAINS" == *"$EXPECT_ATS"* ]]; then
      ok "ATS exception domain present: $EXPECT_ATS"
    else
      bad "ATS exception domain missing: $EXPECT_ATS (found: ${ATS_DOMAINS:-none})"
    fi
  fi
  [[ "$ARBITRARY" == "True" ]] \
    && bad "NSAllowsArbitraryLoads is true (weakens ATS)" \
    || ok "NSAllowsArbitraryLoads is not enabled"

  echo ""
  echo "--- 5. Background modes ---"
  if [[ "$BG_MODES" == *fetch* ]]; then
    ok "UIBackgroundModes includes fetch (allows periodic refresh)"
  else
    warn "UIBackgroundModes does not include fetch (found: ${BG_MODES:-none})"
  fi

  echo ""
  echo "--- 6. Usage descriptions ---"
  echo "  ${PERMS:-<none>}"
  [[ -n "$PERMS" ]] && ok "usage descriptions present" || warn "no NS*UsageDescription keys"
else
  bad "Info.plist absent; skipped identity/ATS checks"
fi

# ------------------------------------------------------- 7. signing state --
echo ""
echo "--- 7. Signing state (must be UNSIGNED for on-device signing) ---"
if [[ -e "$APP_DIR/embedded.mobileprovision" ]]; then
  bad "embedded.mobileprovision present — this IPA is already provisioned, not unsigned"
else
  ok "no embedded.mobileprovision (unsigned, ready for siboot/SideStore)"
fi
if [[ -d "$APP_DIR/_CodeSignature" ]]; then
  warn "_CodeSignature/ present — an existing signature will be replaced on-device"
else
  ok "no _CodeSignature/ directory"
fi
LEAKED="$(find "$WORKDIR" \( -name '*.p12' -o -name '*.mobileprovision' \) 2>/dev/null | head -1)"
if [[ -n "$LEAKED" ]]; then
  bad "a certificate/profile file leaked into the IPA: ${LEAKED#"$WORKDIR"/} — do not ship this"
else
  ok "no .p12 / .mobileprovision anywhere in the archive"
fi

# ---------------------------------------------------------- 8. frameworks --
echo ""
echo "--- 8. Bundled frameworks ---"
if [[ -d "$APP_DIR/Frameworks" ]]; then
  FW="$(ls "$APP_DIR/Frameworks" 2>/dev/null | tr '\n' ' ')"
  ok "Frameworks/: $FW"
else
  warn "no Frameworks/ directory (llama.framework expected for on-device models)"
fi

# ------------------------------------------------------------- 9. digest ---
echo ""
echo "--- 9. Digest ---"
SHA="$(sha256sum "$IPA_PATH" 2>/dev/null | cut -d' ' -f1 || shasum -a 256 "$IPA_PATH" | cut -d' ' -f1)"
ok "SHA-256: $SHA"

# ---------------------------------------------------------------- report ---
echo ""
echo "==============================="
echo "RESULT: PASS=$PASS FAIL=$FAIL WARN=$WARN"
if [[ $FAIL -gt 0 ]]; then
  echo "FAILED ITEMS:"
  for item in "${FAILED_ITEMS[@]}"; do echo "  - $item"; done
fi

if [[ -n "$JSON_OUT" ]]; then
  python3 - "$JSON_OUT" "$IPA_PATH" "$SHA" "$PASS" "$FAIL" "$WARN" "${FAILED_ITEMS[*]-}" <<'PY'
import json, sys
out, ipa, sha, p, f, w, failed = sys.argv[1:8]
json.dump({
    "ipa": ipa, "sha256": sha,
    "pass": int(p), "fail": int(f), "warn": int(w),
    "failed_items": [x for x in (failed.split() if failed else [])],
}, open(out, "w"), indent=2)
PY
  echo "wrote $JSON_OUT"
fi

[[ $FAIL -eq 0 ]] || exit 1
exit 0
