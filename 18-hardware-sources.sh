#!/bin/bash
# Download sources for hardware support: automatic network (dhcpcd), sound
# (ALSA), Wi-Fi (wpa_supplicant, iw), lspci, Xorg video drivers, firmware.
# Run as root on the host. Safe to re-run.
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_root
mount_lfs

FIRMWARE=linux-firmware-20261124
dest=$LFS/sources/hardware
mkdir -p "$dest"
cd "$dest"

X=https://www.x.org/pub/individual/driver
cat > urls.txt << EOF
https://anduin.linuxfromscratch.org/BLFS/blfs-bootscripts/blfs-bootscripts-20250225.tar.xz
https://github.com/NetworkConfiguration/dhcpcd/releases/download/v10.2.4/dhcpcd-10.2.4.tar.xz
https://www.alsa-project.org/files/pub/lib/alsa-lib-1.2.14.tar.bz2
https://www.alsa-project.org/files/pub/lib/alsa-ucm-conf-1.2.14.tar.bz2
https://www.alsa-project.org/files/pub/utils/alsa-utils-1.2.14.tar.bz2
https://github.com/thom311/libnl/releases/download/libnl3_11_0/libnl-3.11.0.tar.gz
https://w1.fi/releases/wpa_supplicant-2.11.tar.gz
https://www.kernel.org/pub/software/network/iw/iw-6.9.tar.xz
https://mj.ucw.cz/download/linux/pci/pciutils-3.14.0.tar.gz
https://www.sudo.ws/dist/sudo-1.9.17p2.tar.gz
https://ftpmirror.gnu.org/wget/wget-1.25.0.tar.gz
https://curl.se/ca/cacert.pem
https://curl.se/ca/cacert.pem.sha256
https://cdn.kernel.org/pub/linux/kernel/firmware/$FIRMWARE.tar.xz
$X/xf86-video-ati-22.0.0.tar.xz
$X/xf86-video-nouveau-1.0.18.tar.xz
$X/xf86-video-vmware-13.4.0.tar.xz
$X/xf86-video-mga-2.1.0.tar.xz
$X/xf86-video-r128-6.13.0.tar.xz
$X/xf86-video-mach64-6.10.0.tar.xz
$X/xf86-video-savage-2.4.1.tar.xz
$X/xf86-video-sis-0.12.0.tar.gz
$X/xf86-video-trident-1.4.0.tar.xz
$X/xf86-video-s3virge-1.11.1.tar.xz
$X/xf86-video-neomagic-1.3.1.tar.xz
$X/xf86-video-siliconmotion-1.7.10.tar.xz
$X/xf86-video-tdfx-1.5.0.tar.gz
$X/xf86-video-cirrus-1.6.0.tar.xz
$X/xf86-video-nv-2.1.24.tar.xz
$X/xf86-video-chips-1.5.0.tar.xz
$X/xf86-video-i740-1.4.0.tar.gz
EOF

wget --input-file=urls.txt --continue --timeout=60 --tries=3 --no-verbose || true

# The firmware is large: check it against kernel.org's checksum list.
wget -q -O firmware-sha256sums.asc https://www.kernel.org/pub/linux/kernel/firmware/sha256sums.asc
grep " $FIRMWARE.tar.xz\$" firmware-sha256sums.asc | sha256sum -c - ||
    die "$FIRMWARE.tar.xz does not match kernel.org's checksum; delete it and run again"

# Mozilla's root certificates (for HTTPS), as packaged by the curl project.
sha256sum -c cacert.pem.sha256 || die "cacert.pem does not match its checksum; delete it and run again"

missing=0
while read -r url; do
    [ -s "${url##*/}" ] || { echo "MISSING: ${url##*/}"; missing=1; }
done < urls.txt
[ $missing -eq 0 ] || die "some downloads are missing; run again"
echo "Hardware sources ready in $dest"
