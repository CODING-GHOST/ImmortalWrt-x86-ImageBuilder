#!/usr/bin/env bash
set -euo pipefail
source shell/snapshot-apks.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
cat > manifest <<'EOF'
libblobmsg-json20261103 - 2026.11.03~a396f38a-r1
libubox20261103 - 2026.11.03~a396f38a-r1
libubus20261028 - 2026.10.28~db20eff5-r1
libubox-lua - 2026.11.03~a396f38a-r1
EOF
snapshot_libraries manifest > libraries
[[ $(wc -l < libraries) == 3 ]]
echo stale > libubox20260721-2026.07.21~e7608b69-r1.apk
echo plugin > luci-app-btop-0.1.0-r2.apk
if snapshot_files . libraries luci-app-btop >/dev/null 2>&1; then exit 1; fi
while read -r name _ version; do echo "$name" > "$name-$version.apk"; done < libraries
snapshot_files . libraries luci-app-btop | while read -r path; do
    sha256sum "${path#./}"
done > SHA256SUMS
[[ $(wc -l < SHA256SUMS) == 4 ]]
verify_snapshot_apks "$PWD" "$PWD/libraries" luci-app-btop
echo corrupt >> libubox20261103-2026.11.03~a396f38a-r1.apk
if verify_snapshot_apks "$PWD" "$PWD/libraries" luci-app-btop; then exit 1; fi
echo duplicate > luci-app-btop-0.1.0-r1.apk
if snapshot_files . libraries luci-app-btop >/dev/null 2>&1; then exit 1; fi
echo 'libubus20260925 - 2026.09.25~414c60a2-r1' >> manifest
if snapshot_libraries manifest >/dev/null 2>&1; then exit 1; fi
