#!/bin/bash
# Extra applications: MuPDF (PDF viewer), xcalc, scrot (screenshots), htop,
# zip / unzip / 7-Zip, OpenSSH client, cmus + mpg123 (music, with OGG and FLAC).
# Mostly BLFS 12.4 instructions. Runs inside the chroot:  ./06-chroot.sh 21-apps.sh
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_chroot

cmi() { ./configure "$@"; make; make install; }

libogg_pkg()    { cmi --prefix=/usr --disable-static --docdir=/usr/share/doc/libogg-1.3.6; }
libvorbis_pkg() { cmi --prefix=/usr --disable-static; }
flac_pkg()      { cmi --prefix=/usr --disable-static --disable-thorough-tests \
                      --docdir=/usr/share/doc/flac-1.5.0; }
mpg123_pkg()    { cmi --prefix=/usr --disable-static; }

cmus_pkg() {
    # cmus has its own configure script (key=value options). Only the
    # plugins we have libraries for are built: ALSA, MP3, OGG, FLAC, WAV.
    ./configure prefix=/usr CONFIG_PULSE=n CONFIG_JACK=n CONFIG_AO=n \
                CONFIG_OSS=n CONFIG_FFMPEG=n CONFIG_CDIO=n CONFIG_CUE=n
    make
    make install
}

libarchive_pkg() {
    cmi --prefix=/usr --disable-static
    # BLFS 12.4 has no Info-ZIP UnZip any more; libarchive's bsdunzip
    # takes the same options.
    ln -sfv bsdunzip /usr/bin/unzip
}

zip_pkg() {
    make -f unix/Makefile generic CC="gcc -std=gnu89"
    make prefix=/usr MANDIR=/usr/share/man/man1 -f unix/Makefile install
}

sevenzip_pkg() {
    for i in Bundles/{Alone,Alone7z,Format7zF,SFXCon} UI/Console; do
        make -C CPP/7zip/$i -f ../../cmpl_gcc.mak
    done
    install -vDm755 CPP/7zip/Bundles/Alone{/b/g/7za,7z/b/g/7zr} \
                    CPP/7zip/Bundles/Format7zF/b/g/7z.so \
                    CPP/7zip/UI/Console/b/g/7z -t /usr/lib/7zip/
    install -vm755 CPP/7zip/Bundles/SFXCon/b/g/7zCon /usr/lib/7zip/7zCon.sfx
    for i in 7z 7za 7zr; do
        printf '#!/bin/sh\nexec /usr/lib/7zip/%s "$@"\n' $i > /usr/bin/$i
        chmod 755 /usr/bin/$i
    done
}

openssh_pkg() {
    install -v -g sys -m700 -d /var/lib/sshd
    getent group sshd >/dev/null || groupadd -g 50 sshd
    id sshd >/dev/null 2>&1 ||
        useradd -c 'sshd PrivSep' -d /var/lib/sshd -g sshd -s /bin/false -u 50 sshd
    ./configure --prefix=/usr --sysconfdir=/etc/ssh \
                --with-privsep-path=/var/lib/sshd --with-default-path=/usr/bin \
                --with-superuser-path=/usr/sbin:/usr/bin --with-pid-dir=/run
    make
    make install
    install -v -m755 contrib/ssh-copy-id /usr/bin
    install -v -m644 contrib/ssh-copy-id.1 /usr/share/man/man1
    # Only the client is used. "make install" created SSH server keys; they
    # would be the same on every installed PC, so remove them. Anyone who
    # starts sshd later creates their own with "ssh-keygen -A".
    rm -fv /etc/ssh/ssh_host_*
    grep -q '^PermitRootLogin no' /etc/ssh/sshd_config ||
        echo "PermitRootLogin no" >> /etc/ssh/sshd_config
}

htop_pkg()   { cmi --prefix=/usr; }
imlib2_pkg() { cmi --prefix=/usr --disable-static; }
scrot_pkg()  { cmi --prefix=/usr; }
xcalc_pkg()  { cmi --prefix=/usr --sysconfdir=/etc --localstatedir=/var --disable-static; }

mupdf_pkg() {
    # The X11 viewer and mutool, with the libraries MuPDF bundles. TOFU and
    # TOFU_CJK leave out the large fallback fonts (about 40 MB): PDFs that
    # embed their fonts, which is almost all of them, look the same.
    local opts=(build=release prefix=/usr HAVE_X11=yes HAVE_GLUT=no HAVE_CURL=no
                HAVE_TESSERACT=no HAVE_LEPTONICA=no
                XCFLAGS="-DTOFU -DTOFU_CJK")
    make "${opts[@]}"
    make "${opts[@]}" install
    ln -sfv mupdf-x11 /usr/bin/mupdf
}

apps_config() {
    # Play a music file in cmus: used by the file manager. Starts cmus in a
    # terminal if it is not running yet, then plays the file.
    cat > /usr/bin/vespera-play << "EOF"
#!/bin/sh
# Play a music file in cmus (Vespera Linux). Usage: vespera-play FILE
if ! cmus-remote -Q >/dev/null 2>&1; then
    xterm -title Music -geometry 100x30 -e cmus &
    for i in 1 2 3 4 5 6 7 8 9 10; do
        sleep 0.5
        cmus-remote -Q >/dev/null 2>&1 && break
    done
fi
[ -n "$1" ] && cmus-remote -f "$1"
EOF
    chmod 755 /usr/bin/vespera-play

    # xcalc asks for old bitmap fonts that are not installed (8x13, 6x12,
    # Adobe Symbol): use the built-in "fixed" font, and plain text for the
    # square root, pi and divide keys that needed the Symbol font.
    sed -i -e 's/-adobe-symbol-\*-\*-\*-\*-\*-120-\*-\*-\*-\*-\*-\*/fixed/' \
           -e 's/^\(XCalc\*Font:[[:space:]]*\)8x13$/\1fixed/' \
           -e 's/^\(XCalc\*.*font:[[:space:]]*\)6x12$/\1fixed/' \
           -e 's/^\(XCalc\*[a-z]*\.button[0-9]*\.label:[[:space:]]*\)\\326\\140$/\1sqrt/' \
           -e 's/^\(XCalc\*[a-z]*\.button[0-9]*\.label:[[:space:]]*\)\\160$/\1pi/' \
           -e 's/^\(XCalc\*[a-z]*\.button[0-9]*\.label:[[:space:]]*\)\\270$/\1\//' \
           /etc/X11/app-defaults/XCalc

    # Xfe: open PDF files with MuPDF and music files with cmus.
    local rc=/usr/share/xfe/xferc
    sed -i '/^\[PROGS\]/,/^$/d' $rc
    printf '\n[PROGS]\npdfviewer=mupdf\naudioplayer=vespera-play\n\n' >> $rc
}

build 21.01-libogg     'apps/libogg-*.tar.xz'      libogg_pkg
build 21.02-libvorbis  'apps/libvorbis-*.tar.xz'   libvorbis_pkg
build 21.03-flac       'apps/flac-*.tar.xz'        flac_pkg
build 21.04-mpg123     'apps/mpg123-*.tar.bz2'     mpg123_pkg
build 21.05-cmus       'apps/cmus-*.tar.gz'        cmus_pkg
build 21.06-libarchive 'apps/libarchive-*.tar.xz'  libarchive_pkg
build 21.07-zip        'apps/zip30.tar.gz'         zip_pkg
build 21.08-7zip       'apps/7zip-*.tar.gz'        sevenzip_pkg
build 21.09-openssh    'apps/openssh-*.tar.gz'     openssh_pkg
build 21.10-htop       'apps/htop-*.tar.xz'        htop_pkg
build 21.11-imlib2     'apps/imlib2-*.tar.xz'      imlib2_pkg
build 21.12-scrot      'apps/scrot-*.tar.gz'       scrot_pkg
build 21.13-xcalc      'apps/xcalc-*.tar.xz'       xcalc_pkg
build 21.14-mupdf      'apps/mupdf-*-source.tar.gz' mupdf_pkg
rm -f "$LFS/logs/21.20-apps-config.done"
step  21.20-apps-config apps_config
echo "Applications installed."
