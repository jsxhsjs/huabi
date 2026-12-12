#!/usr/bin/env bash
#
# 0300-chroot-config.sh — 阶段 3：chroot 内配置（LFS ch.8）
# 可重跑：bind 挂载用 mountpoint 守卫；用户创建用 getent 守卫；grub-install 失败仅警告。
# 依赖环境变量：SUITE MIRROR HOSTNAME TIMEZONE USER_NAME LFS
# 注意：本脚本挂载 bind 之后不卸载 —— 后续阶段（0400/0500/0600）依赖。
#
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "需要 root：sudo bash $0"; exit 1; }
[ -f "${LFS}/bin/bash" ] || { echo "请先执行 0200-debootstrap"; exit 1; }

# bind 挂载（幂等：已挂载则跳过）
mountpoint -q "${LFS}/dev"  || mount --bind /dev  "${LFS}/dev"
mountpoint -q "${LFS}/proc" || mount --bind /proc "${LFS}/proc"
mountpoint -q "${LFS}/sys"  || mount --bind /sys  "${LFS}/sys"
mountpoint -q "${LFS}/run"  || mount --bind /run  "${LFS}/run"
cp /etc/resolv.conf "${LFS}/etc/resolv.conf"

cat > "${LFS}/root-setup.sh" <<EOF
set -e
# --- apt 源（只保留目标套件，防止套件混杂） ---
cat > /etc/apt/sources.list <<SRCEOF
deb $MIRROR $SUITE main contrib non-free-firmware
SRCEOF
apt-get update -y

# --- 主机名 / hosts / 时区 ---
echo $HOSTNAME > /etc/hostname
printf '127.0.1.1\t%s\n' "\$(hostname)" >> /etc/hosts
ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime
echo "$TIMEZONE" > /etc/timezone

# --- 根密码（随机生成，只显示一次） ---
ROOTPW="\$(head -c 18 /dev/urandom | base64)"
chpasswd <<PWEOF
root:$ROOTPW
PWEOF
echo "!!! 临时 root 密码: $ROOTPW （安装到硬盘后请立即修改）"

# --- 用户（重跑时若已存在则跳过） ---
getent passwd $USER_NAME >/dev/null || adduser --disabled-password --gecos "" $USER_NAME
usermod -aG sudo $USER_NAME

# --- 核心包（LFS 'Essential' 清单的包版） ---
apt-get install -y --no-install-recommends \\
  man man-db less sudo vim rsync openssh-server kmod initramfs-tools adduser

# --- 内核（包版；custom 请按 LFS ch.9 手工编译） ---
apt-get install -y --no-install-recommends linux-image-$ARCH

# --- live-boot：让 ISO 能以内存中的 squashfs 根启动 ---
apt-get install -y --no-install-recommends live-boot
update-initramfs -u -k all

# --- 打包 ISO 所需的引导工具 ---
apt-get install -y --no-install-recommends grub-mkrescue

# --- 引导说明：ISO 引导由 0500 的 grub-mkrescue 生成；
#     硬盘 GRUB 由 install.sh 安装时写入目标盘（勿在宿主机上 grub-install！） ---
grub-mkconfig -o /boot/grub/grub.cfg

# --- 收尾：清缓存、删构建残留 ---
apt-get clean
rm -f /root-setup.sh /etc/resolv.conf
EOF

chroot "${LFS}" /bin/bash /root-setup.sh

# --- 步骤自检（任一失败则本步骤判 FAIL，main.sh 可据此断点续跑） ---
echo "--- 0300 自检 ---"
ok=1
grep -q "${HOSTNAME}" "${LFS}/etc/hostname" \
  || { echo "自检失败: hostname 未设置"; ok=0; }
chroot "${LFS}" getent passwd "${USER_NAME}" >/dev/null 2>&1 \
  || { echo "自检失败: 用户 ${USER_NAME} 不存在"; ok=0; }
ls "${LFS}/boot"/vmlinuz-*-"${ARCH}" >/dev/null 2>&1 \
  || { echo "自检失败: 内核未安装"; ok=0; }
[ "$ok" -eq 1 ] || exit 1
echo "自检通过"
