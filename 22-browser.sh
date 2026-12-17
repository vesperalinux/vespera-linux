#!/bin/bash
# 64-bit version only: the GTK2 libraries (BLFS 12.4) and Pale Moon, the
# default web browser on PCs with enough memory (see vespera-browser).
# Pale Moon has no 32-bit Linux version and needs a CPU with SSE2, so the
# 32-bit version keeps Dillo.
# Runs inside the chroot:  ./06-chroot.sh 22-browser.sh
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_chroot
if [ "$VESPERA_ARCH" != x86_64 ]; then
    echo "Pale Moon has no 32-bit Linux version: nothing to do."
    exit 0
fi

mesonb() {
    mkdir build; cd build
    meson setup --prefix=/usr --buildtype=release "$@" ..
    ninja
    ninja install
}

pcre2_pkg()    { ./configure --prefix=/usr --disable-static --enable-unicode --enable-jit
                 make; make install; }
glib_pkg()     { mesonb -D introspection=disabled -D glib_debug=disabled -D man-pages=disabled \
                        -D sysprof=disabled -D tests=false; }
fribidi_pkg()  { mesonb -D docs=false -D tests=false; }
harfbuzz_pkg() { mesonb -D graphite2=disabled -D tests=disabled -D docs=disabled \
                        -D introspection=disabled -D glib=enabled -D freetype=enabled; }
cairo_pkg()    { mesonb -D tests=disabled; }
pango_pkg()    { mesonb -D introspection=disabled -D documentation=false \
                        -D build-testsuite=false -D build-examples=false; }
pixbuf_pkg()   { mesonb -D gtk_doc=false -D man=false -D introspection=disabled \
                        -D tests=false -D installed_tests=false -D tiff=disabled \
                        -D gio_sniffing=false; }    # no shared-mime-info needed
atk_pkg()      { mesonb -D introspection=false -D docs=false; }
hicolor_pkg()  { mesonb; }    # the standard icon theme GTK looks for

dbus_pkg() {
    # Only the library is used (by Pale Moon); the daemon is not started.
    getent group messagebus >/dev/null || groupadd -g 18 messagebus
    id messagebus >/dev/null 2>&1 ||
        useradd -c "D-Bus Message Daemon User" -d /run/dbus -u 18 -g messagebus -s /bin/false messagebus
    mesonb --wrap-mode=nofallback -D systemd=disabled -D x11_autolaunch=disabled \
           -D doxygen_docs=disabled -D xml_docs=disabled -D ducktype_docs=disabled \
           -D qt_help=disabled -D modular_tests=disabled
}

gtk2_pkg() {
    # GTK2 is old C: build it as C17 and keep GCC 14/15's new errors as warnings.
    ./configure --prefix=/usr --sysconfdir=/etc --disable-gtk-doc --disable-cups \
        CFLAGS="-O2 -std=gnu17 -Wno-error=incompatible-pointer-types \
                -Wno-error=implicit-function-declaration -Wno-error=int-conversion \
                -Wno-error=implicit-int"
    make
    make install
    gtk-query-immodules-2.0 --update-cache
}

palemoon_pkg() {
    # The SSE2 build, unmodified (no changed settings, no add-ons).
    rm -rf /usr/lib/palemoon
    install -d /usr/lib/palemoon
    cp -a . /usr/lib/palemoon/
    ln -sfv ../lib/palemoon/palemoon /usr/bin/palemoon
    # Every library it needs must be there.
    if LD_LIBRARY_PATH=/usr/lib/palemoon ldd /usr/lib/palemoon/libxul.so | grep "not found"; then
        echo "Pale Moon is missing libraries"; exit 1
    fi
}

build 22.01-pcre2       'apps/pcre2-*.tar.bz2'        pcre2_pkg
build 22.02-glib        'apps/glib-*.tar.xz'          glib_pkg
build 22.03-fribidi     'apps/fribidi-*.tar.xz'       fribidi_pkg
build 22.04-harfbuzz    'apps/harfbuzz-*.tar.xz'      harfbuzz_pkg
build 22.05-cairo       'apps/cairo-*.tar.xz'         cairo_pkg
build 22.06-pango       'apps/pango-*.tar.xz'         pango_pkg
build 22.07-gdk-pixbuf  'apps/gdk-pixbuf-*.tar.xz'    pixbuf_pkg
build 22.08-atk         'apps/atk-*.tar.xz'           atk_pkg
build 22.09-dbus        'apps/dbus-*.tar.xz'          dbus_pkg
build 22.10-gtk2        'apps/gtk+-2*.tar.xz'         gtk2_pkg
build 22.12-hicolor     'apps/hicolor-icon-theme-*.tar.xz' hicolor_pkg
build 22.11-palemoon    'apps/palemoon/palemoon-*.tar.xz' palemoon_pkg
echo "Pale Moon installed."
