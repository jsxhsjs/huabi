#!/usr/bin/env bash
#
# 0450-install-chrome.sh — 阶段 4.5：安装 Google Chrome（国内镜像加速）
#
# dl.google.com 在大陆不可达 → 改为从国内镜像池直接下载官方 deb：
#   主源: 清华 TUNA (Armbian 池，持续同步官方 deb)
#   备源: Debian 中文社区仓库
# 在 chroot 内执行（0300 的 bind 挂载仍生效），装完的 Chrome 会被 0500 打进 ISO。
# 可用环境变量：CHROME=0 跳过；CHROME_MIRRORS（逗号分隔的自定义镜像池目录 URL）
#
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "需要 root：sudo bash $0"; exit 1; }
[ -f "${LFS}/bin/bash" ] || { echo "请先执行 0200/0300"; exit 1; }

[ "${CHROME:-1}" = "0" ] && { echo "CHROME=0，跳过 Chrome 安装"; exit 0; }

MIRRORS="${CHROME_MIRRORS:-https://mirrors.tuna.tsinghua.edu.cn/armbian/pool/bookworm-desktop/g/google-chrome-stable/,https://sim.debiancn.org/pool/main/g/google-chrome-stable/}"
if [ "${ARCH:-amd64}" != "amd64" ]; then
  echo "非 amd64 架构：镜像池只有 amd64 deb，跳过（改用 chromium: apt-get install -y chromium）"
  exit 0
fi

# 在 chroot 内执行（用 wget —— minbase 必含；apt/dpkg 走 chroot 环境）
chroot "${LFS}" /bin/bash -s <<'CHROME_EOF' "${MIRRORS}"
set -euo pipefail
mirrors="$1"
deb=""
for m in ${mirrors//,/ }; do
  echo "尝试镜像: $m"
  deb="$(wget -qO- --timeout=20 "$m" 2>/dev/null \
    | grep -oE 'google-chrome-stable_[0-9.]+-1_amd64\.deb' | sort -u | tail -1)" || deb=""
  [ -n "$deb" ] && { echo "最新版本: $deb"; break; }
done
[ -n "$deb" ] || { echo "所有镜像都取不到 deb 列表"; exit 1; }

# 找到能下载该 deb 的镜像
url=""
for m in ${mirrors//,/ }; do
  if wget -q --spider --timeout=15 "${m}${deb}" 2>/dev/null; then url="$m"; break; fi
done
[ -n "$url" ] || { echo "deb 在所有镜像都不存在: $deb"; exit 1; }

echo "下载: ${url}${deb}"
wget -q --timeout=300 -O "/tmp/${deb}" "${url}${deb}"
dpkg -i "/tmp/${deb}"
apt-get install -f -y          # 补齐依赖（走 chroot 里 0300 配好的 Debian 源）
rm -f "/tmp/${deb}"

# 自检
dpkg -s google-chrome-stable 2>/dev/null | grep -q 'Status: install ok installed' \
  || { echo "自检失败: google-chrome-stable 未安装成功"; exit 1; }
echo "Chrome 安装完成"
CHROME_EOF
