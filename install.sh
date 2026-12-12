#!/bin/sh
# install.sh — 在 live 会话里把系统安装到目标盘
# 用法（live ISO 引导后）：sh /cdrom/install.sh
# 可选环境变量：DISK（默认 /dev/vda）
#
set -e

DISK="${DISK:-/dev/vda}"
TGT="/mnt/target"

[ -b "$DISK" ] || { echo "磁盘不存在: $DISK"; exit 1; }

echo "警告：将清空并格式化 $DISK 上的所有分区！"
read -r -p "继续？(yes/N) " ans
[ "$ans" = "yes" ] || { echo "已取消"; exit 1; }

# --- 分区（MBR，单根分区；要 UEFI 请自行加 ESP 分区） ---
sfdisk --wipe always "$DISK" <<EOF
label: dos
,,
EOF
MKDEV="${DISK}1"

# --- 格式化并挂载 ---
mkfs.ext4 -q -L lfsroot "$MKDEV"
mkdir -p "$TGT"
mount "$MKDEV" "$TGT"

# --- 解压 squashfs 到目标盘 ---
echo "解压 squashfs（约需一分钟）..."
unsquashfs -d "$TGT" -f /cdrom/live/filesystem.squashfs

# --- fstab（按 UUID） ---
UUID=$(blkid -s UUID -o value "$MKDEV")
printf 'UUID=%s\t/\text4\tdefaults\t0\t1\n' "$UUID" > "$TGT/etc/fstab"

# --- 内核版本 ---
KVER=$(ls -1 "$TGT/lib/modules" | head -1)

# --- GRUB（LFS 风格：手写 grub.cfg） ---
mkdir -p "$TGT/boot/grub"
cat > "$TGT/boot/grub/grub.cfg" <<EOF
set timeout=5
set root=(hd0,msdos1)
menuentry "Debian-LFS" {
  linux /boot/vmlinuz-$KVER root=UUID=$UUID ro
  initrd /boot/initrd.img-$KVER
}
EOF
grub-install --root-directory="$TGT" --target=i386-pc "$DISK"

umount "$TGT"
echo
echo "安装完成。重启后从硬盘引导即可。"
echo "首次登录用构建时生成的 root 密码（构建日志里），请立即修改。"
