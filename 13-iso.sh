#!/bin/bash
# Make the Vespera Linux live/install ISO (BIOS and UEFI; CD, DVD or USB stick).
# Run as root on the host:  ./13-iso.sh [normal|dev]
#
#   normal  "Vespera Linux": no compiler, build tools, headers, static
#           libraries, documentation or Python test suite.
#           File: vespera-<version>-<x64|x86>.iso
#   dev     "Vespera Linux Dev": the full system, with compiler and tools.
#           File: vespera-dev-<version>-<x64|x86>.iso
#
# Layout of the ISO:
#   boot/vmlinuz-<release>, boot/initrd-<release>.img   one pair per kernel
#   boot/grub/                                          boot menu
#   vespera/root.sfs                                    the compressed system
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_root
mount_lfs
SCRIPTS=$PWD

variant=${1:-normal}
case $variant in
    normal) name=$DISTRO_NAME;     tag=$DISTRO_ID ;;
    dev)    name="$DISTRO_NAME Dev"; tag=$DISTRO_ID-dev ;;
    *)      die "usage: $0 [normal|dev]" ;;
esac
out=/root/$tag-$DISTRO_VERSION-$ARCH_NAME.iso
volid=$(echo "${tag}_${DISTRO_VERSION}_${ARCH_NAME}" | tr 'a-z.-' 'A-Z__')
work=/root/iso-work-$ARCH_NAME      # one per architecture, so both can be built at once
stage=$work/rootfs
iso=$work/iso

for tool in mksquashfs xorriso cpio mcopy mkfs.vfat; do
    command -v $tool >/dev/null || apt-get install -y squashfs-tools xorriso cpio mtools dosfstools
done

kernels=$(cd "$LFS/boot" && ls vmlinuz-*-lite | sed 's/^vmlinuz-//')
[ -n "$kernels" ] || die "no low-RAM kernels in $LFS/boot; run 11-kernel.sh first"
default=$(readlink "$LFS/boot/vmlinuz"); default=${default#vmlinuz-}

rm -rf "$work"; mkdir -p "$stage" "$iso/boot/grub" "$iso/vespera"

echo "Copying the system..."
# Only the low-RAM kernels go on the ISO; the "safe" kernel stays behind.
excludes=(--exclude=./sources --exclude=./build --exclude=./logs
          --exclude=./root/vespera-build --exclude=./lost+found)
for k in "$LFS"/boot/vmlinuz-*; do
    rel=${k##*/vmlinuz-}
    case $rel in *-lite) ;; *)
        excludes+=(--exclude="./boot/vmlinuz-$rel" --exclude="./boot/config-$rel"
                   --exclude="./boot/System.map-$rel" --exclude="./usr/lib/modules/$rel") ;;
    esac
done
tar -C "$LFS" "${excludes[@]}" -cpf - . | tar -C "$stage" -xpf -

echo "Stripping debugging data..."
find "$stage"/usr/{bin,sbin,libexec} -type f -exec strip --strip-all {} + 2>/dev/null || true
# Pale Moon is left alone: its licence allows only unaltered files.
find "$stage"/usr/lib -path "$stage/usr/lib/palemoon" -prune -o -type f -name '*.so*' -exec strip --strip-unneeded {} + 2>/dev/null || true
find "$stage"/usr/lib -type f -name '*.a' -exec strip --strip-debug {} + 2>/dev/null || true
find "$stage"/usr/lib/modules -type f -name '*.ko' -exec strip --strip-debug {} + 2>/dev/null || true

# Everything only needed to build software. Libraries that programs use at
# run time (libgcc_s, libstdc++, GMP, MPFR...) stay.
remove_dev_tools() {
    local s=$stage p
    rm -rf "$s"/usr/include "$s"/usr/lib/gcc "$s"/usr/libexec/gcc "$s"/usr/lib/bfd-plugins \
           "$s"/usr/share/{doc,info,gtk-doc,aclocal,autoconf,libtool,bison,pkgconfig} \
           "$s"/usr/share/automake-* "$s"/usr/share/aclocal-* \
           "$s"/usr/lib/pkgconfig "$s"/usr/lib/cmake \
           "$s"/usr/lib/python3.*/test "$s"/usr/lib/python3.*/site-packages/mesonbuild \
           "$s"/usr/lib/python3.*/site-packages/meson-*
    find "$s"/usr/lib -name '*.a' -delete
    rm -f "$s"/usr/lib/lib{bfd,opcodes,ctf,ctf-nobfd,sframe,gprofng}[.-]*so* "$s"/usr/lib/cpp
    for p in gcc g++ c++ cc cpp gcc-ar gcc-nm gcc-ranlib gcov gcov-dump gcov-tool lto-dump \
             *-pc-linux-gnu-* \
             as ld ld.bfd ar nm objdump objcopy ranlib readelf size strings strip \
             addr2line c++filt elfedit gprof gprofng* \
             make autoconf autoheader autom4te autoreconf autoscan autoupdate ifnames \
             automake automake-* aclocal aclocal-* libtool libtoolize \
             bison yacc flex flex++ lex m4 gperf intltool-* pkgconf pkg-config \
             meson ninja; do
        rm -f "$s"/usr/bin/$p
    done
}

# Stop if any remaining program or library is missing a library it needs,
# or if a basic tool no longer runs.
check_system() {
    local broken
    broken=$(chroot "$stage" /usr/bin/bash -c '
        for f in /usr/bin/* /usr/sbin/* /usr/lib/*.so* /usr/lib/python3.*/lib-dynload/*.so; do
            [ -f "$f" ] && [ ! -L "$f" ] || continue
            [ "$(head -c4 "$f" | tail -c3)" = ELF ] || continue
            ldd "$f" 2>/dev/null | grep -q "not found" && echo "$f"
        done; true')
    [ -z "$broken" ] || { echo "$broken"; die "the programs above are missing libraries"; }
    chroot "$stage" /usr/bin/bash -c 'perl -e 1 && python3 -c "import ssl, hashlib, ctypes" &&
        vim --version >/dev/null && man --version >/dev/null && grub-install --version >/dev/null &&
        mkfs.ext4 -V 2>/dev/null && sfdisk --version >/dev/null && kmod --version >/dev/null' ||
        die "a basic tool does not run in the new system"
    echo "  all programs find their libraries; basic tools run"
}

if [ "$variant" = normal ]; then
    echo "Removing the compiler and development tools..."
    remove_dev_tools
fi
check_system
echo "  system size: $(du -sh "$stage" | cut -f1)"

echo "Preparing the live system..."
if [ "$variant" = dev ]; then
    printf 'VARIANT="Dev"\nVARIANT_ID=dev\n' >> "$stage/etc/os-release"
    sed -i "s/^PRETTY_NAME=.*/PRETTY_NAME=\"$name $DISTRO_VERSION\"/" "$stage/etc/os-release"
    printf '\n%s %s  (\\l)\nAfter you log in, the desktop starts by itself (or type startx).\n\n' "$name" "$DISTRO_VERSION" > "$stage/etc/issue"
fi
# The build number (config.sh), for the boot menus of the live and installed system.
sed -i '/^BUILD_ID=/d' "$stage/etc/os-release"
[ -z "$DISTRO_BUILD" ] || echo "BUILD_ID=$DISTRO_BUILD" >> "$stage/etc/os-release"
label=$DISTRO_VERSION${DISTRO_BUILD:+-$DISTRO_BUILD}
# Keep the installed-system versions of the files changed below, so
# vespera-install can put them back.
keep=$stage/usr/share/vespera/installed
mkdir -p "$keep"
cp "$stage"/etc/{fstab,issue,inittab,system.jwmrc} "$keep/"
cp "$stage/etc/fstab" "$stage/usr/share/vespera/fstab.installed"     # older installer name
cp "$stage/etc/issue" "$stage/usr/share/vespera/issue.installed"
# The live root is in memory, not on a disk: no root line in fstab.
sed -i '/^LABEL=/d' "$stage/etc/fstab"
# The live root (overlayfs) cannot be remounted; skip that only when the
# root is overlayfs, so an installed system behaves exactly as in the book.
sed -i 's|^\( *\)mount --options remount,rw / >/dev/null$|\1[ "$(stat -f -c %T /)" = overlayfs ] \|\| mount --options remount,rw / >/dev/null|' \
    "$stage/etc/rc.d/init.d/mountfs"
grep -q 'overlayfs' "$stage/etc/rc.d/init.d/mountfs" || die "could not adjust the mountfs boot script"
# Live user: logged in automatically on the first console, desktop started,
# administrator rights with sudo and no password. Root also has no password
# (log in on Alt+F2 if the desktop does not work).
days=$(( $(date +%s) / 86400 ))
sed -i "s/^root:[^:]*:[^:]*:/root::$days:/" "$stage/etc/shadow"
chroot "$stage" /usr/sbin/useradd -m -c "Live user" -G wheel,audio,video,input,plugdev live
sed -i "s/^live:[^:]*:[^:]*:/live::$days:/" "$stage/etc/shadow"
# The live system shows UTC; the installer asks for the time zone.
ln -sfn ../usr/share/zoneinfo/UTC "$stage/etc/localtime"
printf 'live ALL=(ALL) NOPASSWD: ALL\n' > "$stage/etc/sudoers.d/10-live"
chmod 440 "$stage/etc/sudoers.d/10-live"
sed -i 's|^1:2345:respawn:/sbin/agetty --noclear tty1 9600$|1:2345:respawn:/sbin/agetty --autologin live --noclear tty1 9600|' "$stage/etc/inittab"
grep -q 'autologin live' "$stage/etc/inittab" || die "could not set up automatic login"
# An "Install Vespera" entry at the top of the desktop menu.
sed -i 's|<Program label="Terminal">xterm</Program>|<Program label="Install Vespera to disk">xterm -title "Install Vespera" -geometry 90x32 -e sudo vespera-install</Program>\n        <Separator/>\n        &|' "$stage/etc/system.jwmrc"
grep -q 'Install Vespera' "$stage/etc/system.jwmrc" || die "could not add the install menu entry"
printf '\n%s %s live  (\\l)\nUser: live, no password. Alt+F1 returns to the desktop.\n\n' "$name" "$DISTRO_VERSION" > "$stage/etc/issue"
cat > "$stage/etc/motd" << EOF

Welcome to $name $DISTRO_VERSION (live).
Nothing you change here is saved. To install to a hard disk, choose
"Install Vespera to disk" in the desktop menu, or run: sudo vespera-install
Keyboard not US English? Choose "Keyboard layout" in the menu, or run:
vespera-keyboard it     (it, de, fr, es, uk... see: vespera-keyboard --list)

EOF
install -m755 "$SCRIPTS/iso/vespera-install" "$stage/usr/sbin/vespera-install"

# A unique id for this release, edition and architecture: the live system
# only starts from media whose vespera/id matches the id in its initramfs.
release_id="$tag-$DISTRO_VERSION-$ARCH_NAME-$(date -u +%Y%m%d%H%M%S)"
echo "$release_id" > "$iso/vespera/id"

echo "Compressing the system..."
# 256 KB blocks keep the read cache small on 64 MB machines.
mksquashfs "$stage" "$iso/vespera/root.sfs" -comp zstd -Xcompression-level 19 \
    -b 256K -noappend -quiet -no-progress

# One initramfs per kernel, with only the modules needed to find the media.
make_initramfs() {
    local rel=$1 dir; dir=$(mktemp -d)
    mkdir -p "$dir"/{usr/bin,usr/sbin,usr/lib/modules/$rel,dev,proc,sys,mnt}
    ln -s usr/bin "$dir/bin"; ln -s usr/lib "$dir/lib"; ln -s usr/sbin "$dir/sbin"
    # The kernel needs these before devtmpfs is mounted, or init has no output.
    mknod -m 600 "$dir/dev/console" c 5 1
    mknod -m 666 "$dir/dev/null" c 1 3
    local prog lib
    for prog in /usr/bin/bash /usr/bin/mount /usr/bin/umount /usr/bin/sleep /usr/bin/seq \
                /usr/bin/mkdir /usr/bin/touch /usr/sbin/switch_root /usr/bin/kmod \
                /usr/sbin/blkid /usr/bin/setsid /usr/bin/cat /usr/bin/tail /usr/bin/grep; do
        cp "$stage$prog" "$dir$prog"
        for lib in $(chroot "$stage" /usr/bin/ldd "$prog" | grep -o '/usr/lib[^ ]*\|/lib[^ ]*'); do
            [ -e "$dir/usr/lib/${lib##*/}" ] || cp -L "$stage$lib" "$dir/usr/lib/"
        done
    done
    if [ "$VESPERA_ARCH" = x86_64 ]; then
        mkdir -p "$dir/lib64"
        ln -sf ../lib/ld-linux-x86-64.so.2 "$dir/lib64/ld-linux-x86-64.so.2"
    fi
    ln -s kmod "$dir/usr/bin/modprobe"
    ln -s ../bin/kmod "$dir/usr/sbin/modprobe"   # the kernel calls /sbin/modprobe to load modules on demand
    ln -s bash "$dir/usr/bin/sh"
    local mods="loop squashfs overlay isofs udf vfat nls_cp437 nls_iso8859-1 nls_utf8 exfat ntfs3 ntfs
                sr_mod xhci_pci ehci_pci ohci_pci uhci_hcd usb_storage uas
                mmc_block sdhci_pci sdhci_acpi rtsx_pci_sdmmc rtsx_usb_sdmmc usbhid hid_generic"
    local m path
    local deps
    for m in $mods; do
        # Some exist only in one kernel version (ntfs3 is new in 5.15; the
        # old ntfs driver is gone in 6.x): skip what this kernel lacks.
        if ! deps=$(modprobe -d "$stage" -S "$rel" --show-depends "$m" 2>/dev/null); then
            echo "  ($m is not in $rel)"; continue
        fi
        awk '$1=="insmod"{print $2}' <<< "$deps" |
        while read -r path; do
            path=${path#"$stage"}
            mkdir -p "$dir$(dirname "$path")"
            cp "$stage$path" "$dir$path"
        done
    done
    cp "$stage/usr/lib/modules/$rel"/modules.{order,builtin,builtin.modinfo} "$dir/usr/lib/modules/$rel/" 2>/dev/null || true
    depmod -b "$dir" "$rel"
    install -m755 "$SCRIPTS/iso/init" "$dir/init"
    echo "$release_id" > "$dir/vespera-id"
    (cd "$dir" && find . | cpio -o -H newc --quiet | gzip -9) > "$iso/boot/initrd-$rel.img"
    echo "  initramfs for $rel: $(du -h "$iso/boot/initrd-$rel.img" | cut -f1)"
    rm -rf "$dir"
}

echo "Making the start-up files..."
for rel in $kernels; do
    cp "$stage/boot/vmlinuz-$rel" "$iso/boot/"
    make_initramfs "$rel"
done

entry() {
    cat >> "$iso/boot/grub/grub.cfg" << EOF

menuentry "$name $label live - Linux ${1%%-*} ($2)" {
        linux   /boot/vmlinuz-$1 quiet net.ifnames=0
        initrd  /boot/initrd-$1.img
}
EOF
}
cat > "$iso/boot/grub/grub.cfg" << "EOF"
set default=0
set timeout=10
# UEFI PCs have no text mode: keep GRUB's graphics mode for the kernel's
# EFI framebuffer (the screen would stay black otherwise).
if [ "$grub_platform" = "efi" ]; then
    insmod all_video
    set gfxpayload=keep
fi
EOF
entry "$default" "newer PCs"
for rel in $kernels; do
    [ "$rel" = "$default" ] || entry "$rel" "older and low-end PCs"
done

echo "Writing the ISO..."
# Start-up on every kind of PC, all from this system's own GRUB:
#   BIOS: CD (El Torito) and USB stick (hybrid MBR), as before;
#   UEFI: EFI/BOOT/BOOTX64.EFI (64-bit) or BOOTIA32.EFI (32-bit UEFI), as a
#   file in the ISO (for sticks made by copying the files, like Rufus "ISO
#   mode") and in a small FAT image (for CDs and sticks written byte for byte).
# Secure Boot must be off: this GRUB is not signed by Microsoft.
case $VESPERA_ARCH in
    x86_64) efi_plat=x86_64-efi; efi_file=BOOTX64.EFI ;;
    *)      efi_plat=i386-efi;   efi_file=BOOTIA32.EFI ;;
esac
grubdir=$LFS/usr/lib/grub
[ -f "$grubdir/$efi_plat/linux.mod" ] || die "no UEFI GRUB in $LFS: run 23-uefi.sh first"
# Each GRUB image finds this release's media by a file named after the
# release id, then loads the menu from it.
touch "$iso/vespera/$release_id"
cat > "$LFS/tmp/vespera-early.cfg" << CFG
search --no-floppy --set=root --file /vespera/$release_id
set prefix=(\$root)/boot/grub
CFG
mods="normal configfile search search_fs_file iso9660 fat exfat ntfs ext2 part_msdos part_gpt
      linux echo test all_video gfxterm loopback ls cat"
mkdir -p "$iso/boot/grub/i386-pc" "$iso/boot/grub/$efi_plat" "$iso/EFI/BOOT"
chroot "$LFS" /usr/bin/grub-mkimage -d /usr/lib/grub/i386-pc -O i386-pc-eltorito -p /boot/grub \
    -c /tmp/vespera-early.cfg -o /tmp/vespera-eltorito.img biosdisk $mods
chroot "$LFS" /usr/bin/grub-mkimage -d /usr/lib/grub/$efi_plat -O $efi_plat -p /boot/grub \
    -c /tmp/vespera-early.cfg -o /tmp/vespera-$efi_file $mods
mv "$LFS/tmp/vespera-eltorito.img" "$iso/boot/grub/i386-pc/eltorito.img"
mv "$LFS/tmp/vespera-$efi_file" "$iso/EFI/BOOT/$efi_file"
rm -f "$LFS/tmp/vespera-early.cfg"
# GRUB modules it loads at start-up (menu, video).
cp "$grubdir"/i386-pc/*.{mod,lst} "$iso/boot/grub/i386-pc/"
cp "$grubdir"/$efi_plat/*.{mod,lst} "$iso/boot/grub/$efi_plat/"
efiimg=$iso/boot/grub/efiboot.img
rm -f "$efiimg"; truncate -s 4M "$efiimg"
mkfs.vfat -n VESPERA_EFI "$efiimg" >/dev/null
mmd -i "$efiimg" ::/EFI ::/EFI/BOOT
mcopy -i "$efiimg" "$iso/EFI/BOOT/$efi_file" ::/EFI/BOOT/

rm -f "$out"
xorriso -as mkisofs -iso-level 3 -r -J -joliet-long -volid "$volid" \
    -b boot/grub/i386-pc/eltorito.img -no-emul-boot -boot-load-size 4 -boot-info-table \
    --grub2-boot-info --grub2-mbr "$grubdir/i386-pc/boot_hybrid.img" \
    -eltorito-alt-boot -e boot/grub/efiboot.img -no-emul-boot \
    -efi-boot-part --efi-boot-image --protective-msdos-label \
    -o "$out" "$iso" 2>&1 | grep -vE '^xorriso : (UPDATE|NOTE)' || true
[ -s "$out" ] || die "the ISO was not written"
ls -lh "$out"
echo "ISO ready: $out"
