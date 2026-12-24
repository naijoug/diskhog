#!/bin/bash
# Public routing only. Private signing identities and Keychain profile names live outside this repo.
_diskhog_config_dir="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
for _diskhog_env in \
    "${APPLE_RELEASE_CONFIG:-}" \
    "${HOME}/.config/naijoug/apple-release.env" \
    "${_diskhog_config_dir}/release-config.local.sh"
do
    if [ -n "$_diskhog_env" ] && [ -f "$_diskhog_env" ]; then
        # shellcheck disable=SC1090
        source "$_diskhog_env"
        break
    fi
done
unset _diskhog_config_dir _diskhog_env
if [ -z "${DEVELOPER_ID_APPLICATION:-}" ] && command -v security >/dev/null 2>&1; then
    _diskhog_ids="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | awk '!seen[$0]++')"
    if [ "$(printf '%s\n' "$_diskhog_ids" | sed '/^$/d' | wc -l | tr -d ' ')" = "1" ]; then
        DEVELOPER_ID_APPLICATION="$_diskhog_ids"
    fi
    unset _diskhog_ids
fi
if [ -z "${DEVELOPMENT_TEAM:-}" ] && [[ "${DEVELOPER_ID_APPLICATION:-}" =~ \(([A-Z0-9]{10})\)$ ]]; then
    DEVELOPMENT_TEAM="${BASH_REMATCH[1]}"
fi
export DEVELOPER_ID_APPLICATION="${DEVELOPER_ID_APPLICATION:-}"
export DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM:-}"
export NOTARY_PROFILE="${NOTARY_PROFILE:-}"
export SPARKLE_KEY_ACCOUNT="${SPARKLE_KEY_ACCOUNT:-com.diskhog.DiskHog}"
export DISKHOG_RELEASE_REPOSITORY="${DISKHOG_RELEASE_REPOSITORY:-naijoug/diskhog}"
