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

# Legacy camera stack: raspivid needs start_x, and must not have libcamera/KMS.
# gpu_mem is the knob if the camera reports out of resources.
sed -i -E '/^(camera_auto_detect|display_auto_detect|dtoverlay=vc4-kms-v3d|max_framebuffers)/d' "${ROOTFS_DIR}/boot/config.txt"
printf 'start_x=1\ngpu_mem=128\n' >> "${ROOTFS_DIR}/boot/config.txt"

# Read-only root (see export-image/04-readonly): nothing but /data writes to the card
install -v -d				"${ROOTFS_DIR}/etc/systemd/journald.conf.d"
printf '[Journal]\nStorage=volatile\nRuntimeMaxUse=16M\n' > "${ROOTFS_DIR}/etc/systemd/journald.conf.d/volatile.conf"

sed -i '/[[:space:]]\/boot[[:space:]]/s/defaults/defaults,ro/' "${ROOTFS_DIR}/etc/fstab"

# Host keys are made now: a read-only root cannot keep keys made at boot
on_chroot << EOC
ssh-keygen -A
systemctl disable regenerate_ssh_host_keys
systemctl disable dphys-swapfile apt-daily.timer apt-daily-upgrade.timer man-db.timer
if systemctl list-unit-files rsyslog.service | grep -q rsyslog; then systemctl disable rsyslog; fi
EOC
