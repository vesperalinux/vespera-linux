#!/bin/bash
# Hardware support: automatic network (dhcpcd), sound (ALSA), Wi-Fi
# (wpa_supplicant, iw), lspci, Xorg video drivers and a firmware selection.
# Runs inside the chroot:  ./06-chroot.sh 19-hardware.sh
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_chroot
# 32-bit: build everything with 64-bit file offsets, as meson does for the X server
# itself, so the server and its loadable drivers agree on structure layouts.
if [ "$VESPERA_ARCH" = i586 ]; then
    export CFLAGS="-O2 -D_FILE_OFFSET_BITS=64" CXXFLAGS="-O2 -D_FILE_OFFSET_BITS=64"
fi
SRC=/sources/hardware
SCRIPTS=$PWD
export XORG_CONFIG="--prefix=/usr --sysconfdir=/etc --localstatedir=/var --disable-static"

cmi()  { ./configure "$@"; make; make install; }
xcmi() { cmi $XORG_CONFIG "$@"; }

# Old video drivers are nice to have: if one does not build with today's
# X server, skip it instead of stopping the whole build.
optional() { ( build "$@" ) || echo "    skipped $1 (did not build; see its log)"; }

dhcpcd_pkg() {
    install -v -m700 -d /var/lib/dhcpcd
    getent group dhcpcd >/dev/null || groupadd -g 52 dhcpcd
    id dhcpcd >/dev/null 2>&1 ||
        useradd -c 'dhcpcd PrivSep' -d /var/lib/dhcpcd -g dhcpcd -s /bin/false -u 52 dhcpcd
    chown -v dhcpcd:dhcpcd /var/lib/dhcpcd
    cmi --prefix=/usr --sysconfdir=/etc --libexecdir=/usr/lib/dhcpcd \
        --dbdir=/var/lib/dhcpcd --runstatedir=/run --privsepuser=dhcpcd
}

alsa_lib_pkg() {
    sed 's/playmidi1//' -i test/Makefile.am
    autoreconf -fi
    ./configure
    make
    make install
    tar -C /usr/share/alsa --strip-components=1 -xf $SRC/alsa-ucm-conf-1.2.14.tar.bz2
}

alsa_utils_pkg() {
    cmi --disable-alsaconf --disable-bat --disable-xmlto --with-curses=ncursesw
}

libnl_pkg() { cmi --prefix=/usr --sysconfdir=/etc --disable-static; }

wpa_pkg() {
    cat > wpa_supplicant/.config << "EOF"
CONFIG_BACKEND=file
CONFIG_CTRL_IFACE=y
CONFIG_DEBUG_FILE=y
CONFIG_DEBUG_SYSLOG=y
CONFIG_DEBUG_SYSLOG_FACILITY=LOG_DAEMON
CONFIG_DRIVER_NL80211=y
CONFIG_DRIVER_WEXT=y
CONFIG_DRIVER_WIRED=y
CONFIG_EAP_GTC=y
CONFIG_EAP_LEAP=y
CONFIG_EAP_MD5=y
CONFIG_EAP_MSCHAPV2=y
CONFIG_EAP_OTP=y
CONFIG_EAP_PEAP=y
CONFIG_EAP_TLS=y
CONFIG_EAP_TTLS=y
CONFIG_IEEE8021X_EAPOL=y
CONFIG_IPV6=y
CONFIG_LIBNL32=y
CONFIG_PEERKEY=y
CONFIG_PKCS12=y
CONFIG_READLINE=y
CONFIG_SMARTCARD=y
CONFIG_WPS=y
CFLAGS += -I/usr/include/libnl3
EOF
    cd wpa_supplicant
    make BINDIR=/usr/sbin LIBDIR=/usr/lib
    install -v -m755 wpa_{cli,passphrase,supplicant} /usr/sbin/
    install -v -m644 doc/docbook/wpa_supplicant.conf.5 /usr/share/man/man5/
    install -v -m644 doc/docbook/wpa_{cli,passphrase,supplicant}.8 /usr/share/man/man8/
}

iw_pkg() { sed -i "/INSTALL.*gz/s/.gz//" Makefile; make; make install; }

pciutils_pkg() {
    sed -r '/INSTALL/{/PCI_IDS|update-pciids /d; s/update-pciids.8//}' -i Makefile
    make PREFIX=/usr SHAREDIR=/usr/share/hwdata SHARED=yes
    make PREFIX=/usr SHAREDIR=/usr/share/hwdata SHARED=yes install install-lib
    chmod -v 755 /usr/lib/libpci.so
}

# BLFS boot scripts: start dhcpcd and wpa_supplicant from the network
# script, and save/restore the volume at shutdown/boot.
bootscripts_pkg() { make install-service-dhcpcd install-service-wpa install-alsa; }

# Video drivers. Without Mesa there is no 3D, but these give native
# resolutions and 2D acceleration; VESA remains the fallback for any card.
xf86_ati() {
    # Only the small "ati" driver: Xorg picks it for every ATI card, and it
    # hands Rage 128 and Mach64 cards to the r128 and mach64 drivers. The
    # radeon driver in this package needs Mesa (gbm.h) even without glamor;
    # Radeon cards use the kernel's radeon driver with "modesetting" instead.
    ./configure $XORG_CONFIG --disable-glamor
    make -C src ati_drv.la
    install -vm755 src/.libs/ati_drv.so /usr/lib/xorg/modules/drivers/
}
xf86_generic() { xcmi; }

# Firmware: only what the included Wi-Fi, network and video drivers need,
# and only the newest version of each Intel Wi-Fi file.
firmware_pkg() {
    local all=$PWD/all d=/usr/lib/firmware f p
    ./copy-firmware.sh "$all" >/dev/null       # the upstream installer (creates the links)
    cd "$all"
    install -d "$d"
    for p in regulatory.db regulatory.db.p7s \
             rtl_nic tigon bnx2 e100 \
             iwlwifi-*.ucode iwlwifi-*.pnvm \
             ath9k_htc htc_*.fw ath10k/QCA988X ath10k/QCA6174 ath10k/QCA9377 ath10k/QCA9887 \
             carl9170-1.fw rt2561.bin rt2561s.bin rt2661.bin rt2860.bin rt2870.bin rt3070.bin \
             rt3071.bin rt3090.bin rt3290.bin rt73.bin rtlwifi rtw88 rtw89/rtw8852a_fw*.bin \
             rtw89/rtw8852b_fw*.bin mt7601u.bin mediatek/mt7610*.bin mediatek/mt7650*.bin \
             mediatek/mt7662*.bin mediatek/WIFI_MT7961* mediatek/WIFI_RAM_CODE_MT7961* \
             mediatek/WIFI_MT7922* mediatek/WIFI_RAM_CODE_MT7922* mediatek/mt7925 \
             mediatek/mt7615*.bin mediatek/mt7663*.bin ath11k/WCN6855 ath11k/QCA6390 \
             rtw89/rtw8852c_fw*.bin rtw89/rtw8851b_fw*.bin rtw89/rtw8852bt_fw*.bin rtw89/rtw8922a_fw*.bin \
             brcm/brcmfmac*-pcie.* brcm/brcmfmac*-usb.* brcm/bcm43xx* zd1211 \
             radeon i915/*_dmc*.bin \
             amdgpu/{tahiti,pitcairn,verde,oland,hainan,bonaire,hawaii,kaveri,kabini,mullins}_* \
             amdgpu/{tonga,fiji,carrizo,stoney,polaris10,polaris11,polaris12,vega10,raven,picasso,renoir,navi10,navi14}_* \
             ess yamaha korg ctefx.bin ctspeq.bin; do
        for f in $p; do
            [ -e "$f" ] || continue
            mkdir -p "$d/$(dirname "$f")"
            cp -rL --preserve=mode,timestamps "$f" "$d/$(dirname "$f")/"   # -L: copy files, not links
        done
    done
    # Intel Wi-Fi: keep only the newest firmware API version of each chip
    # Files are named iwlwifi-<chip>-<version>.ucode, the version being a number
    # or something like c101. Group by the exact chip name, sort each group by
    # version, and delete every file except the last (newest) of its group.
    cd "$d"
    for f in iwlwifi-*.ucode; do echo "${f%-*} $f"; done | sort -k1,1 -k2,2V |
        awk '$1 == chip { print previous } { chip = $1; previous = $2 }' | xargs -r rm -f
    # Identical files (copied from links) are stored once, as hard links.
    find "$d" -type f -size +64k -exec sha256sum {} + | sort |
        awk '$1 == h { print p, $2 } { h = $1; p = $2 }' |
        while read -r keep dup; do ln -f "$keep" "$dup"; done
    echo "Firmware installed: $(du -sh "$d" | cut -f1)"
}

wget_pkg() { cmi --prefix=/usr --sysconfdir=/etc --with-ssl=openssl; }

# Root certificates, so HTTPS works in wget, Dillo and anything using OpenSSL.
certificates() {
    install -d /etc/ssl/certs
    install -m644 $SRC/cacert.pem /etc/ssl/certs/ca-certificates.crt
    ln -sfv certs/ca-certificates.crt /etc/ssl/cert.pem   # OpenSSL's default file
}

hardware_config() { bash "$SCRIPTS/desktop/hardware-config.sh"; }

build 19.01-dhcpcd     'hardware/dhcpcd-*.tar.xz'            dhcpcd_pkg
build 19.02-alsa-lib   'hardware/alsa-lib-*.tar.bz2'         alsa_lib_pkg
build 19.03-alsa-utils 'hardware/alsa-utils-*.tar.bz2'       alsa_utils_pkg
build 19.04-libnl      'hardware/libnl-3*.tar.gz'            libnl_pkg
build 19.05-wpa        'hardware/wpa_supplicant-*.tar.gz'    wpa_pkg
build 19.06-iw         'hardware/iw-*.tar.xz'                iw_pkg
build 19.07-pciutils   'hardware/pciutils-*.tar.gz'          pciutils_pkg
build 19.08-blfs-bootscripts 'hardware/blfs-bootscripts-*.tar.xz' bootscripts_pkg
optional 19.10-xf86-video-ati     'hardware/xf86-video-ati-*.tar.xz'     xf86_ati
optional 19.11-xf86-video-nouveau 'hardware/xf86-video-nouveau-*.tar.xz' xf86_generic
# Not built: s3 (needs the RAMDAC module, which this X server no longer has)
# and openchrome (needs the Mesa OpenGL headers). Those cards use VESA.
for drv in vmware mga r128 mach64 savage sis trident s3virge neomagic \
           siliconmotion tdfx cirrus nv chips i740; do
    optional "19.20-xf86-video-$drv" "hardware/xf86-video-$drv-*.tar.*" xf86_generic
done
build 19.30-firmware   'hardware/linux-firmware-*.tar.xz'    firmware_pkg
build 19.31-wget       'hardware/wget-*.tar.gz'              wget_pkg
rm -f "$LFS/logs/19.32-certificates.done"     # cheap: always refresh
step  19.32-certificates certificates
rm -f "$LFS/logs/19.40-hardware-config.done"   # settings: always re-apply
step  19.40-hardware-config hardware_config
echo "Hardware support installed."
