#!/bin/bash
# Partition and format an EMPTY second disk for LFS. Usage: ./01-disk.sh /dev/sdb
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_root

disk=${1:-}
[ -b "$disk" ] || { lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS; die "usage: $0 /dev/sdX (the empty disk)"; }
[ "$(lsblk -dno TYPE "$disk")" = disk ] || die "$disk is not a whole disk"
[ "$(lsblk -no NAME "$disk" | wc -l)" -eq 1 ] || die "$disk already has partitions; refusing"
[ -z "$(wipefs -n "$disk")" ] || die "$disk already contains data; refusing"

lsblk -o NAME,SIZE,MODEL "$disk"
read -rp "Format $disk for LFS? Type $disk to confirm: " answer
[ "$answer" = "$disk" ] || die "cancelled"

# MBR with one bootable partition: works on the old BIOS machines we target.
printf 'label: dos\n,,L,*\n' | sfdisk "$disk"
udevadm settle
part=$(lsblk -lnpo NAME "$disk" | sed -n 2p)
mkfs.ext4 -L "$LFS_LABEL" "$part"
udevadm settle
mount_lfs
chown root:root "$LFS"; chmod 755 "$LFS"
echo "$part is formatted and mounted on $LFS."
