#!/usr/bin/env bash
#
# 0500-pack-iso.sh — 阶段 5：mksquashfs 压缩 + grub-mkrescue 打包 ISO
# 依赖：0020 已挂载 bind；HERE（main.sh export，用于取 install.sh）
#
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "需要 root：sudo bash $0"; exit 1; }
[ -f "${LFS}/bin/bash" ] || { echo "请先执行 0200/0300"; exit 1; }

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

# 5.1 压缩文件系统（xz；排除伪文件系统与 ISO 暂存目录，避免递归）
mksquashfs "${LFS}" "${STAGE}/live/filesystem.squashfs" \
  -comp xz -no-progress \
  -e dev -e proc -e sys -e run -e tmp/iso -e tmp/debian-lfs.iso \
  -e .debootstrap-ok

# 5.2 组装 ISO 暂存目录（chroot 内，供 grub-mkrescue 使用）
mkdir -p "${LFS}/tmp/iso/live" "${LFS}/tmp/iso/boot/grub"
cp "${STAGE}/live/filesystem.squashfs" "${LFS}/tmp/iso/live/"
KVER="$(ls -1 "${LFS}/boot" | grep -E '^vmlinuz-.*-'"${ARCH}"'$' | head -1 || ls -1 "${LFS}/lib/modules" | head -1)"
cp "${LFS}/boot/vmlinuz-${KVER}" "${LFS}/tmp/iso/live/vmlinuz"
cp "${LFS}/boot/initrd.img-${KVER}" "${LFS}/tmp/iso/live/initrd.img"
cp "${HERE}/install.sh" "${LFS}/tmp/iso/install.sh"
cat > "${LFS}/tmp/iso/boot/grub/grub.cfg" <<'EOF'
set timeout=5
menuentry "Debian-LFS (live)" {
  linux /live/vmlinuz boot=live quiet
  initrd /live/initrd.img
}
EOF

# 5.3 打包成可引导 ISO（isohybrid：U 盘/光驱/硬盘均可引导）
chroot "${LFS}" grub-mkrescue -o /tmp/debian-lfs.iso /tmp/iso
cp "${LFS}/tmp/debian-lfs.iso" "${HERE}/output/${ISO_NAME}"
rm -rf "${LFS}/tmp/iso"

# --- 步骤自检 ---
ISO_SIZE="$(stat -c%s "${HERE}/output/${ISO_NAME}" || echo 0)"
if [ "$ISO_SIZE" -lt 1048576 ]; then
  echo "自检失败: ISO 过小（${ISO_SIZE} 字节），疑似打包失败"
  exit 1
fi
ls -lh "${HERE}/output/${ISO_NAME}"
echo "自检通过。ISO 打包完成: ${HERE}/output/${ISO_NAME}"
