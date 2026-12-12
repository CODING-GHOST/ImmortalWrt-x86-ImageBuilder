#!/bin/sh

# 只替换出厂主机名，保留升级前已设置的名称。
case "$(uci -q get 'system.@system[0].hostname')" in
    ''|ImmortalWrt|OpenWrt)
        uci set 'system.@system[0].hostname=CCC-IMWrt' && uci commit system || exit 1
        ;;
esac

exit 0
