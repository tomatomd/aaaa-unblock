#!/system/bin/sh
# SPDX-License-Identifier: LicenseRef-MITNC-1.0
# Rights-Reserved: TDM reserved under EU 2019/790 Art. 4(3), subject to LICENSE
# 解除 ColorOS 的 AAAA 查询拦截 —— late_start service 常驻校验
# 签名 YG-5BE7-351E-C3DA-CEEC / @tomatomd
#
# 背景：NetworkAssistSys 插件通过 netd 命令 oplusDnsRuleCmd 在 filter OUTPUT 末尾插入
#   -o wlan0 -p udp --dport 53 -m string --hex-string "|001c0001|" -j REJECT
# |001c0001| = QTYPE 28(AAAA) + QCLASS 1(IN)，即拦掉本机发往 wlan0 的全部明文 AAAA 查询。
# 本脚本只做一件事：把这条规则删掉，并每 5 分钟复查（Wi-Fi 重连/切网时系统会重新下发）。
#
# 权限点：root（模块脚本本身即 root）+ iptables/ip6tables 删除自己匹配到的规则
# 失败影响：删不掉就保持原状（AAAA 仍被拦），不影响其它链路；不写任何系统分区
# 回滚：停用/移除模块后重启；或 touch $MODDIR/stop 让循环退出（规则由系统恢复）
MODDIR=${0%/*}
LOG=/data/local/tmp/watch/aaaa-unblock.log
PIDF=/data/local/tmp/watch/aaaa-unblock.pid
LOCK=/data/local/tmp/watch/aaaa-unblock.lock
IPT=/system/bin/iptables
IP6T=/system/bin/ip6tables
IFACE=wlan0
INTERVAL=300

mkdir -p /data/local/tmp/watch

log() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG" 2>/dev/null
  # 日志超过 256KB 就截断，避免长期堆积
  if [ -f "$LOG" ]; then
    sz=$(wc -c < "$LOG" 2>/dev/null)
    [ "${sz:-0}" -gt 262144 ] && : > "$LOG"
  fi
}

# 单实例：mkdir 原子锁 + pidfile 只校验已知 pid，绝不遍历 /proc 按名字杀进程
if ! mkdir "$LOCK" 2>/dev/null; then
  old=$(cat "$PIDF" 2>/dev/null)
  if [ -n "$old" ] && [ -d "/proc/$old" ]; then
    if grep -q aaaa-unblock "/proc/$old/cmdline" 2>/dev/null; then
      exit 0
    fi
  fi
  rm -rf "$LOCK" 2>/dev/null
  mkdir "$LOCK" 2>/dev/null || exit 0
fi
echo $$ > "$PIDF"

# 删除一条匹配规则；只按精确特征匹配，不动其它任何规则
strip_rules() {
  bin="$1"; from="$2"; rej="$3"
  n=0
  while [ "$n" -lt 8 ]; do
    spec=$("$bin" -S OUTPUT 2>/dev/null \
      | grep -- '-o '"$IFACE" \
      | grep -- '--dport 53' \
      | grep -- '001c0001' \
      | grep -- "--from $from" \
      | head -n 1)
    [ -z "$spec" ] && break
    # -S 输出里 --hex-string 带双引号，必须去掉，否则 iptables 解析不到 |001c0001|
    args=$(echo "$spec" | sed 's/^-A //; s/"//g')
    if [ -n "$AAAA_DRYRUN" ]; then
      # shellcheck disable=SC2086
      if "$bin" -C $args 2>/dev/null; then
        log "dryrun match-ok [$bin] $spec"
      else
        log "dryrun match-FAIL [$bin] $spec"
      fi
      break
    fi
    # shellcheck disable=SC2086
    if "$bin" -D $args 2>/dev/null; then
      n=$((n + 1))
      log "deleted [$bin] $spec"
    else
      log "delete-failed [$bin] $spec"
      break
    fi
  done
  [ "$n" -gt 0 ] && log "removed $n rule(s) via $bin"
  return 0
}

sweep() {
  strip_rules "$IPT" 20 icmp-admin-prohibited
  strip_rules "$IP6T" 40 icmp6-adm-prohibited
}

# 系统服务在开机后才连上 Wi-Fi 并下发规则，先密集扫 2 分钟，再转常态 5 分钟
log "service start pid=$$ iface=$IFACE interval=${INTERVAL}s"
i=0
while [ "$i" -lt 12 ]; do
  sweep
  sleep 10
  i=$((i + 1))
done
log "boot phase done, switch to ${INTERVAL}s cadence"

while :; do
  [ -f "$MODDIR/disable" ] && { log "module disabled, exit"; break; }
  [ -f "$MODDIR/remove" ] && { log "module marked remove, exit"; break; }
  [ -f "$MODDIR/stop" ] && { log "stop flag present, exit"; break; }
  sweep
  sleep "$INTERVAL"
done

rm -rf "$LOCK" 2>/dev/null
[ "$(cat "$PIDF" 2>/dev/null)" = "$$" ] && rm -f "$PIDF" 2>/dev/null
exit 0
