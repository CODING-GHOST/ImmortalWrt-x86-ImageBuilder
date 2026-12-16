#!/usr/bin/env bash
# Read the ABI suffix AND package revision from the target manifest, not the rolling base feed.
snapshot_libraries() {
    local manifest=$1 base
    for base in libubox libblobmsg-json libubus; do
        awk -v base="$base" '
            $1 ~ ("^" base "[0-9]+$") && $2 == "-" && NF == 3 &&
            $3 ~ /^[a-zA-Z0-9._+~-]+$/ { name=$1; version=$3; count++ }
            END {
                if (count != 1) {
                    print "Expected exactly one ABI for " base " in " FILENAME > "/dev/stderr"
                    exit 1
                }
                print name " - " version
            }' "$manifest" || return 1
    done
}

# List only the files allowed into ImageBuilder. Never import the entire SDK base directory.
snapshot_files() {
    local dir=$1 libraries=$2 name version pkg file
    local -a matches
    shift 2
    while read -r name _ version; do
        file="$dir/$name-$version.apk"
        [[ -s $file && ! -L $file ]] || { echo "Missing SDK library: $file" >&2; return 1; }
        printf '%s\n' "$file"
    done < "$libraries"
    for pkg in "$@"; do
        [[ $pkg =~ ^luci-app-[a-z0-9_-]+$ ]] || return 1
        matches=("$dir/$pkg"-[0-9]*.apk)
        [[ ${#matches[@]} == 1 && -s ${matches[0]} && ! -L ${matches[0]} ]] ||
            { echo "Missing or duplicate APK: $pkg" >&2; return 1; }
        printf '%s\n' "${matches[0]}"
    done
}

verify_snapshot_apks() (
    local dir=$1 libraries=$2
    shift 2
    cd "$dir" || exit 1
    set -o pipefail
    snapshot_files . "$libraries" "$@" | while read -r path; do
        sha256sum "${path#./}" || exit 1
    done | cmp -s SHA256SUMS -
)
