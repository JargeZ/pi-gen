#!/bin/bash -e

if [ ! -f files/sentry-picam ]; then
	echo "files/sentry-picam not found. Run 'task app' first." >&2
	exit 1
fi

# The application and its recordings live on the data partition (/data)
install -v -d -o 1000 -g 1000		"${ROOTFS_DIR}/data" "${ROOTFS_DIR}/data/sentry-picam"
install -v -m 755 -o 1000 -g 1000 files/sentry-picam "${ROOTFS_DIR}/data/sentry-picam/"

install -v -m 755 files/expand-data	"${ROOTFS_DIR}/usr/local/sbin/"
install -v -m 644 files/expand-data.service files/sentry-picam.service "${ROOTFS_DIR}/etc/systemd/system/"
sed -i "s/FIRST_USER_NAME/${FIRST_USER_NAME}/" "${ROOTFS_DIR}/etc/systemd/system/sentry-picam.service"

# /data partition, created in export-image
if ! grep -q DATADEV "${ROOTFS_DIR}/etc/fstab"; then
	echo "DATADEV  /data           ext4    defaults,noatime,nofail 0 2" >> "${ROOTFS_DIR}/etc/fstab"
fi

on_chroot << EOC
systemctl disable resize2fs_once
systemctl enable expand-data sentry-picam
EOC
