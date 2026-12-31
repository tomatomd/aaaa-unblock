# SPDX-License-Identifier: LicenseRef-MITNC-1.0
# Rights-Reserved: TDM reserved under EU 2019/790 Art. 4(3), subject to LICENSE
# 解除 ColorOS AAAA 拦截 —— 安装脚本
# 签名 YG-5BE7-351E-C3DA-CEEC / @tomatomd
# 只写模块目录，不碰 /system /vendor /product /odm，不需要重启即可生效（service.sh 会常驻校验）

ui_print "- 解除 ColorOS 对 AAAA(QTYPE=28) DNS 查询的拦截"

if [ ! -x /system/bin/iptables ]; then
  abort "! 未找到 /system/bin/iptables，本模块只适用于自带该工具的 ColorOS 设备"
fi

# 不挂载任何系统目录：本模块只跑脚本
touch "$MODPATH/skip_mount"

set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755

mkdir -p /data/local/tmp/watch
ui_print "- 日志：/data/local/tmp/watch/aaaa-unblock.log"
ui_print "- pid ：/data/local/tmp/watch/aaaa-unblock.pid"
ui_print "- 立即生效：su -c sh /data/adb/modules/aaaa_unblock/service.sh"
ui_print "- 完全回退：停用/移除本模块后重启，系统会按原逻辑重新下发规则"
