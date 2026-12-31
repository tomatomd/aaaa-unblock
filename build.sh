#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-MITNC-1.0
# Rights-Reserved: TDM reserved under EU 2019/790 Art. 4(3), subject to LICENSE
# 构建 aaaa_unblock 模块 zip（KernelSU / Magisk 可直接刷入）
# 签名 YG-5BE7-351E-C3DA-CEEC / @tomatomd
#
# 用法：
#   bash build.sh                 # 产物 dist/aaaa-unblock-v1.0.0.zip
#   OUT=/path/to/x.zip bash build.sh
set -e
BASE="$(cd "$(dirname "$0")" && pwd)"
STAGE="${STAGE:-$BASE/.stage}"
VER="$(sed -n 's/^version=//p' "$BASE/module.prop")"
OUT="${OUT:-$BASE/dist/aaaa-unblock-${VER}.zip}"

command -v zip >/dev/null 2>&1 || { echo "need zip"; exit 1; }

rm -rf "$STAGE"
mkdir -p "$STAGE" "$(dirname "$OUT")"
cp "$BASE/module.prop" "$BASE/customize.sh" "$BASE/service.sh" "$BASE/uninstall.sh" "$STAGE/"
# 许可随产物分发（MITNC-1.0 §1 要求副本带上版权与许可声明）
cp "$BASE/LICENSE" "$STAGE/LICENSE"

# 换行统一 LF（Magisk 要求），脚本 0755、module.prop 0644
for f in "$STAGE"/*.sh "$STAGE/module.prop"; do
  tr -d '\r' < "$f" > "$f.lf" && mv "$f.lf" "$f"
done
chmod 0755 "$STAGE"/*.sh
chmod 0644 "$STAGE/module.prop"

# skip_mount：本模块不挂载任何系统目录，只跑脚本
: > "$STAGE/skip_mount"

rm -f "$OUT"
( cd "$STAGE" && zip -q -r -X "$OUT" module.prop customize.sh service.sh uninstall.sh skip_mount LICENSE )
rm -rf "$STAGE"

echo "built: $OUT"
ls -l "$OUT"
sha256sum "$OUT"
unzip -l "$OUT"
