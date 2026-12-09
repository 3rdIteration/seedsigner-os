#!/bin/bash
# Verify that the STOCK upstream SeedSigner release images are reproducible from CI.
#
# Dispatches the app repo's "Build Pi & Lafrite" workflow (build-buildroot.yml)
# with the *upstream* repos (seedsigner/seedsigner + seedsigner/seedsigner-os)
# and smartcard disabled, i.e. a stock build with no SeedKeeper additions. The
# app is cloned inside build.sh with the authentic repo URL and branch, so
# version.json records fork=SeedSigner and name=<source-ref> exactly like the
# devs' offline release builds — which is what makes the whole-image hashes
# comparable.
#
# Usage:
#   stock-verify.sh <app-ref> <os-ref> [options]
#     <app-ref>   seedsigner/seedsigner ref to build (branch/tag/sha), e.g. 0.8.8
#     <os-ref>    seedsigner/seedsigner-os ref to build. Prefer the tag's COMMIT
#                 SHA: refs like "0.8.8" can exist as BOTH branch and tag and
#                 resolve ambiguously (the tag is what release images were built
#                 from).
#
# Options:
#   --expect FILE          sha256sum-format file ("<hash>  <name>") of expected
#                          hashes to check the produced images against
#   --release OWNER/REPO@TAG
#                          fetch expected hashes from a GitHub release's asset
#                          digests instead of a file (e.g. SeedSigner/seedsigner@0.8.8)
#   --boards "a b ..."     boards to build (default "pi0 pi02w pi2 pi4"; lafrite
#                          has smartcard-only configs so it is not stock-buildable)
#   --workflow-repo O/R    repo hosting build-buildroot.yml (default 3rdIteration/seedsigner)
#   --no-wait              dispatch only and print the run ids
#
# Output: a sha256sum-format manifest (stock-verify-<os-ref>.sha256) is written
# to the current directory and printed. With --expect/--release the manifest is
# compared via compare-hashes.py; exit code 0 = all boards matched.
#
# Requires: authenticated gh. Each board build takes ~40-80 min; the script
# blocks until all dispatched runs finish (runs build in parallel on CI).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

APP_REF="${1:?usage: stock-verify.sh <app-ref> <os-ref> [options]}"
OS_REF="${2:?usage: stock-verify.sh <app-ref> <os-ref> [options]}"
shift 2

UPSTREAM_APP="seedsigner/seedsigner"
UPSTREAM_OS="seedsigner/seedsigner-os"
WF_REPO="3rdIteration/seedsigner"
BOARDS="pi0 pi02w pi2 pi4"
EXPECT_FILE=""
RELEASE_SPEC=""
NO_WAIT=0

while [ $# -gt 0 ]; do
    case "$1" in
        --expect)      EXPECT_FILE="$2"; shift 2 ;;
        --release)     RELEASE_SPEC="$2"; shift 2 ;;
        --boards)      BOARDS="$2"; shift 2 ;;
        --workflow-repo) WF_REPO="$2"; shift 2 ;;
        --no-wait)     NO_WAIT=1; shift ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

MANIFEST="stock-verify-$(echo "$OS_REF" | cut -c1-12).sha256"
declare -A RUN_IDS

echo "== dispatching stock builds: app=$UPSTREAM_APP@$APP_REF os=$UPSTREAM_OS@$OS_REF boards='$BOARDS' via $WF_REPO"
for board in $BOARDS; do
    gh workflow run build-buildroot.yml --repo "$WF_REPO" --ref dev \
        -f os-repo="$UPSTREAM_OS" -f os-ref="$OS_REF" \
        -f app-repo="$UPSTREAM_APP" -f source-ref="$APP_REF" \
        -f target="$board" -f smartcard=false -f dev=false \
        -f debug-rootfs=false -f enable-error-diagnostics=false \
        -f testing-build=false -f upload-release=false
    # The dispatch API returns no run id; find the newest matching run by title
    # (the workflow's display title embeds target + app repo/ref + smartcard state).
    sleep 10
    run_id=""
    for _ in 1 2 3 4 5 6; do
        run_id=$(gh run list --repo "$WF_REPO" --workflow build-buildroot.yml \
            --event workflow_dispatch --limit 10 \
            --json databaseId,displayTitle \
            --jq "[.[] | select(.displayTitle | contains(\"target ${board} from ${UPSTREAM_APP}@\"))][0].databaseId // empty")
        [ -n "$run_id" ] && break
        sleep 10
    done
    if [ -z "$run_id" ]; then
        echo "ERROR: could not find dispatched run for board $board" >&2
        exit 1
    fi
    echo "   $board -> run $run_id"
    RUN_IDS[$board]="$run_id"
done

if [ "$NO_WAIT" = "1" ]; then
    echo "== --no-wait: dispatched. Re-run with the same refs after the runs finish to collect hashes."
    exit 0
fi

echo "== waiting for ${#RUN_IDS[@]} build(s) (each ~40-80 min, parallel on CI)"
: > "$MANIFEST"
for board in $BOARDS; do
    run_id="${RUN_IDS[$board]}"
    gh run watch "$run_id" --repo "$WF_REPO" --exit-status >/dev/null || {
        echo "ERROR: run $run_id ($board) failed — see: gh run view $run_id --repo $WF_REPO --log-failed" >&2
        exit 1
    }
    # The "print sha256sum" step emits "<hash>  seedsigner_os...img" lines; log
    # lines carry timestamp/job prefixes, so extract just the hash+name pair.
    line=$(gh run view "$run_id" --repo "$WF_REPO" --log 2>/dev/null \
        | grep -oE '[0-9a-f]{64}  seedsigner_os[^ ]*\.img$' | tail -n 1 || true)
    if [ -z "$line" ]; then
        echo "ERROR: no sha256sum line found in run $run_id ($board)" >&2
        exit 1
    fi
    echo "$line" >> "$MANIFEST"
done

echo
echo "== produced hashes ($MANIFEST):"
cat "$MANIFEST"

if [ -n "$RELEASE_SPEC" ]; then
    rel_repo="${RELEASE_SPEC%@*}"
    rel_tag="${RELEASE_SPEC#*@}"
    EXPECT_FILE="$MANIFEST.expected"
    gh api "repos/${rel_repo}/releases/tags/${rel_tag//+/%2B}" \
        --jq '.assets[] | select(.name | endswith(".img")) | (.digest | sub("sha256:";"")) + "  " + .name' \
        > "$EXPECT_FILE"
    echo
    echo "== expected hashes (release $RELEASE_SPEC):"
    cat "$EXPECT_FILE"
fi

if [ -n "$EXPECT_FILE" ]; then
    echo
    python3 "$SCRIPT_DIR/compare-hashes.py" --manifest-ci "$EXPECT_FILE" --manifest-local "$MANIFEST"
fi
