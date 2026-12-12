#!/usr/bin/env bash
#
# pkg-install.sh — 在 chroot 内按分组安装 packages.txt 的包
# 由 0300-chroot-config.sh 拷入 $LFS 并执行；packages.txt 已由外层展开 $ARCH。
#
set -euo pipefail

LIST="${1:-/packages.txt}"
[ -f "$LIST" ] || { echo "缺少包清单: $LIST"; exit 1; }

cur=""
pkgs=()
flush() {
  [ "${#pkgs[@]}" -gt 0 ] || return 0
  printf '\n--- 安装分组: %s ---\n' "$cur"
  apt-get install -y --no-install-recommends "${pkgs[@]}"
  pkgs=()
}

while IFS= read -r line || [ -n "$line" ]; do
  line="${line%$'\r'}"
  [ -z "$line" ] && continue
  case "$line" in
    \#*)
      flush
      cur="${line#\#}"
      cur="${cur// /}"
      ;;
    *)
      pkgs+=("$line")
      ;;
  esac
done < "$LIST"
flush

echo "分组安装完成: $(wc -l < "$LIST" | tr -d ' ') 行清单"
