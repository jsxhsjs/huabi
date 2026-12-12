#!/usr/bin/env bash
#
# 0200-debootstrap.sh — 阶段 2：bootstrap 基础系统（LFS ch.6–7 工具链编译的替代）
# 断点续跑：以 $LFS/.debootstrap-ok 标记判断是否已完成；
#           有残留但无标记 → 视为上次失败，清理后重新 bootstrap。
# 依赖环境变量：SUITE MIRROR ARCH LFS
#
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "需要 root：sudo bash $0"; exit 1; }

MARKER="${LFS}/.debootstrap-ok"

if [ -f "$MARKER" ]; then
  echo "基础系统已完成（标记存在），跳过 debootstrap"
  exit 0
fi

if [ -f "${LFS}/bin/sh" ]; then
  echo "$LFS 有残留但未完成 —— 视为上次失败，清理后重新 bootstrap"
  find "$LFS" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
fi

debootstrap --arch="${ARCH}" --variant=minbase "${SUITE}" "${LFS}" "${MIRROR}"
touch "$MARKER"
echo "基础系统就绪（套件: ${SUITE}）"
