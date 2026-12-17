#!/bin/bash
# Vespera hardware settings: automatic wired network, sound at first boot,
# and the vespera-wifi tool. Run inside the new system by 19-hardware.sh.
set -euo pipefail

# Wired network: get an address automatically (DHCP) - works in VirtualBox
# and on real networks. If no cable is plugged in, boot does not wait.
cat > /etc/sysconfig/ifconfig.eth0 << "EOF"
ONBOOT="yes"
IFACE="eth0"
SERVICE="dhcpcd"
DHCP_START="-b -q"
DHCP_STOP="-k"
EOF
rm -f /etc/resolv.conf    # dhcpcd writes it

# Sound: on the very first boot there is no saved volume, and many sound
# chips start muted. If restoring fails, set sensible defaults instead; and
# a PC without any sound card should not show FAIL at every boot.
grep -q 'alsactl --no-ucm init' /etc/rc.d/init.d/alsa ||
    sed -Ei 's#^( *)/usr/sbin/alsactl --no-ucm restore$#\1/usr/sbin/alsactl --no-ucm restore 2>/dev/null || /usr/sbin/alsactl --no-ucm init >/dev/null 2>\&1 || true#' \
        /etc/rc.d/init.d/alsa
grep -q 'alsactl --no-ucm init' /etc/rc.d/init.d/alsa || { echo "could not adjust the alsa boot script"; exit 1; }
mkdir -p /var/lib/alsa

# Graphics on low-memory PCs: modern graphics drivers (KMS) reserve screen
# buffers in normal RAM, which a PC with 64 MB cannot spare (it runs out of
# memory while booting). Below about 96 MB of RAM, skip them; the desktop then
# uses the VESA driver, which works on every PC. Boot options override this:
# vespera.kms=on (always load) or vespera.kms=off (never load).
install -d /usr/lib/vespera
cat > /usr/lib/vespera/kms-guard << "EOF"
#!/bin/sh
# Called by modprobe instead of loading a graphics (KMS) driver directly.
mem_kb=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)
case " $(cat /proc/cmdline) " in
    *" vespera.kms=off "*) exit 0 ;;
    *" vespera.kms=on "*)  ;;
    *) [ "$mem_kb" -lt 81920 ] && exit 0 ;;   # less than 80 MB usable
esac
exec /usr/sbin/modprobe --ignore-install "$@"
EOF
chmod 755 /usr/lib/vespera/kms-guard
{
    echo "# Vespera: skip graphics (KMS) drivers on low-memory PCs; see /usr/lib/vespera/kms-guard"
    for m in vmwgfx radeon amdgpu nouveau i915 gma500_gfx mgag200 ast vboxvideo bochs cirrus_qemu; do
        echo "install $m /usr/lib/vespera/kms-guard $m \$CMDLINE_OPTS"
    done
} > /etc/modprobe.d/vespera-lowmem.conf

# Compressed swap in RAM (zram): half the RAM, compressed, used before the
# system runs out of memory. Started early in boot, before the file systems.
cat > /etc/rc.d/init.d/zram << "EOF"
#!/bin/sh
# Vespera: compressed swap in RAM (zram).
. /lib/lsb/init-functions
case "$1" in
    start)
        log_info_msg "Setting up compressed swap in RAM (zram)..."
        mem_kb=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)
        if modprobe zram num_devices=1 2>/dev/null && [ -e /sys/block/zram0/disksize ] &&
           echo "$((mem_kb / 2))K" > /sys/block/zram0/disksize &&
           mkswap /dev/zram0 >/dev/null 2>&1 && swapon -p 100 /dev/zram0; then
            log_success_msg2
        else
            log_warning_msg "(not available)"
        fi
        ;;
    stop)
        swapoff /dev/zram0 2>/dev/null
        exit 0
        ;;
    *)
        echo "Usage: $0 {start|stop}"
        exit 1
        ;;
esac
EOF
chmod 755 /etc/rc.d/init.d/zram
ln -sfn ../init.d/zram /etc/rc.d/rcS.d/S25zram

# Wi-Fi: a simple text tool to pick a network and type its password.
cat > /usr/sbin/vespera-wifi << "EOF"
#!/bin/bash
# vespera-wifi: connect to a Wi-Fi network.
# Scans, lets you pick a network, asks for its password, saves the settings
# (so it reconnects at every boot) and connects.
set -euo pipefail
if [ "$(id -u)" -ne 0 ]; then
    if command -v sudo >/dev/null; then exec sudo "$0" "$@"; fi
    echo "Enter the root password:"; exec su -c "$0 $*"
fi

iface=
for i in /sys/class/net/*; do
    [ -d "$i/wireless" ] || [ -d "$i/phy80211" ] || continue
    iface=${i##*/}; break
done
if [ -z "$iface" ]; then
    echo "No Wi-Fi card found."
    echo "Either there is none, or Vespera has no driver or firmware for it."
    echo "To see the card, run: lspci (inside the PC) or check the USB adapter's model."
    read -rp "Press Enter to close." _; exit 1
fi

# Many laptops start with Wi-Fi switched off in software: switch it on.
rfkill unblock wifi 2>/dev/null || true
if ! ip link set "$iface" up 2>/dev/null; then
    echo "The Wi-Fi card is switched off."
    echo "Switch it on (a switch on the laptop, or a key such as Fn+F2), then try again."
    read -rp "Press Enter to close." _; exit 1
fi
echo "Looking for Wi-Fi networks on $iface..."
scan() {
    iw dev "$iface" scan 2>/dev/null | awk '
        /^BSS /     { if (ssid != "") print sig "\t" ssid; ssid=""; sig="" }
        /signal:/   { sig=int($2) }
        /\tSSID: /  { sub(/^\tSSID: /, ""); ssid=$0 }
        END         { if (ssid != "") print sig "\t" ssid }' |
        sort -t$'\t' -k1,1nr | awk -F'\t' '!seen[$2]++ {print $2 "  (" $1 " dBm)"}'
}
# The first scan right after switching the card on often fails ("busy").
for try in 1 2 3 4; do
    mapfile -t nets < <(scan)
    [ ${#nets[@]} -gt 0 ] && break
    sleep 2
done
if [ ${#nets[@]} -eq 0 ]; then
    echo "No networks found. Check that Wi-Fi is switched on, then try again."
    read -rp "Press Enter to close." _; exit 1
fi

echo "Choose a network (the strongest are first):"
PS3="Number: "
select choice in "${nets[@]}"; do [ -n "$choice" ] && break; done
ssid=${choice%  (*}
read -rsp "Password for \"$ssid\" (leave empty if the network is open): " pass; echo

conf=/etc/sysconfig/wpa_supplicant-wifi0.conf
if [ -z "$pass" ]; then
    printf 'network={\n\tssid="%s"\n\tkey_mgmt=NONE\n}\n' "$ssid" > "$conf"
else
    wpa_passphrase "$ssid" "$pass" | sed '/^\t#psk=/d' > "$conf" ||
        { echo "The password must be 8 to 63 characters."; read -rp "Press Enter to close." _; exit 1; }
fi
chmod 600 "$conf"
cat > /etc/sysconfig/ifconfig.wifi0 << CFG
ONBOOT="yes"
IFACE="$iface"
SERVICE="wpa"
WPA_ARGS=""
WPA_SERVICE="dhcpcd"
DHCP_START="-b -q"
DHCP_STOP="-k"
CFG

echo "Connecting to \"$ssid\"..."
ifdown wifi0 >/dev/null 2>&1 || true
ifup wifi0
for i in $(seq 1 20); do
    if ip -4 addr show "$iface" | grep -q 'inet '; then
        echo "Connected: $(ip -4 addr show "$iface" | awk '/inet /{print $2; exit}')"
        echo "Vespera will reconnect to this network at every start."
        read -rp "Press Enter to close." _; exit 0
    fi
    sleep 1
done
echo "Not connected yet. If the password was wrong, run vespera-wifi again."
read -rp "Press Enter to close." _
EOF
chmod 755 /usr/sbin/vespera-wifi
echo "Hardware settings installed."
