#!/bin/bash
# Rebuild only the archive commit on top of main. Leave HEAD, the real index
# and all firmware build inputs at the revision selected by workflow_dispatch.
set -euo pipefail

workflow=.github/workflows/build-x86-64-25.12.yml
base=$(git rev-parse HEAD)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
paths=("${ROUTER_APK_MANIFEST:?}")
while IFS= read -r directory; do
    paths+=(":(glob)$directory/*.apk")
done <<< "${ROUTER_APK_CACHE_PATHS:?}"

# Include the SDK image, cache inputs, output directories and SDK invocation.
sdk_settings() {
    git show "$1:$workflow" | sed -n \
        -e '/^      ROUTER_APK_SDK_IMAGE:/,/^    outputs:/p' \
        -e '/^          ROUTER_APK_KEY: router-apks-/p' \
        -e '/^        id: router-apk-cache$/,/^      - name: 生成 .*APK 校验清单/p'
}

sdk_settings "$base" > "$tmp/settings"
test -s "$tmp/settings"
export GIT_INDEX_FILE="$tmp/index"
for attempt in 1 2 3 4; do
    if (( attempt > 1 )); then sleep "$((2 ** (attempt-1)))"; fi
    echo "APK 归档尝试 $attempt/4"
    if ! git fetch --no-tags origin refs/heads/main; then continue; fi
    tip=$(git rev-parse FETCH_HEAD)
    sdk_settings "$tip" > "$tmp/current"
    if ! cmp -s "$tmp/settings" "$tmp/current" ||
       ! git diff --quiet "$base" "$tip" -- shell/build-router-apks.sh shell/kucat-default.config shell/router-apk-manifest.sh; then
        echo "::warning::SDK 编译输入已变化，跳过旧 APK 归档。"
        exit 1
    fi

    git read-tree "$tip"
    git add -A -- "${paths[@]}"
    tree=$(git write-tree)
    if [[ "$tree" == "$(git rev-parse "$tip^{tree}")" ]]; then
        echo "main 已包含相同的 APK 归档。"
        exit 0
    fi
    if ! git diff --quiet "$base" "$tip" -- "${paths[@]}"; then
        echo "::warning::main 上的 APK 或清单已被其他提交更新，保留远端版本。"
        exit 1
    fi

    commit=$(git -c user.name='github-actions[bot]' \
        -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
        commit-tree "$tree" -p "$tip" -m 'Archive ImmortalWrt 25.12.2 router APKs')
    if git push origin "$commit:refs/heads/main"; then
        echo "APK 已归档到 $commit"
        exit 0
    fi
done
echo "::warning::无法将 APK 归档到 main，保留本次构建产物。"
exit 1
