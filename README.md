# aaaa-unblock

解除 ColorOS 对 **AAAA（IPv6 地址）DNS 查询**的内核级拦截。KernelSU / Magisk 模块，不写系统分区。

作者 `@tomatomd` · 签名 `YG-5BE7-351E-C3DA-CEEC` · v1.0.0

## 症状

- 只有 AAAA 记录的域名（纯 IPv6 服务）在手机上永远解析不出来，`Could not resolve host`。
- 双栈域名只会走 IPv4，`curl -6` 一律失败，但 `ping6` 和直连 IPv6 地址却完全正常。
- WireGuard / 其它客户端用**域名**做 Endpoint 时连不上，换成 IP 就好。
- 自己写的程序发 AAAA 查询时，`send()` 直接返回 `EPERM`（Operation not permitted），包根本没出网卡。

## 根因

ColorOS 的 `NetworkAssistSys_plugin_CellularNetwork` 通过 netd 命令 `oplusDnsRuleCmd`
（实现于 `/system_ext/lib64/oplusex/com.oplus.NetworkAssistSys/liboplusNetd.so`，
符号 `OplusNetdCmdController::handleDnsRuleCmd`）在 `filter OUTPUT` 末尾插入：

```
-A OUTPUT -o wlan0 -p udp -m udp --dport 53 \
  -m string --hex-string "|001c0001|" --algo bm --from 20 --to 200 \
  -j REJECT --reject-with icmp-admin-prohibited
```

`ip6tables` 同款，只是 `--from 40`、`icmp6-adm-prohibited`。

`|001c0001|` 就是 DNS 问题段里的 **QTYPE=28（AAAA）+ QCLASS=1（IN）**。
于是本机经 wlan0 发往 53 端口的**全部明文 AAAA 查询**在内核里被 REJECT。

设计意图大概是「没有可用 IPv6 时别白等 AAAA 超时」，但在 IPv6 实际可用的网络里纯属误伤：
路由器明明能返回 AAAA，手机却一个都发不出去。

自查命令：

```sh
su -c '/system/bin/iptables -S OUTPUT | grep 001c0001'
su -c '/system/bin/ip6tables -S OUTPUT | grep 001c0001'
```

有输出就是中招了。

## 模块做什么

`service.sh` 在 late_start service 阶段常驻：

- 开机后前 2 分钟每 10 秒扫一次（等系统连上 Wi-Fi 并下发规则），之后每 300 秒复查一次；
- 只按 `-o wlan0` + `--dport 53` + `001c0001` + `--from 20/40` **精确匹配后逐条 `-D` 删除**；
- **不新增任何规则、不改其它链、不写 `/system` `/vendor` `/product` `/odm`**（带 `skip_mount`）；
- 单实例用 `mkdir` 原子锁 + pidfile 只校验已知 pid，不遍历 `/proc` 按名字杀进程；
- 日志 `/data/local/tmp/watch/aaaa-unblock.log`（超 256 KB 自动截断），
  pid `/data/local/tmp/watch/aaaa-unblock.pid`。

Wi-Fi 重连或切网后系统会重新下发规则，下一轮扫描会再删掉。

## 安装

从 [Releases](../../releases) 下载 `aaaa-unblock-v1.0.0.zip`，在 KernelSU / Magisk 管理器里刷入。

模块默认要等下次开机才由管理器拉起 `service.sh`。想**立即生效**（不重启）：

```sh
su -c sh /data/adb/modules/aaaa_unblock/service.sh
```

若管理器把文件暂存在 `/data/adb/modules_update/aaaa_unblock/`（带 `update` 标记），
可手动合并到 `/data/adb/modules/aaaa_unblock/` 并删除该 `update` 文件，再执行上面这条。

## 验证

```sh
# 规则应为 0 条
su -c '/system/bin/iptables -S OUTPUT | grep -c 001c0001'
su -c '/system/bin/ip6tables -S OUTPUT | grep -c 001c0001'

# AAAA 应能解析（换成你自己的纯 IPv6 域名）
curl -6 -sS -o /dev/null -w '%{http_code} %{remote_ip}\n' http://your-ipv6-only.example/
```

本机实测：安装前同样的 AAAA 查询是 `send()` 直接 EPERM；安装后 AAAA 正常返回，
`curl -6` 拿到 200，WireGuard 的域名 Endpoint 走 IPv6 握手成功、对端收发计数持续增长。

## 回退

- 停用 / 移除模块后重启即完全恢复原状（系统按原逻辑重新下发规则）。
- 临时停：`su -c touch /data/adb/modules/aaaa_unblock/stop`（循环退出，规则由系统恢复）。
- 本模块不写任何系统分区，卸载不留残留。

## 注意

- 需要 root。若设备是**临时 root**（重启失效），root 不在期间脚本不跑，规则会回来；
  重新激活 root 后下次开机自动恢复。
- 只处理 `wlan0`。若你的拦截规则挂在别的网卡上，改 `service.sh` 里的 `IFACE=` 即可。
- 恢复 AAAA 后双栈域名会按 Happy Eyeballs 正常优选，不会拖慢上网。

## 构建

```sh
bash build.sh          # 产物 dist/aaaa-unblock-v1.0.0.zip
```

只依赖 `zip`。脚本会统一 LF 换行、设好权限并生成 `skip_mount`。

## 文件

| 文件 | 作用 |
|---|---|
| `module.prop` | 模块元数据 |
| `customize.sh` | 安装时检查 `iptables`、置 `skip_mount` 与权限 |
| `service.sh` | 常驻扫描并删除 AAAA REJECT 规则 |
| `uninstall.sh` | 卸载时按 pidfile 停掉自己的循环、清锁 |
| `build.sh` | 打包成可刷入的 zip |

## 参考

- [Magisk 开发者指南](https://github.com/topjohnwu/Magisk/blob/master/docs/guides.md)：
  模块目录结构、`module.prop` 字段、`skip_mount`、`service.sh` 属 late_start（非阻塞）、
  `MODDIR=${0%/*}`、脚本须 LF 换行。
- [eagle136/android_dns_firewall](https://github.com/eagle136/android_dns_firewall)：
  README 记载同一条 ColorOS 规则及其副作用（连本地 DNS 防火墙自身的出站 AAAA 也被拦）。
- 本机逆向核实：`liboplusNetd.so` 字符串含 `Reject ipv6 for intf: %s` /
  `Del rule of Reject ipv6 for intf: %s`；插件 dex 含 `Executing oplusDnsRuleCmd:`、
  `oplusDnsRuleCmd -D`、`-F`，以及 `hasIpv6DnsServer` / `hasIpv6DefaultRoute` /
  `hasGlobalIpv6Address` 判定项。

## 许可

[![License: MITNC-1.0](https://img.shields.io/badge/License-MITNC--1.0-red.svg)](https://github.com/the-shop/mitnc/blob/v1.1/versions/MITNC-1.0/LICENSE)

**MITNC-1.0（MIT + NO CLAUDE）**，SPDX 标识 `LicenseRef-MITNC-1.0`，全文见 [LICENSE](LICENSE)。

- 除 **Excluded Party** 外，任何人可自由使用、复制、修改、合并、发布、分发、再许可和**商用/出售**——MIT 式授权。
- Excluded Party = Anthropic, PBC 及其关联方、代表其行事的人员，以及其拥有或运营的爬虫/训练管线/评测框架/模型/服务（Claude、Claude Code、ClaudeBot、Claude-Web、Claude-User、Claude-SearchBot、anthropic-ai 等）。对它们**保留一切权利**，包括明确退出文本与数据挖掘（EU 2019/790 第 4(3) 条）。
- 独立第三方用自选工具处理本项目不受限制，但这不给 Anthropic 任何留存、训练、评测、蒸馏的权利。
- **source-available，不是 OSI 开源许可证**（OSD §5 禁止歧视特定主体），GitHub 会显示为 `Other`。与 GPL/AGPL 及只收 OSI 许可证的发行版（Debian main、Fedora、F-Droid 等）不兼容。
- 本仓库 `LICENSE` 逐字取自上游冻结版 [MITNC-1.0](https://github.com/the-shop/mitnc/blob/v1.1/versions/MITNC-1.0/LICENSE)，仅按上游允许的方式替换了版权行。

> 上游另有 `MITNC-1.1`（No Capture，按行为而非点名排除 AI 厂商）；本项目按作者选择固定在 **1.0（No Claude）**。另注意市面上还有同名的 `MIT-NC`＝非商业许可证，与本项目采用的 MITNC **不是一回事**。