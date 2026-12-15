#!/usr/bin/env bash
# Use the same checkout for the SDK, expected plugin names and Release tag.
set -euo pipefail
src=${1:?missing plugin checkout}
out=${2:?missing APK directory}
list=${3:?missing plugin list}
commit=${4:?missing commit}
[[ "$commit" =~ ^[0-9a-f]{40}$ && $(git -C "$src" rev-parse HEAD) == "$commit" ]]
mapfile -t plugins < "$list"
(( ${#plugins[@]} > 0 ))
helper="$src/release_apks.py"
mkdir -p "$out"
if [[ -f "$out/SHA256SUMS" && -f "$helper" ]] &&
   python3 "$helper" verify "$out" "$commit" "${plugins[@]}"; then
    source=Cache
else
    # Never mix unverified cached files with downloads or compiler output.
    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
    if [[ -f "$helper" ]]; then
        missing=$(python3 "$helper" reuse "$work" "$commit" "${plugins[@]}")
    else
        # Compatibility with older --list commits predating Release support.
        missing="${plugins[*]}"
    fi
    source=Release
    if [[ -n $missing ]]; then
        read -ra targets <<< "$missing"
        echo "SDK 编译：$missing"
        bash "$src/build-apk.sh" "$work" "${targets[@]}"
        source=SDK
        if (( ${#targets[@]} < ${#plugins[@]} )); then source=Release+SDK; fi
    fi
    if [[ -f "$helper" ]]; then
        python3 "$helper" seal "$work" "$commit" "${plugins[@]}"
    else
        (cd "$work" && sha256sum luci-app-*.apk > SHA256SUMS)
    fi
    (cd "$work" && sha256sum --strict -c SHA256SUMS)
    # The output directory is dedicated to the luci-ccc Actions cache.
    rm -f -- "$out"/luci-app-*.apk
    cp -- "$work"/luci-app-*.apk "$work/SHA256SUMS" "$out/"
fi
cp "$list" "$out/plugins.list"
echo "luci-ccc $commit · $source" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
if [[ -n ${GITHUB_OUTPUT:-} ]]; then echo "source=$source" >> "$GITHUB_OUTPUT"; fi
