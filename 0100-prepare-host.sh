#!/usr/bin/env bash
#
# 0100-prepare-host.sh — 阶段 1：主机准备（LFS ch.1–5 类比）
# 依赖环境变量：USER_NAME LFS HERE（均由 main.sh export）
#
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "需要 root：sudo bash $0"; exit 1; }

for t in debootstrap mksquashfs; do
  command -v "$t" >/dev/null || { echo "缺少工具：$t（apt install debootstrap squashfs-tools）"; exit 1; }
done

# 非 root 构建用户（LFS 习惯）
if ! id "${USER_NAME}" >/dev/null 2>&1; then
  adduser --disabled-password --gecos "" "${USER_NAME}"
  usermod -aG sudo "${USER_NAME}"
  echo "已创建构建用户: ${USER_NAME}"
fi

mkdir -p "${LFS}" "${HERE}/output"
echo "目标根目录: ${LFS}"
