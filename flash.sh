#!/bin/bash -eu
# Writes an image to an SD card (macOS). Usage: ./flash.sh [image]
# Offers only external or removable physical disks. The built-in SD reader is
# "Internal" but "Removable"; the system SSD is "Internal" and "Fixed".

cd "$(dirname "$0")"
IMG=${1:-$(ls -t deploy/*.img 2>/dev/null | head -n1)}
[ -f "${IMG}" ] || { echo "Image not found: '${IMG}'" >&2; exit 1; }
IMG_SIZE=$(stat -f %z "${IMG}")

info() { diskutil info -plist "$1" | plutil -extract "$2" raw -o - -; }

CANDIDATES=""
for d in $(diskutil list -plist physical | plutil -extract WholeDisks json -o - - | tr -d '[]"' | tr , ' '); do
	if [ "$(info "$d" Internal)" = false ] || [ "$(info "$d" RemovableMedia)" = true ]; then
		CANDIDATES="${CANDIDATES} $d"
	fi
done
[ -n "${CANDIDATES}" ] || { echo "No external or removable disk found." >&2; exit 1; }

echo "Image: ${IMG} ($((IMG_SIZE / 1000000)) MB)"
echo
for d in ${CANDIDATES}; do
	echo "== $d: $(info "$d" MediaName), $(($(info "$d" TotalSize) / 1000000000)) GB"
	diskutil list "$d"
done

read -r -p "Type the disk name to write to (e.g.${CANDIDATES%% [!d]*}), or Enter to cancel: " DISK
case " ${CANDIDATES} " in
	*" ${DISK:-none} "*) ;;
	*) echo "Cancelled."; exit 1 ;;
esac
[ "$(info "${DISK}" TotalSize)" -ge "${IMG_SIZE}" ] || { echo "${DISK} is too small." >&2; exit 1; }

# Disk ID, boot and root partitions, and the start of /data must be the same
layout() {
	local h
	h=$(xxd -p | tr -d '\n')
	echo "${h:880:8} ${h:908:16} ${h:940:16} ${h:972:8}"
}

# MBR entry 3, start sector (little-endian)
h=$(dd if="${IMG}" bs=1 skip=486 count=4 2>/dev/null | xxd -p)
DATA_START=$((16#${h:6:2}${h:4:2}${h:2:2}${h:0:2}))

MODE=full
if [ "${DATA_START}" -gt 0 ]; then
	CARD=$(sudo dd if="/dev/r${DISK}" bs=512 count=1 2>/dev/null | layout)
	if [ "${CARD}" = "$(head -c 512 "${IMG}" | layout)" ]; then
		echo "${DISK} has the same partition layout as the image."
		read -r -p "[s]ystem only (keeps /data), [f]ull (erases /data), or Enter to cancel: " answer
		case "${answer}" in
			s) MODE=system ;;
			f) ;;
			*) echo "Cancelled."; exit 1 ;;
		esac
	fi
fi
if [ "${MODE}" = full ]; then
	read -r -p "ALL DATA on ${DISK} will be erased. Type 'yes' to continue: " answer
	[ "${answer}" = yes ] || { echo "Cancelled."; exit 1; }
fi

diskutil unmountDisk "${DISK}"
if [ "${MODE}" = system ]; then
	# from 4 MiB (start of boot) to the start of /data; the partition table stays
	sudo dd if="${IMG}" of="/dev/r${DISK}" bs=4m skip=1 seek=1 count=$((DATA_START / 8192 - 1)) status=progress
else
	sudo dd if="${IMG}" of="/dev/r${DISK}" bs=4m status=progress
fi
sync
diskutil eject "${DISK}"
echo "Done. Remove the card."
