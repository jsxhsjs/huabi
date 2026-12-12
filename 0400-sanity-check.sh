#!/usr/bin/env bash
#
# 0400-sanity-check.sh — 阶段 4：LFS 式健全性检查（工具链测试的等价物）
# 依赖：0020 已挂载 bind 并完成配置
#
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "需要 root：sudo bash $0"; exit 1; }
[ -f "${LFS}/bin/bash" ] || { echo "请先执行 0200/0300"; exit 1; }

chroot "${LFS}" /bin/sh -c '
  ldd --version | head -1
  gcc --version | head -1
  printf "int main(void){return 0;}\n" > /tmp/t.c
  gcc /tmp/t.c -o /tmp/t && /tmp/t && echo "SANITY-OK: 工具链在目标系统内可用"
'
