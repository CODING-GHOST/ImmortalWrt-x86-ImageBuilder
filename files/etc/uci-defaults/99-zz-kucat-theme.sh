#!/bin/sh

# 在各主题的预置脚本运行后指定本固件的默认主题。
if [ -f /etc/config/kucat ] && [ -f /www/luci-static/kucat/css/style.css ]; then
    case "$(uci -q get luci.main.mediaurlbase)" in
        ''|/luci-static/bootstrap|/luci-static/argon|/luci-static/kucat)
            uci set luci.themes.KuCat=/luci-static/kucat &&
                uci set luci.main.mediaurlbase=/luci-static/kucat &&
                uci commit luci || exit 1
            ;;
    esac
fi

exit 0
