#!/bin/bash
set -euo pipefail
export LC_ALL=C

# Record the SDK build inputs and exact set of generated APKs.
mapfile -t directories <<< "${ROUTER_APK_CACHE_PATHS:?Missing APK directories}"
shopt -s nullglob
apks=()
for directory in "${directories[@]}"; do
    apks+=("$directory"/*.apk)
done

if [[ ${#apks[@]} -ne 7 ]]; then
    echo "Expected 7 generated router APKs, found ${#apks[@]}" >&2
    exit 1
fi
for apk in "${apks[@]}"; do
    test -s "$apk"
done

printf '# %s\n' "${ROUTER_APK_KEY:?Missing APK build key}"
sha256sum -- "${apks[@]}"
