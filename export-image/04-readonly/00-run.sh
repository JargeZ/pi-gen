#!/bin/bash -e
# Read-only root. Runs after the dist-upgrade so that the initramfs matches the final kernel.

[ -d "${ROOTFS_DIR}/data" ] || exit 0

install -v -m 755 files/overlay "${ROOTFS_DIR}/etc/initramfs-tools/scripts/overlay"
echo overlay >> "${ROOTFS_DIR}/etc/initramfs-tools/modules"

# Pi Zero 2 W boots kernel7 (*-v7+)
KERN=$(basename "$(ls -d "${ROOTFS_DIR}"/lib/modules/*-v7+ | sort -V | tail -n1)")
on_chroot << EOC
mkinitramfs -o /boot/initrd-overlay.img "${KERN}"
EOC
echo "initramfs initrd-overlay.img followkernel" >> "${ROOTFS_DIR}/boot/config.txt"

# No firstboot init (it grows root over the data partition); boot through the overlay
sed -i -e 's| init=[^ ]*||' -e 's|^|boot=overlay |' "${ROOTFS_DIR}/boot/cmdline.txt"
