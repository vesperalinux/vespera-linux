#!/bin/bash
# Download Pale Moon (64-bit version only) and the GTK2 libraries it needs.
# Pale Moon is installed exactly as published (unmodified binary). Vespera uses
# the SSE2 build, which runs on every 64-bit x86 CPU: the standard build needs
# AVX (no Atom, Core 2, Pentium 4, Athlon 64). The SSE2 builds are made by
# Nuck-TH and listed on https://www.palemoon.org/contributed-builds.shtml
# Redistribution licence:
# https://www.palemoon.org/redist.shtml
# Run as root on the host. Safe to re-run.
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_root
mount_lfs

PALEMOON=35.1.0
# Key that signs the SSE2 builds (Nuck-TH).
PALEMOON_KEY=5061CC51C94306050CFA1FEE48FAD2907D84EDEB

dest=$LFS/sources/apps
mkdir -p "$dest/palemoon"
cd "$dest"

cat > browser-urls.txt << "EOF"
https://github.com/PCRE2Project/pcre2/releases/download/pcre2-10.45/pcre2-10.45.tar.bz2
https://download.gnome.org/sources/glib/2.84/glib-2.84.4.tar.xz
https://github.com/fribidi/fribidi/releases/download/v1.0.16/fribidi-1.0.16.tar.xz
https://github.com/harfbuzz/harfbuzz/releases/download/11.4.1/harfbuzz-11.4.1.tar.xz
https://www.cairographics.org/releases/cairo-1.18.4.tar.xz
https://download.gnome.org/sources/pango/1.56/pango-1.56.4.tar.xz
https://download.gnome.org/sources/gdk-pixbuf/2.42/gdk-pixbuf-2.42.12.tar.xz
https://download.gnome.org/sources/atk/2.38/atk-2.38.0.tar.xz
https://download.gnome.org/sources/gtk+/2.24/gtk+-2.24.33.tar.xz
https://dbus.freedesktop.org/releases/dbus/dbus-1.16.2.tar.xz
https://icon-theme.freedesktop.org/releases/hicolor-icon-theme-0.18.tar.xz
EOF
wget --input-file=browser-urls.txt --continue --timeout=60 --tries=3 --no-verbose || true
while read -r url; do
    [ -s "${url##*/}" ] || die "missing: ${url##*/}; run this script again"
done < browser-urls.txt
# Record the checksum of each file when it is first downloaded; check the
# files against those checksums on every later run.
touch browser-sha256.txt
sed 's|.*/||' browser-urls.txt | while read -r f; do
    grep -q "  $f\$" browser-sha256.txt || sha256sum "$f" >> browser-sha256.txt
done
sha256sum -c --quiet browser-sha256.txt || die "a file changed since its checksum was recorded"

# Pale Moon: the SSE2 GTK2 build and its signature.
cd palemoon
pm=palemoon-$PALEMOON.linux-x86_64-sse2_gtk2.tar.xz
[ -s "$pm" ] || wget --no-verbose "https://ftp2.palemoon.org/avx/linux/$pm"
[ -s "$pm.sig" ] || wget --no-verbose "https://ftp2.palemoon.org/avx/linux/$pm.sig"
export GNUPGHOME; GNUPGHOME=$(mktemp -d)
gpg -q --keyserver hkps://keyserver.ubuntu.com --recv-keys "$PALEMOON_KEY"
gpg --status-fd 1 --verify "$pm.sig" "$pm" 2>/dev/null | grep -q "VALIDSIG $PALEMOON_KEY" ||
    die "$pm is not signed by the Pale Moon key $PALEMOON_KEY"
rm -rf "$GNUPGHOME"
echo "Pale Moon $PALEMOON and the GTK2 libraries are present; signature checked."
