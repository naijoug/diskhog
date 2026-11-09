#!/bin/bash
# Explicitly opt-in acceptance: installs a temporary signed app and briefly creates
# one hash-guarded history fixture. Does not replace /Applications or publish.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/../../.." && pwd)"
CANDIDATE="${1:?Usage: verify-1.1.0.sh directory-with-verified-v1.1.0-assets}"
CANDIDATE="$(cd "$CANDIDATE" && pwd)"
source "$SCRIPT_DIR/../release-config.sh"
python3 "$SCRIPT_DIR/../release-assets.py" verify "$CANDIDATE"
WORK="$(mktemp -d /tmp/diskhog-upgrade-acceptance.XXXXXX)"
CHECKOUT="$REPO/DiskHog/build/SourcePackages/checkouts/Sparkle"
FRAMEWORKS="$REPO/DiskHog/build/SourcePackages/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64"
SIGNER="$REPO/DiskHog/build/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update"
[ "$(git -C "$CHECKOUT" rev-parse HEAD)" = eef1a539a373c1f1a320624b1130fc5de7b2e100 ] || { echo 'Sparkle must match the 2.10.0 candidate'; exit 1; }
mkdir -p "$WORK/include/Sparkle" "$WORK/tools" "$WORK/source"
cp "$CHECKOUT/InstallerLauncher/SUInstallerLauncher+Private.h" "$CHECKOUT/Sparkle/SPUUserAgent+Private.h" "$WORK/include/Sparkle/"
xcrun clang -fobjc-arc -fmodules -fmodules-cache-path="$WORK/module-cache" \
    -DSPU_OBJC_DIRECT= -DSPU_OBJC_DIRECT_MEMBERS= -Wno-deprecated-declarations \
    -framework Foundation -framework AppKit -framework Sparkle -F "$FRAMEWORKS" \
    -I "$WORK/include" -Wl,-rpath,"$FRAMEWORKS" \
    "$CHECKOUT/sparkle-cli/main.m" "$CHECKOUT/sparkle-cli/SPUCommandLineDriver.m" \
    "$CHECKOUT/sparkle-cli/SPUCommandLineUserDriver.m" -o "$WORK/tools/sparkle"
python3 - "$REPO" "$WORK/source" <<'PY'
import hashlib, subprocess, sys
from pathlib import Path
root, output = map(Path, sys.argv[1:])
manifest = {line.split('  ', 1)[1]: line.split('  ', 1)[0] for line in
            (root/'DiskHog/docs/validation/2026-10-21-updates/source-sha256.txt').read_text().splitlines() if '  ' in line}
for path in ['Models/DiskItem.swift','Models/DiskSnapshot.swift','Models/DiskHogError.swift','Services/Logger.swift','Services/StorageService.swift']:
    name = 'DiskHog/DiskHog/' + path
    data = subprocess.check_output(['git', '-C', str(root), 'show', '998917322825d4bca528ad804e2ff9404dcc423e:' + name])
    assert hashlib.sha256(data).hexdigest() == manifest[name], name
    (output/Path(path).name).write_bytes(data)
PY
cp "$SCRIPT_DIR/UpgradeProbe.swift" "$WORK/source/main.swift"
xcrun swiftc -module-cache-path "$WORK/swift-cache" "$WORK/source/"*.swift -o "$WORK/tools/probe"
echo "Acceptance artifacts: $WORK"
python3 "$SCRIPT_DIR/live-upgrade.py" "$WORK/run" "$CANDIDATE" "$WORK/tools/sparkle" "$WORK/tools/probe" "$SIGNER"
