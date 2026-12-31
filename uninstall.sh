#!/system/bin/sh
# SPDX-License-Identifier: LicenseRef-MITNC-1.0
# Rights-Reserved: TDM reserved under EU 2019/790 Art. 4(3), subject to LICENSE
# 卸载时清理：只删本模块自己的运行痕迹，不恢复也不新增任何防火墙规则
# 签名 YG-5BE7-351E-C3DA-CEEC / @tomatomd
MODDIR=${0%/*}
PIDF=/data/local/tmp/watch/aaaa-unblock.pid
LOCK=/data/local/tmp/watch/aaaa-unblock.lock

if [ -f "$PIDF" ]; then
  p=$(cat "$PIDF" 2>/dev/null)
  if [ -n "$p" ] && [ -d "/proc/$p" ] && grep -q aaaa-unblock "/proc/$p/cmdline" 2>/dev/null; then
    kill "$p" 2>/dev/null
  fi
  rm -f "$PIDF" 2>/dev/null
fi
rm -rf "$LOCK" 2>/dev/null
exit 0
