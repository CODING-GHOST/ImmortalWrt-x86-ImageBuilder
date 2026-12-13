#!/bin/sh
# 旧版直接放在 /etc 下的 YAML 不被新版服务接受。
[ -f /etc/router-preserve ] && [ -s /etc/AdGuardHome.yaml ] || exit 0
sh -e <<'MIGRATE' || exit 1
    umask 077
    test -x /etc/init.d/adguardhome
    test -x /usr/bin/AdGuardHome
    dir=/etc/adguardhome
    mkdir -p "$dir"
    cp /etc/AdGuardHome.yaml "$dir/adguardhome.yaml.new"
    chmod 600 "$dir/adguardhome.yaml.new"
    mv "$dir/adguardhome.yaml.new" "$dir/adguardhome.yaml"
    chown adguardhome:adguardhome "$dir" "$dir/adguardhome.yaml"
    chmod 700 "$dir"
    uci -q delete adguardhome.config.config || :
    uci -q delete adguardhome.config.workdir || :
    uci set adguardhome.config=adguardhome
    uci set adguardhome.config.config_file="$dir/adguardhome.yaml"
    uci set adguardhome.config.enabled=1
    uci commit adguardhome
    /etc/init.d/adguardhome enable
    if [ -x /etc/init.d/AdGuardHome ]; then /etc/init.d/AdGuardHome disable; fi
    rm /etc/AdGuardHome.yaml
MIGRATE
exit 0
