#!/usr/bin/env bash
#
# 0600-manifest.sh — 阶段 6：生成清单并卸载（对应 LFS ch.11 + 包管理章节）
# 可重跑：卸载操作全部容错；清单重新生成。
# 依赖：0300 已挂载 bind（若未挂载，卸载静默跳过）
#
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "需要 root：sudo bash $0"; exit 1; }
[ -f "${LFS}/bin/bash" ] || { echo "请先执行 0200/0300"; exit 1; }

# 清单：这就是你的 "LFS 书" —— 记录系统里每个包
chroot "${LFS}" dpkg-query -W --showformat='${Package} ${Version}\n' \
  > "${HERE}/output/installed-packages.txt"

# --- 步骤自检 ---
MANIFEST_LINES="$(wc -l < "${HERE}/output/installed-packages.txt")"
if [ "$MANIFEST_LINES" -lt 10 ]; then
  echo "自检失败: 清单行数异常（${MANIFEST_LINES}）"
  exit 1
fi
echo "清单已保存: ${HERE}/output/installed-packages.txt（${MANIFEST_LINES} 个包）"

# 卸载 bind 挂载与目标根（LFS ch.11 收尾；容错，允许本步骤单独重跑）
umount "${LFS}"/{dev,proc,sys,run} 2>/dev/null || true
umount "${LFS}" 2>/dev/null || true
echo "已卸载 ${LFS}"
