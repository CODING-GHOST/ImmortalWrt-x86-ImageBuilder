#!/usr/bin/env bash
set -euo pipefail
src=$(cd "$(dirname "$0")/apk/x86_64/25.12.2/proxy" && pwd)
(cd "$src" && sha256sum --strict --check SHA256SUMS)
names=()
versions=()
while read -r digest file; do
    [[ $file =~ ^(luci-(app|i18n)-[a-z0-9-]+)-([0-9][a-zA-Z0-9.~+-]*)\.apk$ ]]
    pkg=${BASH_REMATCH[1]}
    version=${BASH_REMATCH[3]}
    names+=("$pkg")
    versions+=("$pkg=$version")
    case $1 in
        stage)
            # An unpacked third-party bundle may have an older copy.
            rm -f -- "${2:?}/$pkg"-[0-9]*.apk
            cp "$src/$file" "$2/"
            ;;
        verify)
            grep -Fxq "$pkg - $version" "$2" || {
                echo "::error::Expected $pkg - $version in $2"
                exit 1
            }
            ;;
        *) exit 2 ;;
    esac
done < "$src/SHA256SUMS"
[[ ${#names[@]} == 5 ]]
if [[ $1 == stage ]]; then
    printf 'BUILD_PACKAGES := $(filter-out %s,$(BUILD_PACKAGES)) %s\n' \
        "${names[*]}" "${versions[*]}" > "$2/proxy-versions.mk"
fi
