#!/bin/bash
set -euo pipefail
# 归档允许跟随 main 前进，镜像只能代表本次检出的源码。
if [[ "$GITHUB_REF" == refs/heads/main ]]; then
  git fetch --no-tags origin refs/heads/main
  case ${RELEASE_KERNEL:-K612} in
    K612) inputs=(.github/workflows/build-x86-64-25.12.yml x86-64) ;;
    K618) inputs=(.github/workflows/build-x86-64-6.18.yml x86-64/build.sh) ;;
    *) exit 1 ;;
  esac
  inputs+=(.github/workflows/release-x86-64.yml files shell tools/check_image.py tools/verify_release.py tools/build_guard.py tools/partition-dialog.js tools/router-gpt.c)
  inputs+=(":(exclude)$ROUTER_APK_MANIFEST")
  while IFS= read -r directory; do
    inputs+=(":(exclude,glob)$directory/*.apk")
  done <<< "$ROUTER_APK_CACHE_PATHS"
  if git diff --quiet "$GITHUB_SHA" FETCH_HEAD -- "${inputs[@]}"; then
    echo "current=true" >> "$GITHUB_OUTPUT"
    exit 0
  else
    status=$?
    # git diff 返回 1 表示存在差异，其余错误不能当作有效比较。
    if [[ $status -ne 1 ]]; then exit "$status"; fi
    echo "::warning::main 构建输入已更新，本次固件将发布为 Pre-release。" >&2
  fi
else
  echo "::notice::非 main 分支构建将发布为 Pre-release。"
fi
echo "current=false" >> "$GITHUB_OUTPUT"
