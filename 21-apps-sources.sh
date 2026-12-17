#!/bin/bash
# Download sources for the extra applications: PDF viewer, calculator,
# screenshots, task manager, archives, SSH and a music player.
# Run as root on the host. Safe to re-run.
#
# There is no published checksum list for most of these, so the first
# download records SHA-256 sums in apps-sha256.txt and later runs check the
# files against it. apps-sha256.txt is part of the source bundle.
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_root
mount_lfs

dest=$LFS/sources/apps
mkdir -p "$dest"
cd "$dest"

cat > urls.txt << "EOF"
https://downloads.xiph.org/releases/ogg/libogg-1.3.6.tar.xz
https://downloads.xiph.org/releases/vorbis/libvorbis-1.3.7.tar.xz
https://github.com/xiph/flac/releases/download/1.5.0/flac-1.5.0.tar.xz
https://downloads.sourceforge.net/mpg123/mpg123-1.33.2.tar.bz2
https://github.com/cmus/cmus/archive/v2.12.0/cmus-2.12.0.tar.gz
https://github.com/libarchive/libarchive/releases/download/v3.8.1/libarchive-3.8.1.tar.xz
https://downloads.sourceforge.net/infozip/zip30.tar.gz
https://github.com/ip7z/7zip/archive/25.01/7zip-25.01.tar.gz
https://ftp.openbsd.org/pub/OpenBSD/OpenSSH/portable/openssh-10.2p1.tar.gz
https://github.com/htop-dev/htop/releases/download/3.4.1/htop-3.4.1.tar.xz
https://downloads.sourceforge.net/enlightenment/imlib2-1.12.5.tar.xz
https://github.com/resurrecting-open-source-projects/scrot/releases/download/1.12.1/scrot-1.12.1.tar.gz
https://www.x.org/pub/individual/app/xcalc-1.1.2.tar.xz
https://mupdf.com/downloads/archive/mupdf-1.26.10-source.tar.gz
EOF

wget --input-file=urls.txt --continue --timeout=60 --tries=3 --no-verbose || true

missing=0
while read -r url; do
    [ -s "${url##*/}" ] || { echo "missing: ${url##*/}"; missing=1; }
done < urls.txt
[ $missing = 0 ] || die "some downloads failed; run this script again"

if [ -f apps-sha256.txt ]; then
    sha256sum -c --quiet apps-sha256.txt || die "a file changed since its checksum was recorded"
else
    sed 's|.*/||' urls.txt | xargs sha256sum > apps-sha256.txt
    echo "recorded checksums in $dest/apps-sha256.txt"
fi
echo "all application sources are present"
