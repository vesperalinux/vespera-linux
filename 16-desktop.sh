#!/bin/bash
# The Vespera desktop: Xorg (from BLFS 12.4, without Mesa/3D), JWM, xterm,
# Xfe and Dillo. Runs inside the chroot:  ./06-chroot.sh 16-desktop.sh
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_chroot
# 32-bit: build everything with 64-bit file offsets, as meson does for the X server
# itself, so the server and its loadable drivers agree on structure layouts.
if [ "$VESPERA_ARCH" = i586 ]; then
    export CFLAGS="-O2 -D_FILE_OFFSET_BITS=64" CXXFLAGS="-O2 -D_FILE_OFFSET_BITS=64"
fi
SRC=/sources/desktop
SCRIPTS=$PWD

export XORG_PREFIX=/usr
export XORG_CONFIG="--prefix=$XORG_PREFIX --sysconfdir=/etc --localstatedir=/var --disable-static"

cmi()   { ./configure "$@"; make; make install; }
xcmi()  { cmi $XORG_CONFIG "$@"; }
mesonb() {                       # meson build with the given options
    mkdir build; cd build
    meson setup --prefix=$XORG_PREFIX --buildtype=release "$@" ..
    ninja
    ninja install
}

util_macros() { ./configure $XORG_CONFIG; make install; }
xorgproto()   { mesonb; }
libxau()      { xcmi; }
libxdmcp()    { xcmi; }
xcb_proto()   { PYTHON=python3 ./configure $XORG_CONFIG; make install; rm -f $XORG_PREFIX/lib/pkgconfig/xcb-proto.pc; }
libxcb()      { ./configure $XORG_CONFIG --without-doxygen; LC_ALL=en_US.UTF-8 make; make install; }
libpng()      { cmi --prefix=/usr --disable-static; }
libjpeg()     { cmi --prefix=/usr --disable-static; }
freetype() {
    sed -ri "s:.*(AUX_MODULES.*valid):\1:" modules.cfg
    sed -r "s:.*(#.*SUBPIXEL_RENDERING) .*:\1:" -i include/freetype/config/ftoption.h
    cmi --prefix=/usr --enable-freetype-config --disable-static
}
fontconfig()  { cmi --prefix=/usr --sysconfdir=/etc --localstatedir=/var --disable-docs; }

# One of the Xorg libraries ($CUR is the package directory name).
xlib() {
    case $CUR in
        libXfont2-*) xcmi --disable-devel-docs ;;
        libXt-*)     xcmi --with-appdefaultdir=/etc/X11/app-defaults ;;
        libXpm-*)    xcmi --disable-open-zfile ;;
        libpciaccess-*) mesonb ;;
        *)           xcmi ;;
    esac
    ldconfig
}
xapp()        { xcmi; }
xfont()       { xcmi; }

libxcvt()     { mesonb; }
pixman()      { mkdir build; cd build; meson setup --prefix=/usr --buildtype=release ..; ninja; ninja install; }
libdrm()      { mesonb -D udev=true -D valgrind=disabled; }
xbitmaps()    { ./configure $XORG_CONFIG; make install; }
xcursor_themes() { cmi --prefix=/usr; }
xkeyboard_config() { mesonb; }

xorg_server() {
    patch -Np1 -i $SRC/xorg-server-21.1.18-tearfree_backport-1.patch
    # No 3D (glamor/GLX need Mesa), no systemd-logind, no virtual X servers.
    mesonb --localstatedir=/var \
           -D glamor=false -D glx=false -D systemd_logind=false \
           -D secure-rpc=false -D xvfb=false -D xephyr=false \
           -D xkb_output_dir=/var/lib/xkb
    mkdir -pv /etc/X11/xorg.conf.d
}

mtdev()       { cmi --prefix=/usr --disable-static; }
libevdev()    { mesonb -D documentation=disabled -D tests=disabled; }
libinput() {
    # libinput 1.29.0 sizes its input event buffers with the size of a
    # size_t instead of the size of an event. Both are 8 bytes on 64-bit
    # systems, but on 32-bit systems the buffers get half the memory they
    # need, and the X server crashes at the first key press.
    sed -i 's/sizeof(sizeof(\*frame->events))/sizeof(*frame->events)/' src/evdev-frame.h
    if grep -q 'sizeof(sizeof' src/evdev-frame.h; then
        echo "the libinput buffer size fix did not apply"; exit 1
    fi
    mesonb -D debug-gui=false -D tests=false -D libwacom=false \
           -D documentation=false -D udev-dir=/usr/lib/udev
}
xf86_libinput() { xcmi; }
xf86_vesa()   { xcmi; }
xf86_fbdev()  { xcmi; }

xinit() {
    xcmi --with-xinitdir=/etc/X11/app-defaults
    ldconfig
    sed -i '/$serverargs $vtarg/ s/serverargs/: #&/' $XORG_PREFIX/bin/startx
    chmod u+s $XORG_PREFIX/bin/Xorg
}

xterm() {
    sed -i '/v0/{n;s/new:/new:kb=^?:/}' termcap
    printf '\tkbs=\\177,\n' >> terminfo
    TERMINFO=/usr/share/terminfo ./configure $XORG_CONFIG --with-app-defaults=/etc/X11/app-defaults
    make
    make install
    make install-ti
}

dejavu() {
    install -v -d -m755 /usr/share/fonts/dejavu
    install -v -m644 ttf/*.ttf /usr/share/fonts/dejavu
    fc-cache -f
}

jwm()         { cmi --prefix=/usr --sysconfdir=/etc; }
fox()         { cmi --prefix=/usr --disable-static --enable-release --with-opengl=no; }   # no Mesa: no 3D
xcb_util()    { xcmi; }
xfe()         { cmi --prefix=/usr --sysconfdir=/etc; }
fltk()        { cmi --prefix=/usr --enable-shared --enable-xft --enable-threads; }
dillo()       { cmi --prefix=/usr --sysconfdir=/etc; }

desktop_config() { bash "$SCRIPTS/desktop/install-config.sh"; }

build 16.01-util-macros  'desktop/util-macros-*.tar.xz'  util_macros
build 16.02-xorgproto    'desktop/xorgproto-*.tar.xz'    xorgproto
build 16.03-libXau       'desktop/libXau-*.tar.xz'       libxau
build 16.04-libXdmcp     'desktop/libXdmcp-*.tar.xz'     libxdmcp
build 16.05-xcb-proto    'desktop/xcb-proto-*.tar.xz'    xcb_proto
build 16.06-libxcb       'desktop/libxcb-*.tar.xz'       libxcb
build 16.07-libpng       'desktop/libpng-*.tar.xz'       libpng
build 16.08-libjpeg      'desktop/jpegsrc.*.tar.gz'      libjpeg
build 16.09-freetype     'desktop/freetype-*.tar.xz'     freetype
build 16.10-fontconfig   'desktop/fontconfig-*.tar.xz'   fontconfig
for f in $(sed -n '1,32p' $SRC/xorg.md5 | awk '{print $2}'); do
    CUR=${f%.tar.?z*}; build "16.11-lib-$CUR" "desktop/$f" xlib
done
build 16.12-libxcvt      'desktop/libxcvt-*.tar.xz'      libxcvt
build 16.13-pixman       'desktop/pixman-*.tar.gz'       pixman
build 16.14-libdrm       'desktop/libdrm-*.tar.xz'       libdrm
build 16.15-xbitmaps     'desktop/xbitmaps-*.tar.xz'     xbitmaps
for f in $(sed -n '33,64p' $SRC/xorg.md5 | awk '{print $2}'); do
    CUR=${f%.tar.?z*}; build "16.16-app-$CUR" "desktop/$f" xapp
done
rm -f $XORG_PREFIX/bin/xkeystone
build 16.17-xcursor-themes 'desktop/xcursor-themes-*.tar.xz' xcursor_themes
for f in $(sed -n '65,67p' $SRC/xorg.md5 | awk '{print $2}'); do
    CUR=${f%.tar.?z*}; build "16.18-font-$CUR" "desktop/$f" xfont
done
build 16.19-xkeyboard-config 'desktop/xkeyboard-config-*.tar.xz' xkeyboard_config
build 16.20-xorg-server  'desktop/xorg-server-*.tar.xz'  xorg_server
build 16.21-mtdev        'desktop/mtdev-*.tar.bz2'       mtdev
build 16.22-libevdev     'desktop/libevdev-*.tar.xz'     libevdev
build 16.23-libinput     'desktop/libinput-*.tar.gz'     libinput
build 16.24-xf86-input-libinput 'desktop/xf86-input-libinput-*.tar.xz' xf86_libinput
build 16.25-xf86-video-vesa  'desktop/xf86-video-vesa-*.tar.xz'  xf86_vesa
build 16.26-xf86-video-fbdev 'desktop/xf86-video-fbdev-*.tar.xz' xf86_fbdev
build 16.27-xinit        'desktop/xinit-*.tar.xz'        xinit
build 16.28-xterm        'desktop/xterm-*.tgz'           xterm
build 16.29-dejavu       'desktop/dejavu-fonts-ttf-*.tar.bz2' dejavu
build 16.30-jwm          'desktop/jwm-*.tar.xz'          jwm
build 16.31-fox          'desktop/fox-1.6.*.tar.gz'      fox
build 16.315-xcb-util    'desktop/xcb-util-0.*.tar.xz'   xcb_util
build 16.32-xfe         'desktop/xfe-*.tar.xz'          xfe
build 16.33-fltk         'desktop/fltk-1.3.*-source.tar.gz' fltk
build 16.34-dillo        'desktop/dillo-*.tar.bz2'       dillo
rm -f "$LFS/logs/16.35-desktop-config.done"   # settings are cheap: always re-apply
step  16.35-desktop-config desktop_config
echo "Desktop installed. Log in and type: startx"
