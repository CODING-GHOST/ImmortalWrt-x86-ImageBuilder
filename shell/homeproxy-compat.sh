#!/bin/bash
# Backport 8583c20 only to the matching stable APK. Never patch live UCI data.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
cd "${1:?missing ImageBuilder rootfs}"
client=etc/homeproxy/scripts/generate_client.uc
migration=etc/homeproxy/scripts/migrate_config.uc
view=www/luci-static/resources/view/homeproxy/client.js

if grep -q 'sniff_override_destination' "$client"; then
    # Zero-context hunks require byte-for-byte matching inputs.
    sha256sum -c - <<SUMS
7545f12f2af648ab09c64bea943257ed5c768f8689d910d3beb9aed15b069812  $client
bb56410eed07cd771f0ea417be68662669e4aaff98fe8963e3035ce21554b286  $migration
5baa0691fe222386c3ee626edb75c5891739df8c936d837e6b026c0aeb0a3f99  etc/config/homeproxy
a36a27ce18d33492183299701623be7341a2f9c4a0752f5a2166018b7604af92  $view
SUMS
    patch -p1 -F0 -f < "$here/homeproxy-1.13.patch"
    sha256sum -c - <<SUMS
d6da4ba394d37cc211770e34aa5c8285149a8082654e30590e8d219127c67655  $client
e58a94f90a7df52f21fe2490f1060ba2cf831e20a52cba997c814a2dcd96d2bf  $migration
efde3120407928d179b0177f27e423f93128e4e078b0e5cc8979254089883f9e  etc/config/homeproxy
955933092e505e819646e77bf59eadb812a586b40193a1e6bc3195018deefd54  $view
SUMS
fi

# Also validate newer feed packages which already contain the fix.
for file in "$client" "$migration" "$view" etc/config/homeproxy; do
    test -s "$file"
done
if grep -En 'sniff_override|^[[:space:]]*sniff:' "$client" "$view" etc/config/homeproxy; then
    echo 'HomeProxy still uses legacy sing-box inbound options' >&2
    exit 1
fi
grep -Eq "^[[:space:]]*action: 'hijack-dns'" "$client"
grep -Eq "^[[:space:]]*action: 'sniff'" "$client"
echo 'HomeProxy sing-box 1.13 compatibility verified'
