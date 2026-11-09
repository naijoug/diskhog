#!/bin/bash
# Accept a signed .app or .dmg. Notarize apps before building update archives.
set -euo pipefail
INPUT="${1:?Usage: notarize-and-staple.sh /path/to/DiskHog.app-or.dmg}"
ARTIFACT="$(cd "$(dirname "$INPUT")" && pwd)/$(basename "$INPUT")"
NOTARY_PROFILE="${NOTARY_PROFILE:-DiskHogNotary}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
case "$ARTIFACT" in
    *.app)
        [ -d "$ARTIFACT" ] || exit 1
        codesign --verify --deep --strict --verbose=2 "$ARTIFACT"
        ditto -c -k --sequesterRsrc --keepParent "$ARTIFACT" "$WORK/submission.zip"
        SUBMISSION="$WORK/submission.zip" ;;
    *.dmg)
        [ -f "$ARTIFACT" ] || exit 1
        codesign --verify --strict --verbose=2 "$ARTIFACT"
        SUBMISSION="$ARTIFACT" ;;
    *) echo 'Only .app and .dmg artifacts are supported'; exit 1 ;;
esac
xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null
# Persist submission IDs/status for interrupted or slow Apple submissions.
EVIDENCE_DIR="${NOTARY_EVIDENCE_DIR:-$(dirname "$ARTIFACT")/notary-evidence}"
mkdir -p "$EVIDENCE_DIR"
RUN_DIR="$(mktemp -d "$EVIDENCE_DIR/$(basename "$ARTIFACT").XXXXXX")"
RESULT="$RUN_DIR/submission.json"
# Submit separately from polling so a wait/network timeout cannot lose the ID.
shasum -a 256 "$SUBMISSION" > "$RUN_DIR/submitted-sha256.txt"
if ! xcrun notarytool submit "$SUBMISSION" --keychain-profile "$NOTARY_PROFILE" \
    --no-wait --output-format json > "$RESULT"; then
    echo "Submission outcome unknown. Check notary history before retrying. Evidence: $RUN_DIR"
    exit 1
fi
SUBMISSION_ID="$(plutil -extract id raw "$RESULT")"
echo "Notary submission: $SUBMISSION_ID (evidence: $RUN_DIR)"
STATUS=0
xcrun notarytool wait "$SUBMISSION_ID" --keychain-profile "$NOTARY_PROFILE" \
    --timeout 20m --output-format json > "$RUN_DIR/status.json" || STATUS=$?
ACCEPTED="$(plutil -extract status raw "$RUN_DIR/status.json" 2>/dev/null || true)"
if [ "$STATUS" != 0 ] || [ "$ACCEPTED" != Accepted ]; then
    xcrun notarytool log "$SUBMISSION_ID" "$RUN_DIR/notary.log.json" \
        --keychain-profile "$NOTARY_PROFILE" || true
    echo "Notarization not accepted (status: ${ACCEPTED:-unknown}; submission: $SUBMISSION_ID). Evidence: $RUN_DIR"
    exit 1
fi
xcrun stapler staple "$ARTIFACT"
xcrun stapler validate "$ARTIFACT"
case "$ARTIFACT" in
    *.app) spctl -a -vv -t execute "$ARTIFACT" ;;
    *.dmg) spctl -a -vv -t open --context context:primary-signature "$ARTIFACT" ;;
esac
echo "Notarized and stapled: $ARTIFACT"
