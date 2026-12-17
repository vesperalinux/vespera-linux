#!/bin/bash
# UEFI start-up: GRUB for UEFI (BLFS 12.4 "GRUB-2.12 for EFI"), next to the
# BIOS GRUB from LFS, and dosfstools, which the installer needs to make the
# EFI system partition.
#   64-bit version: x86_64-efi (64-bit UEFI, nearly every UEFI PC)
#   32-bit version: i386-efi  (32-bit UEFI: some Atom netbooks and tablets)
# The dosfstools source is downloaded by 23-uefi-sources.sh.
# Runs inside the chroot:  ./06-chroot.sh 23-uefi.sh
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_chroot

case $VESPERA_ARCH in
    x86_64) EFI_TARGET=x86_64 ;;
    *)      EFI_TARGET=i386 ;;
esac

grub_efi_pkg() {
    unset {C,CPP,CXX,LD}FLAGS
    echo depends bli part_gpt > grub-core/extra_deps.lst   # as in LFS
    ./configure --prefix=/usr --sysconfdir=/etc --disable-efiemu \
                --with-platform=efi --target=$EFI_TARGET --disable-werror
    make
    make install
    [ -f /usr/lib/grub/$EFI_TARGET-efi/linux.mod ] || { echo "no $EFI_TARGET-efi modules"; exit 1; }
    mv -v /etc/bash_completion.d/grub /usr/share/bash-completion/completions 2>/dev/null || true
}

dosfstools_pkg() {
    ./configure --prefix=/usr --enable-compat-symlinks --mandir=/usr/share/man \
                --docdir=/usr/share/doc/dosfstools-4.2
    make
    make install
}

build 23.01-grub-efi   'grub-2.12.tar.xz'             grub_efi_pkg
build 23.02-dosfstools 'apps/dosfstools-*.tar.gz'     dosfstools_pkg
echo "UEFI support installed ($EFI_TARGET-efi)."
