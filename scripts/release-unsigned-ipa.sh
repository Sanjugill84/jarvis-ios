#!/usr/bin/env bash
#
# release-unsigned-ipa.sh — turn a verified unsigned JARVIS IPA into a
# shippable release, with no secrets and no laptop.
#
# Why this exists: the GitHub Actions runner for this repo is blocked by a
# billing/spending limit, so a fresh CI build cannot be produced on demand.
# This script makes the *release* half of the pipeline reproducible from an IPA
# that was already built and verified, and it can pull that IPA straight from a
# past green run.
#
# It NEVER signs an IPA, NEVER handles a .p12/.mobileprovision, and NEVER
# prints a token. Verifying that the IPA is unsigned is part of the gate.
#
# Usage:
#   scripts/release-unsigned-ipa.sh --ipa PATH [options]
#
# Options:
#   --ipa PATH           IPA to release (required)
#   --from-run RUN_ID    download the unsigned IPA artifact from a GitHub
#                        Actions run instead of --ipa (see --repo)
#   --repo OWNER/REPO    repo for --from-run / --publish
#                        (default: Sanjugill84/jarvis-ios)
#   --tag TAG            release tag, e.g. v1.0.0-unsigned.1
#   --title TITLE        release title
#   --notes FILE         release notes file (default: generated)
#   --dist DIR           output directory (default: ./dist-release)
#   --publish            actually create the GitHub Release (default: DRY RUN)
#   --help
#
# Exit codes: 0 ok, 1 verification/publish failure, 2 usage error.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

IPA=""
FROM_RUN=""
REPO="Sanjugill84/jarvis-ios"
TAG=""
TITLE=""
NOTES=""
DIST="$REPO_ROOT/dist-release"
PUBLISH=0

die() { echo "ERROR: $*" >&2; exit 2; }
info() { echo ">> $*"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --ipa)       IPA="${2:-}"; shift 2 ;;
    --from-run)  FROM_RUN="${2:-}"; shift 2 ;;
    --repo)      REPO="${2:-}"; shift 2 ;;
    --tag)       TAG="${2:-}"; shift 2 ;;
    --title)     TITLE="${2:-}"; shift 2 ;;
    --notes)     NOTES="${2:-}"; shift 2 ;;
    --dist)      DIST="${2:-}"; shift 2 ;;
    --publish)   PUBLISH=1; shift ;;
    -h|--help)   sed -n '2,40p' "$0"; exit 0 ;;
    *)           die "unknown option: $1" ;;
  esac
done

[[ -n "$IPA" || -n "$FROM_RUN" ]] || die "need --ipa PATH or --from-run RUN_ID"
[[ -z "$IPA" || -z "$FROM_RUN" ]] || die "use either --ipa or --from-run, not both"

SCRIPT_DIR="$REPO_ROOT/scripts"
[[ -x "$SCRIPT_DIR/verify-ipa.sh" ]] || die "missing scripts/verify-ipa.sh"

# ------------------------------------------------------- 0. obtain the IPA --
WORK="$(mktemp -d "${TMPDIR:-/tmp}/jarvis-release.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

RUN_COMMIT=""
RUN_BRANCH=""
RUN_URL=""

if [[ -n "$FROM_RUN" ]]; then
  command -v gh >/dev/null 2>&1 || die "gh CLI required for --from-run"
  info "fetching unsigned IPA artifact from run $FROM_RUN of $REPO"
  gh run download "$FROM_RUN" --repo "$REPO" \
      --pattern 'JARVISApp-unsigned-ipa*' --dir "$WORK/run" \
    || die "could not download artifact from run $FROM_RUN (expired? billing? auth?)"
  IPA="$(find "$WORK/run" -name '*.ipa' -type f | head -1)"
  [[ -n "$IPA" ]] || die "no .ipa found in the run's artifacts"
  info "got: $IPA ($(stat -c '%s' "$IPA" 2>/dev/null || stat -f '%z' "$IPA") bytes)"
  # Provenance comes from the CI run, not from whatever branch this checkout
  # happens to be on: the artifact was built from the run's head commit.
  RUN_COMMIT="$(gh run view "$FROM_RUN" --repo "$REPO" --json headSha --jq '.headSha' 2>/dev/null || true)"
  RUN_BRANCH="$(gh run view "$FROM_RUN" --repo "$REPO" --json headBranch --jq '.headBranch' 2>/dev/null || true)"
  RUN_URL="$(gh run view "$FROM_RUN" --repo "$REPO" --json url --jq '.url' 2>/dev/null || true)"
fi

[[ -f "$IPA" ]] || die "IPA not found: $IPA"

# ------------------------------------------------------- 1. verification gate
info "verifying the IPA (release is blocked if this fails)"
"$SCRIPT_DIR/verify-ipa.sh" "$IPA" --json "$WORK/verify.json" || die "IPA verification FAILED — not releasing"

SHA="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["sha256"])' "$WORK/verify.json")"
[[ -n "$SHA" ]] || die "could not read sha256 from the verification report"
SIZE="$(stat -c '%s' "$IPA" 2>/dev/null || stat -f '%z' "$IPA")"

# --------------------------------------------------------- 2. provenance ---
if [[ -n "$RUN_COMMIT" && "$RUN_COMMIT" != "null" ]]; then
  COMMIT="$RUN_COMMIT"
  BRANCH="${RUN_BRANCH:-unknown}"
else
  COMMIT="$(git -C "$REPO_ROOT" rev-parse HEAD 2>/dev/null || echo unknown)"
  BRANCH="$(git -C "$REPO_ROOT" rev-parse --abbrev-ref HEAD 2>/dev/null || echo unknown)"
fi
BUILT_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

info "staging release in $DIST"
mkdir -p "$DIST"
DEST_IPA="$DIST/JARVIS-unsigned.ipa"
if [[ ! -f "$DEST_IPA" ]] || [[ "$(sha256sum "$DEST_IPA" | cut -d' ' -f1)" != "$SHA" ]]; then
  cp -f "$IPA" "$DEST_IPA"
else
  info "dist already holds an identical IPA; keeping it"
fi
( cd "$DIST" && sha256sum JARVIS-unsigned.ipa > SHA256SUMS )

MANIFEST="$DIST/release-manifest.json"
python3 - "$MANIFEST" "$DEST_IPA" "$SHA" "$SIZE" "$COMMIT" "$BRANCH" "$BUILT_AT" "$REPO" "$FROM_RUN" "$RUN_URL" <<'PY'
import json, sys
(manifest, ipa, sha, size, commit, branch, built_at, repo, run, run_url) = sys.argv[1:11]
json.dump({
    "artifact": "JARVIS-unsigned.ipa",
    "sha256": sha,
    "size_bytes": int(size),
    "source_commit": commit,
    "source_branch": branch,
    "staged_at_utc": built_at,
    "repo": repo,
    "ci_run": (run or None),
    "ci_run_url": (run_url or None),
    "signed": False,
    "note": "Unsigned. Sign on-device with siboot or SideStore using a free Apple Account.",
}, open(manifest, "w"), indent=2)
PY
info "wrote $MANIFEST"

# ------------------------------------------------------------ 3. publish ---
if [[ $PUBLISH -eq 0 ]]; then
  echo ""
  echo "=================== DRY RUN (nothing published) ==================="
  echo "IPA:        $DEST_IPA"
  echo "SHA-256:    $SHA"
  echo "Size:       $SIZE bytes"
  echo "Commit:     $COMMIT ($BRANCH)"
  echo "Repo:       $REPO"
  if [[ -n "$TAG" ]]; then
    echo "Would create: gh release create $TAG --repo $REPO \\"
    echo "                JARVIS-unsigned.ipa SHA256SUMS release-manifest.json"
  else
    echo "Would create: (no --tag given; add one to publish)"
  fi
  echo "Re-run with --publish --tag <tag> to actually publish."
  echo "==================================================================="
  exit 0
fi

command -v gh >/dev/null 2>&1 || die "gh CLI required to publish"
[[ -n "$TAG" ]] || die "--publish requires --tag"

info "publishing release $TAG to $REPO"
ASSETS=("$DEST_IPA" "$DIST/SHA256SUMS" "$MANIFEST")
[[ -n "$NOTES" && -f "$NOTES" ]] && ASSETS+=("$NOTES")

if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
  info "release $TAG already exists; uploading assets (clobber)"
  gh release upload "$TAG" "${ASSETS[@]}" --repo "$REPO" --clobber \
    || die "asset upload failed"
else
  NOTES_ARGS=(--notes "Unsigned JARVIS IPA. SHA-256 $SHA. Sign on-device with siboot or SideStore (free Apple Account, 7-day certificate). No credentials are contained in or required by this release.")
  [[ -n "$NOTES" && -f "$NOTES" ]] && NOTES_ARGS=(--notes-file "$NOTES")
  gh release create "$TAG" "${ASSETS[@]}" --repo "$REPO" \
      --title "${TITLE:-JARVIS unsigned IPA $TAG}" "${NOTES_ARGS[@]}" \
    || die "release creation failed"
fi

info "published. Verify with: gh release view $TAG --repo $REPO"
exit 0
