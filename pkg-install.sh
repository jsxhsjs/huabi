#!/usr/bin/env bash
#
# pkg-install.sh — 在 chroot 内按分组安装 packages.txt 的包
# 由 0300-chroot-config.sh 拷入 $LFS 并执行；packages.txt 已由外层展开 $ARCH。
# 分组名带 "(recommends)" 的组安装推荐依赖（桌面组用）；其余组 --no-install-recommends。
# 行内注释（# 之后的内容）会被剥掉；仅行首 # 开头的是分组名。
#
set -euo pipefail

LIST="${1:-/packages.txt}"
[ -f "$LIST" ] || { echo "缺少包清单: $LIST"; exit 1; }

cur=""
recs=0
pkgs=()
flush() {
  [ "${#pkgs[@]}" -gt 0 ] || return 0
  printf '\n--- 安装分组: %s ---\n' "$cur"
  if [ "$recs" -eq 1 ]; then
    echo "    （含推荐依赖）"
    apt-get install -y "${pkgs[@]}"
  else
    apt-get install -y --no-install-recommends "${pkgs[@]}"
  fi
  pkgs=()
}

while IFS= read -r line || [ -n "$line" ]; do
  line="${line%$'\r'}"
  [ -z "$line" ] && continue
  case "$line" in
    \#*)
      flush
      cur="${line#\#}"           # 去掉行首 #
      cur="${cur%%#*}"            # 去掉行内注释
      cur="${cur//[[:space:]]/}"  # 压掉所有空白
      recs=0
      case "$cur" in
        *recommends*) recs=1 ;;
      esac
      ;;
    *)
      line="${line%%#*}"         # 去掉行内注释
      line="${line//[[:space:]]/}" # 压掉所有空白
      [ -z "$line" ] && continue
      pkgs+=("$line")
      ;;
  esac
done < "$LIST"
flush

echo "分组安装完成: $(wc -l < "$LIST" | tr -d ' ') 行清单"
