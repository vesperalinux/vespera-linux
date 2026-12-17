#!/bin/bash
# Make a bootable disk image of Vespera Linux (book 10.4, adapted).
# Copies the built system into a new image file, strips debugging data from
# the programs, and installs GRUB. The build disk itself is not changed.
# Run as root on the host:  ./12-image.sh [output file]
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_root
mount_lfs

img=${1:-/root/$DISTRO_ID-$ARCH_NAME.img}
mnt=/mnt/$DISTRO_ID-image
[ -e "$LFS/boot/vmlinuz" ] || die "no kernel yet; run ./06-chroot.sh 11-kernel.sh first"

loop=
cleanup() {
    if mountpoint -q "$mnt"; then umount "$mnt"; fi
    if [ -n "$loop" ]; then losetup -d "$loop"; fi
}
trap cleanup EXIT

rm -f "$img"
truncate -s "$IMAGE_SIZE" "$img"
printf 'label: dos\n,,L,*\n' | sfdisk -q "$img"
loop=$(losetup -Pf --show "$img")
udevadm settle
mkfs.ext4 -q -L "$IMAGE_LABEL" "${loop}p1"
mkdir -p "$mnt"
mount "${loop}p1" "$mnt"

echo "Copying the system..."
tar -C "$LFS" --exclude=./sources --exclude=./build --exclude=./logs \
    --exclude=./root/vespera-build --exclude=./lost+found -cpf - . |
    tar -C "$mnt" -xpf -

echo "Stripping debugging data..."
find "$mnt"/usr/{bin,sbin,libexec} -type f -exec strip --strip-all {} + 2>/dev/null || true
find "$mnt"/usr/lib -path "$mnt/usr/lib/palemoon" -prune -o -type f -name '*.so*' -exec strip --strip-unneeded {} + 2>/dev/null || true
find "$mnt"/usr/lib -type f -name '*.a' -exec strip --strip-debug {} + 2>/dev/null || true
find "$mnt"/usr/lib/modules -type f -name '*.ko' -exec strip --strip-debug {} + 2>/dev/null || true

echo "Installing GRUB..."
partuuid=$(blkid -s PARTUUID -o value "${loop}p1")
rel=$(readlink "$mnt/boot/vmlinuz"); rel=${rel#vmlinuz-}
# Debian's grub-install, with Vespera's own GRUB modules.
grub-install --target=i386-pc --directory="$mnt/usr/lib/grub/i386-pc" \
             --boot-directory="$mnt/boot" "$loop"
cat > "$mnt/boot/grub/grub.cfg" << EOF
# Begin /boot/grub/grub.cfg
set default=0
set timeout=5

insmod part_msdos
insmod ext2
search --no-floppy --label $IMAGE_LABEL --set=root
EOF

# Menu text for a kernel release name.
describe() {
    case $1 in
        5.*-lite) echo "Linux ${1%%-*} (older and low-end PCs)" ;;
        *-lite)   echo "Linux ${1%%-*} (newer PCs)" ;;
        *)        echo "Linux ${1%%-*} (safe mode: all drivers built in)" ;;
    esac
}
add_entry() {
    cat >> "$mnt/boot/grub/grub.cfg" << EOF

menuentry "$DISTRO_NAME $DISTRO_VERSION - $(describe "$1")" {
        linux   /boot/vmlinuz-$1 root=PARTUUID=$partuuid ro quiet net.ifnames=0
}
EOF
}
# Default kernel first, then the other low-RAM kernels, then any safe kernel.
add_entry "$rel"
for pass in lite safe; do
    for k in "$mnt"/boot/vmlinuz-*; do
        other=${k##*/vmlinuz-}
        [ "$other" = "$rel" ] && continue
        case $other in *-lite) [ $pass = lite ] || continue ;; *) [ $pass = safe ] || continue ;; esac
        add_entry "$other"
    done
done

df -h "$mnt" | tail -n 1
echo "Image ready: $img"
