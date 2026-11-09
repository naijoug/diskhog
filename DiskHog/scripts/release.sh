#!/bin/bash
# Create a signed, notarized, updatable candidate; optionally upload a draft.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/release-config.sh"
DRAFT=0
case "${1:-}" in
    '') ;;
    --draft) DRAFT=1 ;;
    --help|-h)
        echo 'Usage: ./DiskHog/scripts/release.sh [--draft]'
        echo 'Uses the public routing in release-config.sh and private Keychain credentials.'
        echo 'Creates a candidate locally. --draft uploads it to a verified GitHub draft only.'
        exit 0 ;;
    *) echo 'Unknown option'; exit 1 ;;
esac
if [ "$#" -gt 1 ]; then echo 'Too many arguments'; exit 1; fi
"$SCRIPT_DIR/build-and-package.sh" --notarize --updates --yes
if [ "$DRAFT" = 1 ]; then
    python3 "$SCRIPT_DIR/release-assets.py" draft "$SCRIPT_DIR/../dist/current"
fi
