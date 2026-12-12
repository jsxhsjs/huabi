#!/usr/bin/env bash
#
# pkg-install.sh — 在 chroot 内按分组安装 packages.txt 的包
# 由 0300-chroot-config.sh 拷入 $LFS 并执行；packages.txt 已由外层展开 $ARCH。
# 行内注释（# 之后的内容）会被剥掉；仅行首 # 开头的是分组名。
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
      cur="${line#\#}"          # 去掉行首 #
      cur="${cur%%#*}"           # 去掉行内注释
      cur="${cur//[[:space:]]/}" # 压掉所有空白
      ;;
    *)
      line="${line%%#*}"        # 去掉行内注释
      line="${line//[[:space:]]/}" # 压掉所有空白（包名不含空白）
      [ -z "$line" ] && continue
      pkgs+=("$line")
      ;;
  esac
done < "$LIST"
flush

echo "分组安装完成: $(wc -l < "$LIST" | tr -d ' ') 行清单"
